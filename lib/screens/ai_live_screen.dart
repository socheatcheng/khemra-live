import 'package:flutter/material.dart';

import '../controllers/ai_live_controller.dart';
import '../controllers/auth_controller.dart';
import '../controllers/minute_tracker_controller.dart';
import '../controllers/session_history_controller.dart';
import '../models/ai_live_models.dart';
import '../services/debug_log_store.dart';
import '../services/khemra_deep_link_router.dart';
import '../services/storage_service.dart';
import '../theme/khemra_theme.dart';
import '../widgets/ai_live_chart_card.dart';
import '../widgets/ai_live_sources_card.dart';
import '../widgets/chat_caption_bubble.dart';
import '../widgets/conflict_recovery_banner.dart';
import '../widgets/debug_log_sheet.dart';
import '../widgets/khemra_app_bar.dart';
import '../widgets/khemra_bottom_bar.dart';
import '../widgets/khemra_menu_drawer.dart';
import '../widgets/live_voice_overlay_card.dart';
import '../widgets/sales_preview_card.dart';
import 'analytics_screen.dart';
import 'deep_link_destination_screen.dart';
import 'guide_viewer_screen.dart';
import 'minute_tracker_screen.dart';
import 'session_detail_screen.dart';
import 'session_history_screen.dart';

/// Main screen matching the `ai live` UI design while combining the Launcher
/// (§6.2) and Active Voice Call (§6.3) flows seamlessly.
class AiLiveScreen extends StatefulWidget {
  const AiLiveScreen({
    super.key,
    required this.authController,
    required this.liveController,
    required this.historyController,
    this.minuteController,
    this.deepLinkRouter,
    required this.debugLog,
  });

  final AuthController authController;
  final AiLiveController liveController;
  final SessionHistoryController historyController;
  final MinuteTrackerController? minuteController;
  final KhemraDeepLinkRouter? deepLinkRouter;
  final DebugLogStore debugLog;

  @override
  State<AiLiveScreen> createState() => _AiLiveScreenState();
}

class _AiLiveScreenState extends State<AiLiveScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _promptInputController = TextEditingController();
  final FocusNode _promptFocusNode = FocusNode();

  int? _selectedShopId;
  int _lastFeedCount = 0;

  static const _enTestPrompts = <String>[
    'How do I add a product?',
    'What is my account profile and which shops do I manage?',
    'Show me my recent orders from the last 30 days.',
    'How much were my shop sales in the last 30 days?',
    'What is my income summary for this month?',
  ];

  static const _khTestPrompts = <String>[
    'តើបន្ថែមផលិតផលយ៉ាងម៉េច?',
    'សួស្តី តើការលក់ហាងរបស់ខ្ញុំក្នុងរយៈពេល ៣០ ថ្ងៃចុងក្រោយយ៉ាងម៉េចដែរ?',
    'តើខ្ញុំគ្រប់គ្រងហាងអ្វីខ្លះ និងព័ត៌មានគណនីរបស់ខ្ញុំ?',
    'បង្ហាញការបញ្ជាទិញថ្មីៗរបស់ខ្ញុំក្នុងរយៈពេល ៣០ ថ្ងៃចុងក្រោយ។',
  ];

  @override
  void initState() {
    super.initState();
    widget.liveController.addListener(_onLiveStateChanged);
    widget.liveController.onCallEnded = _handleCallEndedNavigation;
    widget.liveController.onRestMessageCompleted = _handleRestMessageCompleted;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.historyController.loadInitial(
        languageCode: widget.authController.languageCode,
      );
    });
  }

  @override
  void dispose() {
    widget.liveController.removeListener(_onLiveStateChanged);
    if (widget.liveController.onCallEnded == _handleCallEndedNavigation) {
      widget.liveController.onCallEnded = null;
    }
    if (widget.liveController.onRestMessageCompleted ==
        _handleRestMessageCompleted) {
      widget.liveController.onRestMessageCompleted = null;
    }
    _scrollController.dispose();
    _promptInputController.dispose();
    _promptFocusNode.dispose();
    super.dispose();
  }

  void _onLiveStateChanged() {
    final feedCount = widget.liveController.feedItems.length;
    if (feedCount != _lastFeedCount || widget.liveController.isSendingText) {
      _lastFeedCount = feedCount;
      _scrollToBottom();
    }
  }

  void _handleRestMessageCompleted(SendTextMessageResponse response) {
    widget.historyController.loadInitial(
      languageCode: widget.authController.languageCode,
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _handleCallEndedNavigation(String sessionCode) {
    final lang = widget.authController.languageCode;
    widget.historyController.loadInitial(languageCode: lang);
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SessionDetailScreen(
          sessionCode: sessionCode,
          languageCode: lang,
          historyController: widget.historyController,
          autoDelayedRefresh: true,
          onContinueVoice: _handleContinueVoiceFromDetail,
          onContinueText: _handleContinueTextFromDetail,
          onOpenGuide: _openGuideViewer,
          onOpenDeepLink: _openSourceDeepLink,
        ),
      ),
    );
  }

  void _openGuideViewer(AiLiveSource source) {
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(
          name: KhemraDeepLinkRouter.guideViewerRouteName,
        ),
        builder: (_) => GuideViewerScreen(
          source: source,
          languageCode: widget.authController.languageCode,
          liveController: widget.liveController,
          debugLog: widget.debugLog,
          onOpenDeepLink: source.hasDeepLink
              ? () => _openSourceDeepLink(source)
              : null,
        ),
      ),
    );
  }

  Future<void> _openSourceDeepLink(AiLiveSource source) async {
    final link = source.deepLink?.trim() ?? '';
    if (link.isEmpty) return;

    final request = DeepLinkRpcRequest(
      sessionCode: widget.liveController.currentSessionCode,
      deepLink: link,
      title: source.title,
      segmentId: source.segmentId,
    );

    DeepLinkRpcResult result;
    final router = widget.deepLinkRouter;
    if (router != null) {
      result = await router.openFromAiLive(
        request,
        triggeredByVoiceRpc: false,
      );
    } else {
      result = KhemraDeepLinkRouter.validateRoute(
        link,
        isAuthenticated: widget.authController.isAuthenticated,
        hasKnownShopContext: widget.liveController.hasKnownShopContext,
        shops: widget.liveController.currentShops,
      );
      if (result.ok && mounted) {
        final spec = KhemraDeepLinkRouter.specFor(link)!;
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            settings: RouteSettings(
              name: KhemraDeepLinkRouter.routeNameFor(spec.uri),
            ),
            builder: (_) => DeepLinkDestinationScreen(
              spec: spec,
              languageCode: widget.authController.languageCode,
              liveController: widget.liveController,
              requestedTitle: source.title,
              segmentId: source.segmentId,
              triggeredByVoiceRpc: false,
            ),
          ),
        );
      }
    }

    if (!result.ok && mounted) {
      final isKhmer = widget.authController.languageCode == 'KH';
      final msg = switch (result.reason) {
        DeepLinkRpcResult.reasonSellerRequired =>
          isKhmer
              ? 'ទំព័រនេះត្រូវការហាងអ្នកលក់ដែលបានចុះឈ្មោះជាមុនសិន។'
              : 'This screen requires a registered seller store.',
        DeepLinkRpcResult.reasonPermissionDenied =>
          isKhmer
              ? 'គណនីរបស់អ្នកមិនមានសិទ្ធិបើកទំព័រនេះទេ។'
              : 'Your account does not have permission to open this screen.',
        _ =>
          isKhmer
              ? 'ទំព័រនេះមិនទាន់គាំទ្រក្នុងកម្មវិធីនេះទេ ($link)។'
              : 'This route is not supported in this app ($link).',
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
    }
  }

  Future<void> _startVoiceCall() async {
    await widget.liveController.startCall(
      languageCode: widget.authController.languageCode,
      shopId: _selectedShopId,
    );
  }

  Future<void> _continueVoiceCall({
    String? sessionCode,
    SessionDetail? priorDetail,
  }) async {
    final targetCode = sessionCode ?? widget.liveController.currentSessionCode;
    if (targetCode == null || targetCode.isEmpty) {
      await _startVoiceCall();
      return;
    }
    await widget.liveController.continueCall(
      sessionCode: targetCode,
      languageCode: widget.authController.languageCode,
      shopId: _selectedShopId,
      priorDetail: priorDetail,
    );
  }

  Future<void> _handleSendText([String? submittedText]) async {
    final raw = submittedText ?? _promptInputController.text;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;

    final live = widget.liveController;
    if (live.isLiveConnected) {
      _promptInputController.clear();
      final sent = await live.sendLiveTextMessage(trimmed);
      if (!sent && mounted && _promptInputController.text.isEmpty) {
        _promptInputController.text = trimmed;
      }
      return;
    }

    if (!live.isInCall) {
      _promptInputController.clear();
      final response = await live.sendRestTextMessage(
        message: trimmed,
        languageCode: widget.authController.languageCode,
        shopId: _selectedShopId,
      );
      if (response == null && mounted && _promptInputController.text.isEmpty) {
        _promptInputController.text = trimmed;
      }
    }
  }

  void _handleContinueVoiceFromDetail(SessionDetail detail) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    _continueVoiceCall(
      sessionCode: detail.summary.sessionCode,
      priorDetail: detail,
    );
  }

  void _handleContinueTextFromDetail(SessionDetail detail) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    widget.liveController.loadSessionForContinuation(detail);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _promptFocusNode.requestFocus();
      }
    });
  }

  void _handleContinueFromHistory(SessionSummary session) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    _continueVoiceCall(sessionCode: session.sessionCode);
  }

  Future<void> _endVoiceCall() async {
    await widget.liveController.endCall(endReason: 'user_ended');
  }

  void _openAnalytics() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AnalyticsScreen(
          authController: widget.authController,
          historyController: widget.historyController,
          onStartVoiceFromAnalytics: _startVoiceCall,
          onOpenMinuteTracker:
              widget.minuteController == null ? null : _openMinuteTracker,
          onOpenSessionHistory: _openSessionHistory,
          onOpenSessionDetail: _openSessionDetail,
          onOpenDebugLog: _openDebugLog,
          onLogout: _handleLogout,
        ),
      ),
    );
  }

  void _openMinuteTracker() {
    final minuteCtrl = widget.minuteController;
    if (minuteCtrl == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MinuteTrackerScreen(
          authController: widget.authController,
          minuteController: minuteCtrl,
          debugLog: widget.debugLog,
          historyController: widget.historyController,
          onOpenAnalytics: _openAnalytics,
          onOpenSessionHistory: _openSessionHistory,
          onOpenSessionDetail: _openSessionDetail,
          onLogout: _handleLogout,
        ),
      ),
    );
  }

  void _openSessionHistory() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SessionHistoryScreen(
          authController: widget.authController,
          historyController: widget.historyController,
          onSelectSession: _openSessionDetail,
          onContinueSession: _handleContinueFromHistory,
        ),
      ),
    );
  }

  void _openSessionDetail(SessionSummary session) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SessionDetailScreen(
          sessionCode: session.sessionCode,
          languageCode: widget.authController.languageCode,
          historyController: widget.historyController,
          initialTitle: session.title,
          onContinueVoice: _handleContinueVoiceFromDetail,
          onContinueText: _handleContinueTextFromDetail,
          onOpenGuide: _openGuideViewer,
          onOpenDeepLink: _openSourceDeepLink,
        ),
      ),
    );
  }

  void _openDebugLog() {
    showDebugLogSheet(context, store: widget.debugLog);
  }

  Future<void> _handleLogout() async {
    if (widget.liveController.isInCall) {
      await widget.liveController.endCall(endReason: 'user_ended');
    }
    widget.historyController.clear();
    widget.minuteController?.clear();
    await widget.authController.logout();
  }

  Future<void> _openSessionOptionsSheet() async {
    final shopController = TextEditingController(
      text: _selectedShopId?.toString() ?? '',
    );
    final urlController = TextEditingController(
      text: widget.authController.baseUrl,
    );

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: KhemraColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final currentLang = widget.authController.languageCode;
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                MediaQuery.viewInsetsOf(context).bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: KhemraColors.border,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'AI Live Session Settings',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: KhemraColors.navyPrimary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Voice Language (language_code)',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: KhemraColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'KH', label: Text('KH (ភាសាខ្មែរ)')),
                      ButtonSegment(value: 'EN', label: Text('EN (English)')),
                    ],
                    selected: {currentLang},
                    onSelectionChanged: widget.liveController.isInCall
                        ? null
                        : (sel) async {
                            await widget.authController.setLanguageCode(
                              sel.first,
                            );
                            setModalState(() {});
                          },
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: shopController,
                    keyboardType: TextInputType.number,
                    enabled: !widget.liveController.isInCall,
                    decoration: const InputDecoration(
                      labelText: 'Optional ecom_shop_chanel_id',
                      hintText: 'Leave blank for default shop',
                      helperText:
                          'Pre-selects a shop where you are SHOP_OWNER or ADMIN',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: urlController,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'API_BASE_URL',
                      hintText: StorageService.defaultBaseUrl,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            _openDebugLog();
                          },
                          icon: const Icon(Icons.terminal_rounded, size: 17),
                          label: const Text('Debug Logs'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: () async {
                            final rawShop = shopController.text.trim();
                            final parsedShop =
                                rawShop.isEmpty ? null : int.tryParse(rawShop);
                            await widget.authController.updateBaseUrl(
                              urlController.text,
                            );
                            if (mounted) {
                              setState(() => _selectedShopId = parsedShop);
                            }
                            if (context.mounted) {
                              Navigator.of(context).pop();
                            }
                          },
                          child: const Text('Apply'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    shopController.dispose();
    urlController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.authController,
        widget.liveController,
        widget.debugLog,
      ]),
      builder: (context, _) {
        final auth = widget.authController;
        final live = widget.liveController;
        final isKhmer = auth.languageCode == 'KH';
        final hasConversation = live.hasConversationContext;
        final hasCurrentSession =
            !live.isInCall && live.currentSessionCode != null;

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: KhemraColors.surface,
          appBar: KhemraAppBar(
            title: 'ខេមរាបុត្រ',
            leadingIcon: Icons.chevron_left_rounded,
            leadingTooltip: 'Session History',
            onLeadingPressed: _openSessionHistory,
            extraAction: IconButton(
              icon: Badge(
                isLabelVisible: widget.debugLog.entries.isNotEmpty,
                label: Text('${widget.debugLog.entries.length}'),
                backgroundColor: KhemraColors.navyPrimary,
                child: const Icon(
                  Icons.terminal_rounded,
                  size: 20,
                  color: KhemraColors.navyPrimary,
                ),
              ),
              tooltip: 'Debug Log Drawer',
              onPressed: _openDebugLog,
            ),
            onMenuPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
          ),
          endDrawer: KhemraMenuDrawer(
            activeDestination: KhemraNavDestination.aiLive,
            authController: auth,
            historyController: widget.historyController,
            onNewChat: live.resetConversationView,
            onSelectAiLive: () {},
            onSelectMinuteTracker:
                widget.minuteController == null ? null : _openMinuteTracker,
            onSelectAnalytics: _openAnalytics,
            onSelectSessionHistory: _openSessionHistory,
            onSelectSession: _openSessionDetail,
            onOpenDebugLog: _openDebugLog,
            onLogout: _handleLogout,
          ),
          body: Column(
            children: [
              // Compact session config / active metadata strip
              _TopStatusStrip(
                auth: auth,
                live: live,
                selectedShopId: _selectedShopId,
                onSelectLanguage: (code) {
                  if (!live.isInCall) {
                    auth.setLanguageCode(code);
                  }
                },
                onTapOptions: _openSessionOptionsSheet,
                onTapMinuteTracker:
                    widget.minuteController == null ? null : _openMinuteTracker,
                onTapAnalytics: _openAnalytics,
                onContinueCurrentVoice: hasCurrentSession
                    ? () => _continueVoiceCall()
                    : null,
                onNewChat: hasCurrentSession
                    ? live.resetConversationView
                    : null,
              ),

              // Main scrolling feed
              Expanded(
                child: ListView(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  children: [
                    if (live.hasSessionConflict)
                      ConflictRecoveryBanner(
                        isRecovering: live.isRecoveringConflict,
                        onForceEndAndRetry: () =>
                            live.recoverActiveSessionAndRetry(
                              languageCode: auth.languageCode,
                              shopId: _selectedShopId,
                              retryStart: true,
                            ),
                        onForceEndOnly: () => live.recoverActiveSessionAndRetry(
                          languageCode: auth.languageCode,
                          shopId: _selectedShopId,
                          retryStart: false,
                        ),
                      ),

                    if (live.errorMessage != null && !live.hasSessionConflict)
                      _ErrorBanner(
                        message: live.errorMessage!,
                        onRetry: live.isInCall
                            ? null
                            : (live.currentSessionCode != null
                                  ? () => _continueVoiceCall()
                                  : _startVoiceCall),
                        onDismiss: live.clearError,
                      ),

                    if (live.lastTextRejection != null)
                      _TextRejectionBanner(
                        event: live.lastTextRejection!,
                        onDismiss: live.clearTextRejection,
                      ),

                    if (!hasConversation) ...[
                      // Mockup-faithful preview layout before starting a live call
                      ChatCaptionBubble(
                        text: isKhmer
                            ? 'ខ្ញុំចង់បានរបាយការណ៍អាជីវកម្មរបស់ខ្ញុំ'
                            : 'I would like my business overview report',
                        isUser: true,
                        isFinal: true,
                        timestamp: DateTime.now(),
                      ),
                      const SizedBox(height: 6),
                      SalesPreviewCard(
                        isKhmer: isKhmer,
                        onExpandAnalytics: _openAnalytics,
                        onPromptTap: (prompt) => _handleSendText(prompt),
                      ),
                      const SizedBox(height: 14),
                      _StartCallCard(
                        isKhmer: isKhmer,
                        languageCode: auth.languageCode,
                        selectedShopId: _selectedShopId,
                        prompts: isKhmer ? _khTestPrompts : _enTestPrompts,
                        onStartCall: _startVoiceCall,
                        onTapPrompt: (prompt) => _handleSendText(prompt),
                        onTapSettings: _openSessionOptionsSheet,
                        onTapHistory: _openSessionHistory,
                      ),
                    ] else ...[
                      // Live Captions, REST Text Chat & Interactive Charts Feed (§2b, §2c, §3c)
                      if (live.feedItems.isEmpty && live.isInCall)
                        _WaitingCaptionsHint(
                          isKhmer: isKhmer,
                          prompts: isKhmer ? _khTestPrompts : _enTestPrompts,
                        ),

                      for (final item in live.feedItems)
                        if (item.type == LiveConversationItemType.chart &&
                            item.chart != null)
                          AiLiveChartCard(
                            key: ValueKey('live-chart-${item.chart!.chartId}'),
                            chart: item.chart!,
                          )
                        else if (item.type ==
                                LiveConversationItemType.sources &&
                            item.sourcesBundle != null)
                          AiLiveSourcesCard(
                            key: ValueKey(
                              'live-sources-${item.sourcesBundle!.bundleId}',
                            ),
                            sources: item.sourcesBundle!.sources,
                            isKhmer: isKhmer,
                            onOpenGuide: _openGuideViewer,
                            onOpenDeepLink: _openSourceDeepLink,
                          )
                        else if (item.caption != null)
                          ChatCaptionBubble(
                            text: item.caption!.text,
                            isUser: item.caption!.isUser,
                            isFinal: item.caption!.isFinal,
                            timestamp: item.caption!.timestamp,
                            sequenceNo: item.caption!.sequenceNo,
                          ),

                      if (!live.isInCall && live.isSendingText)
                        _AiThinkingBubble(isKhmer: isKhmer),

                      if (!live.isInCall && live.lastEndResponse != null)
                        _CallCompletedCard(
                          isKhmer: isKhmer,
                          response: live.lastEndResponse!,
                          onViewTranscripts: () {
                            final code = live.lastCompletedSessionCode;
                            if (code == null) return;
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => SessionDetailScreen(
                                  sessionCode: code,
                                  languageCode: auth.languageCode,
                                  historyController: widget.historyController,
                                  autoDelayedRefresh: false,
                                  onContinueVoice:
                                      _handleContinueVoiceFromDetail,
                                  onContinueText:
                                      _handleContinueTextFromDetail,
                                  onOpenGuide: _openGuideViewer,
                                  onOpenDeepLink: _openSourceDeepLink,
                                ),
                              ),
                            );
                          },
                          onContinueCall: () => _continueVoiceCall(
                            sessionCode: live.lastCompletedSessionCode,
                          ),
                          onStartNewCall: _startVoiceCall,
                        ),
                    ],
                  ],
                ),
              ),

              // Floating LIVE Voice Overlay Card (matches `ai live` mockup!)
              if (live.isInCall)
                LiveVoiceOverlayCard(
                  controller: live,
                  languageCode: auth.languageCode,
                  onEndCall: _endVoiceCall,
                  onOpenDebugLog: _openDebugLog,
                ),

              // Bottom Bar (REST text chat, live lk.chat text, and voice call controls)
              KhemraBottomBar(
                textController: _promptInputController,
                focusNode: _promptFocusNode,
                placeholder: live.isLiveConnected
                    ? (isKhmer
                          ? 'ផ្ញើសារក្នុងការហៅ (អតិបរមា 500)...'
                          : 'Send text in live call (lk.chat)...')
                    : (hasCurrentSession
                          ? (isKhmer
                                ? 'បន្តសរសេរសារក្នុងសម័យនេះ...'
                                : 'Continue this conversation by text...')
                          : (isKhmer
                                ? 'សរសេរសារ ឬចាប់ផ្ដើមសំឡេងផ្ទាល់...'
                                : 'Send a text message or start AI Live...')),
                isLiveActive: live.isLiveConnected,
                isConnecting: live.isConnecting,
                isMicMuted: live.isMicMuted,
                isSendingText: live.isSendingText,
                isTextEnabled:
                    !live.isConnecting &&
                    live.callState != AiLiveCallState.ending,
                maxChars: live.isLiveConnected
                    ? AiLiveController.liveTextInputMaxChars
                    : AiLiveController.restTextChatMaxChars,
                liveButtonTooltip: live.isInCall
                    ? 'End AI Live Call'
                    : (hasCurrentSession
                          ? 'Continue AI Live Call'
                          : 'Start AI Live Call'),
                onOptionsPressed: _openSessionOptionsSheet,
                onMicPressed: () {
                  if (live.isLiveConnected) {
                    live.toggleMicMute();
                  } else if (!live.isInCall) {
                    if (hasCurrentSession) {
                      _continueVoiceCall();
                    } else {
                      _startVoiceCall();
                    }
                  }
                },
                onLiveButtonPressed: () {
                  if (live.isInCall) {
                    _endVoiceCall();
                  } else if (hasCurrentSession) {
                    _continueVoiceCall();
                  } else {
                    _startVoiceCall();
                  }
                },
                onSendText: _handleSendText,
                onSubmitted: _handleSendText,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TopStatusStrip extends StatelessWidget {
  const _TopStatusStrip({
    required this.auth,
    required this.live,
    required this.selectedShopId,
    required this.onSelectLanguage,
    required this.onTapOptions,
    this.onTapMinuteTracker,
    required this.onTapAnalytics,
    this.onContinueCurrentVoice,
    this.onNewChat,
  });

  final AuthController auth;
  final AiLiveController live;
  final int? selectedShopId;
  final ValueChanged<String> onSelectLanguage;
  final VoidCallback onTapOptions;
  final VoidCallback? onTapMinuteTracker;
  final VoidCallback onTapAnalytics;
  final VoidCallback? onContinueCurrentVoice;
  final VoidCallback? onNewChat;

  @override
  Widget build(BuildContext context) {
    final session = live.activeSession;
    final isKhmer = auth.languageCode == 'KH';
    final currentCode = live.currentSessionCode;
    final currentTitle = live.currentSessionTitle;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: const BoxDecoration(
        color: KhemraColors.canvas,
        border: Border(bottom: BorderSide(color: KhemraColors.border)),
      ),
      child: session != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      if (session.isResumed) ...[
                        _MetaPill(
                          icon: Icons.replay_rounded,
                          label: 'Resumed • r${session.segmentNo ?? 2}',
                          highlighted: true,
                        ),
                        const SizedBox(width: 6),
                      ],
                      _MetaPill(
                        icon: Icons.cloud_done_outlined,
                        label: 'provider: ${session.providerUsed}',
                      ),
                      const SizedBox(width: 6),
                      _MetaPill(
                        icon: Icons.fingerprint_rounded,
                        label: session.sessionCode.length > 8
                            ? '${session.sessionCode.substring(0, 8)}...'
                            : session.sessionCode,
                      ),
                      const SizedBox(width: 6),
                      _MetaPill(
                        icon: Icons.timer_outlined,
                        label: '${live.formattedRemaining} left',
                      ),
                    ],
                  ),
                ),
                if (session.shops.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final shop in session.shops)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: _MetaPill(
                              icon: Icons.storefront_outlined,
                              label: '${shop.name} (${shop.role})',
                              highlighted: shop.id == session.defaultShopId,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: onTapOptions,
                        borderRadius: BorderRadius.circular(8),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.person_outline_rounded,
                              size: 16,
                              color: KhemraColors.navyPrimary,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                '${auth.userProfile?.displayName ?? "Tester"}'
                                '${selectedShopId != null ? " • Shop #$selectedShopId" : ""}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: KhemraColors.navyPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _LangPill(
                      code: 'KH',
                      selected: auth.languageCode == 'KH',
                      onTap: () => onSelectLanguage('KH'),
                    ),
                    const SizedBox(width: 4),
                    _LangPill(
                      code: 'EN',
                      selected: auth.languageCode == 'EN',
                      onTap: () => onSelectLanguage('EN'),
                    ),
                    const SizedBox(width: 6),
                    if (onTapMinuteTracker != null) ...[
                      Tooltip(
                        message: 'AI Minute Tracker',
                        child: InkWell(
                          onTap: onTapMinuteTracker,
                          borderRadius: BorderRadius.circular(8),
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(
                              Icons.description_outlined,
                              size: 18,
                              color: KhemraColors.navyPrimary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                    ],
                    InkWell(
                      onTap: onTapAnalytics,
                      borderRadius: BorderRadius.circular(8),
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(
                          Icons.bar_chart_rounded,
                          size: 18,
                          color: KhemraColors.navyPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                if (currentCode != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(
                        Icons.forum_outlined,
                        size: 14,
                        color: KhemraColors.navyPrimary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          (currentTitle != null && currentTitle.isNotEmpty)
                              ? currentTitle
                              : 'Session ${currentCode.length > 8 ? "${currentCode.substring(0, 8)}..." : currentCode}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: KhemraColors.textSecondary,
                            fontFamilyFallback: KhemraTheme.fontFallbacks,
                          ),
                        ),
                      ),
                      if (onContinueCurrentVoice != null) ...[
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: onContinueCurrentVoice,
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: KhemraColors.navyPrimary,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.graphic_eq_rounded,
                                  size: 13,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  isKhmer ? 'បន្តសំឡេង' : 'Continue Voice',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                    fontFamilyFallback:
                                        KhemraTheme.fontFallbacks,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      if (onNewChat != null) ...[
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: onNewChat,
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: KhemraColors.surface,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: KhemraColors.border),
                            ),
                            child: Text(
                              isKhmer ? 'ថ្មី' : 'New',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: KhemraColors.textSecondary,
                                fontFamilyFallback: KhemraTheme.fontFallbacks,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}

class _LangPill extends StatelessWidget {
  const _LangPill({
    required this.code,
    required this.selected,
    required this.onTap,
  });

  final String code;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? KhemraColors.navyPrimary : KhemraColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? KhemraColors.navyPrimary : KhemraColors.border,
          ),
        ),
        child: Text(
          code,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : KhemraColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.icon,
    required this.label,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: highlighted ? KhemraColors.navyPrimary : KhemraColors.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: highlighted ? KhemraColors.navyPrimary : KhemraColors.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 13,
            color: highlighted ? KhemraColors.goldAccent : KhemraColors.navyPrimary,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: highlighted ? Colors.white : KhemraColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _StartCallCard extends StatelessWidget {
  const _StartCallCard({
    required this.isKhmer,
    required this.languageCode,
    required this.selectedShopId,
    required this.prompts,
    required this.onStartCall,
    required this.onTapPrompt,
    required this.onTapSettings,
    required this.onTapHistory,
  });

  final bool isKhmer;
  final String languageCode;
  final int? selectedShopId;
  final List<String> prompts;
  final VoidCallback onStartCall;
  final ValueChanged<String> onTapPrompt;
  final VoidCallback onTapSettings;
  final VoidCallback onTapHistory;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KhemraColors.canvas,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: KhemraColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.graphic_eq_rounded,
                color: KhemraColors.navyPrimary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isKhmer
                      ? 'សំឡេងផ្ទាល់ AI Live ($languageCode)'
                      : 'AI Live Voice Launcher ($languageCode)',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: KhemraColors.navyPrimary,
                    fontFamilyFallback: KhemraTheme.fontFallbacks,
                  ),
                ),
              ),
              TextButton(
                onPressed: onTapSettings,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                ),
                child: Text(
                  selectedShopId == null ? 'Shop ID' : 'Shop #$selectedShopId',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: onStartCall,
            icon: const Icon(Icons.mic_rounded, size: 19),
            label: Text(
              isKhmer ? 'ចាប់ផ្ដើមសំឡេងផ្ទាល់' : 'Start AI Live Call',
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onTapHistory,
            icon: const Icon(Icons.history_rounded, size: 18),
            label: Text(
              isKhmer ? 'មើលប្រវត្តិសម័យ' : 'Open Session History',
            ),
          ),
          const SizedBox(height: 12),
          Text(
            isKhmer
                ? 'សំណួរសាកល្បង (ចុចដើម្បីផ្ញើជាអក្សរ ឬនិយាយផ្ទាល់):'
                : 'Quick Prompts (tap to send as text, or ask live):',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: KhemraColors.textSecondary,
              fontFamilyFallback: KhemraTheme.fontFallbacks,
            ),
          ),
          const SizedBox(height: 6),
          for (final prompt in prompts)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: InkWell(
                onTap: () => onTapPrompt(prompt),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: KhemraColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: KhemraColors.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          prompt,
                          style: const TextStyle(
                            fontSize: 12,
                            color: KhemraColors.textPrimary,
                            height: 1.35,
                            fontFamilyFallback: KhemraTheme.fontFallbacks,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.send_rounded,
                        size: 14,
                        color: KhemraColors.navyPrimary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _WaitingCaptionsHint extends StatelessWidget {
  const _WaitingCaptionsHint({
    required this.isKhmer,
    required this.prompts,
  });

  final bool isKhmer;
  final List<String> prompts;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: KhemraColors.assistantBubble,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isKhmer
                ? 'កំណត់ត្រាសំឡេងផ្ទាល់ (lk.transcription) នឹងបង្ហាញនៅទីនេះ។ សូមសាកល្បងនិយាយ៖'
                : 'Live captions (lk.transcription) will appear here. Try asking:',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: KhemraColors.navyPrimary,
              fontFamilyFallback: KhemraTheme.fontFallbacks,
            ),
          ),
          const SizedBox(height: 8),
          for (final prompt in prompts)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '• "$prompt"',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: KhemraColors.textSecondary,
                  height: 1.35,
                  fontFamilyFallback: KhemraTheme.fontFallbacks,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CallCompletedCard extends StatelessWidget {
  const _CallCompletedCard({
    required this.isKhmer,
    required this.response,
    required this.onViewTranscripts,
    required this.onContinueCall,
    required this.onStartNewCall,
  });

  final bool isKhmer;
  final EndSessionResponse response;
  final VoidCallback onViewTranscripts;
  final VoidCallback onContinueCall;
  final VoidCallback onStartNewCall;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: KhemraColors.canvas,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: KhemraColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.check_circle_outline_rounded,
                color: KhemraColors.positiveGreen,
                size: 18,
              ),
              const SizedBox(width: 6),
              Text(
                'Session ${response.status}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: KhemraColors.navyPrimary,
                ),
              ),
              const Spacer(),
              Text(
                '${response.durationSeconds ?? 0}s • \$${response.estimatedCostUsd ?? "0.00"}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: KhemraColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isKhmer
                ? 'អ្នកអាចបន្តការហៅសំឡេង ឬសរសេរសារខាងក្រោមដើម្បីបន្តសម័យនេះ។'
                : 'Continue this session by voice or type a message below to keep chatting.',
            style: const TextStyle(
              fontSize: 12,
              color: KhemraColors.textSecondary,
              fontFamilyFallback: KhemraTheme.fontFallbacks,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: onContinueCall,
                  icon: const Icon(Icons.graphic_eq_rounded, size: 17),
                  label: Text(
                    isKhmer ? 'បន្តការហៅ' : 'Continue Call',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: onViewTranscripts,
                  child: Text(
                    isKhmer ? 'កំណត់ត្រា' : 'Transcripts',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              onPressed: onStartNewCall,
              icon: const Icon(Icons.add_call, size: 16),
              label: Text(
                isKhmer ? 'ចាប់ផ្ដើមសម័យថ្មី' : 'Start Fresh New Call',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AiThinkingBubble extends StatelessWidget {
  const _AiThinkingBubble({required this.isKhmer});

  final bool isKhmer;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: KhemraColors.assistantBubble,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(6),
            bottomRight: Radius.circular(16),
          ),
          border: Border.all(
            color: KhemraColors.navyPrimary.withValues(alpha: 0.16),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: KhemraColors.navyPrimary,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              isKhmer ? 'ខេមរាបុត្រ កំពុងគិត...' : 'Khemra AI is thinking...',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: KhemraColors.navyPrimary,
                fontFamilyFallback: KhemraTheme.fontFallbacks,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TextRejectionBanner extends StatelessWidget {
  const _TextRejectionBanner({
    required this.event,
    required this.onDismiss,
  });

  final TextInputRejectedEvent event;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7E6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF3C969)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.warning_amber_rounded,
              color: KhemraColors.warningAmber,
              size: 18,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.message,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: KhemraColors.textPrimary,
                    height: 1.35,
                    fontFamilyFallback: KhemraTheme.fontFallbacks,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  event.maxChars != null
                      ? '${event.code} • max ${event.maxChars} chars'
                      : event.code,
                  style: const TextStyle(
                    fontSize: 11,
                    color: KhemraColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            icon: const Icon(
              Icons.close_rounded,
              size: 16,
              color: KhemraColors.textSecondary,
            ),
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            padding: EdgeInsets.zero,
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({
    required this.message,
    required this.onDismiss,
    this.onRetry,
  });

  final String message;
  final VoidCallback onDismiss;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: KhemraColors.liveRedSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: KhemraColors.liveRed,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: KhemraColors.liveRed,
                    height: 1.35,
                  ),
                ),
              ),
              IconButton(
                onPressed: onDismiss,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: KhemraColors.liveRed,
                ),
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton(
                onPressed: onRetry,
                style: OutlinedButton.styleFrom(
                  foregroundColor: KhemraColors.liveRed,
                  side: const BorderSide(color: KhemraColors.liveRed),
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                child: const Text('Retry'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
