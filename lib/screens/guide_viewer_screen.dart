import 'dart:async';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../controllers/ai_live_controller.dart';
import '../models/ai_live_models.dart';
import '../services/debug_log_store.dart';
import '../theme/khemra_theme.dart';
import '../widgets/khemra_app_bar.dart';

/// Zero-customization WebView Guide Viewer for PDF & Video knowledge guides (§3).
///
/// Key contract guarantees:
/// - Loads `source.viewerUrl ?? source.fileUrl` as a top-level WebView URL
///   (never inside an `<iframe>`, since gateway sets `X-Frame-Options: DENY`).
/// - Enables JS (required for PDF.js & video seek helper), iOS inline media
///   playback (`allowsInlineMediaPlayback: true`), and Android media playback.
/// - For `video` guides during an active AI Live call: automatically mutes the
///   LiveKit local microphone (and ducks remote agent audio) while open, then
///   restores on close.
/// - For `pdf` guides: keeps the microphone active so the user can keep asking
///   questions while reading.
/// - Surfaces HTTP 400 / 403 / 429 viewer errors clearly without rendering media.
class GuideViewerScreen extends StatefulWidget {
  const GuideViewerScreen({
    super.key,
    required this.source,
    required this.languageCode,
    this.liveController,
    this.debugLog,
    this.onOpenDeepLink,
  });

  final AiLiveSource source;
  final String languageCode;
  final AiLiveController? liveController;
  final DebugLogStore? debugLog;
  final VoidCallback? onOpenDeepLink;

  /// Maps gateway guide-viewer HTTP status codes (§3) to user-facing messages.
  static String describeHttpError(int statusCode, {required bool isKhmer}) {
    switch (statusCode) {
      case 400:
        return isKhmer
            ? 'តំណមគ្គុទ្ទេសក៍មិនត្រឹមត្រូវ (HTTP 400)។'
            : 'Invalid guide viewer link (HTTP 400).';
      case 403:
        return isKhmer
            ? 'តំណមគ្គុទ្ទេសក៍បានផុតកំណត់ ឬមិនមានសិទ្ធិចូលមើល (HTTP 403)។ សូមសួរ ខេមរាបុត្រ ម្ដងទៀតដើម្បីទទួលបានតំណថ្មី។'
            : 'This guide link is invalid, expired, or blocked (HTTP 403). Ask Khemra AI again for a fresh link.';
      case 429:
        return isKhmer
            ? 'មានសំណើច្រើនពេក (HTTP 429)។ សូមរង់ចាំបន្តិច ហើយសាកល្បងម្ដងទៀត។'
            : 'Too many requests (HTTP 429). Please wait a moment and retry.';
      default:
        return isKhmer
            ? 'មិនអាចផ្ទុកមគ្គុទ្ទេសក៍បានទេ (HTTP $statusCode)។'
            : 'Unable to load guide (HTTP $statusCode).';
    }
  }

  @override
  State<GuideViewerScreen> createState() => _GuideViewerScreenState();
}

class _GuideViewerScreenState extends State<GuideViewerScreen> {
  WebViewController? _webViewController;
  Uri? _targetUri;
  int _progress = 0;
  bool _hasLoadedMainPage = false;
  int? _httpErrorStatusCode;
  String? _errorMessage;

  bool get _isWebViewSupported => WebViewPlatform.instance != null;
  bool get _isKhmer => widget.languageCode == 'KH';

  @override
  void initState() {
    super.initState();
    final url = widget.source.preferredViewerUrl;
    _targetUri = url != null ? Uri.tryParse(url) : null;

    if (widget.source.isVideo) {
      unawaited(widget.liveController?.beginVideoGuidePlayback());
    }

    if (_targetUri == null) {
      _errorMessage = _isKhmer
          ? 'មិនមានតំណឯកសារមគ្គុទ្ទេសក៍ដែលអាចបើកបានទេ។'
          : 'No valid guide URL is available for this source.';
      return;
    }

    if (_isWebViewSupported) {
      _initWebView(_targetUri!);
    }
  }

  @override
  void dispose() {
    if (widget.source.isVideo) {
      unawaited(widget.liveController?.endVideoGuidePlayback());
    }
    super.dispose();
  }

  void _initWebView(Uri uri) {
    PlatformWebViewControllerCreationParams params =
        const PlatformWebViewControllerCreationParams();
    if (WebViewPlatform.instance is WebKitWebViewPlatform) {
      params = WebKitWebViewControllerCreationParams(
        allowsInlineMediaPlayback: true,
        mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
      );
    } else if (WebViewPlatform.instance is AndroidWebViewPlatform) {
      params = AndroidWebViewControllerCreationParams();
    }

    final controller = WebViewController.fromPlatformCreationParams(params)
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(
        widget.source.isVideo ? const Color(0xFF0F172A) : KhemraColors.surface,
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (!mounted) return;
            setState(() => _progress = progress.clamp(0, 100));
          },
          onPageStarted: (_) {
            if (!mounted) return;
            setState(() {
              _httpErrorStatusCode = null;
              _errorMessage = null;
              _progress = 10;
            });
          },
          onPageFinished: (_) {
            if (!mounted) return;
            setState(() {
              _hasLoadedMainPage = true;
              _progress = 100;
            });
          },
          onNavigationRequest: (request) {
            final nextUri = Uri.tryParse(request.url);
            if (nextUri == null) return NavigationDecision.prevent;
            final scheme = nextUri.scheme.toLowerCase();
            if (scheme == 'http' || scheme == 'https') {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
          onHttpError: (HttpResponseError error) {
            final status = error.response?.statusCode;
            if (status == null || status < 400) return;
            final errUri = error.request?.uri ?? error.response?.uri;
            final isMainTarget = _isLikelyMainRequest(errUri);
            if (!isMainTarget && _hasLoadedMainPage) return;

            widget.debugLog?.error(
              'Guide viewer HTTP $status',
              detail: errUri?.toString() ?? _targetUri.toString(),
              statusCode: status,
            );
            if (!mounted) return;
            setState(() {
              _httpErrorStatusCode = status;
              _errorMessage = _friendlyHttpError(status);
            });
          },
          onWebResourceError: (WebResourceError error) {
            if (error.isForMainFrame == false) return;
            widget.debugLog?.error(
              'Guide viewer load error (${error.errorCode})',
              detail: error.description,
            );
            if (!mounted) return;
            setState(() {
              _errorMessage = _isKhmer
                  ? 'មិនអាចផ្ទុកមគ្គុទ្ទេសក៍បានទេ (${error.description})។'
                  : 'Unable to load guide (${error.description}).';
            });
          },
        ),
      );

    if (controller.platform is AndroidWebViewController) {
      final androidCtrl = controller.platform as AndroidWebViewController;
      unawaited(androidCtrl.setMediaPlaybackRequiresUserGesture(false));
    }

    _webViewController = controller;
    widget.debugLog?.info(
      'Opening guide viewer (${widget.source.sourceType ?? "guide"})',
      detail: uri.replace(queryParameters: const {}).toString(),
    );
    unawaited(controller.loadRequest(uri));
  }

  bool _isLikelyMainRequest(Uri? candidate) {
    final target = _targetUri;
    if (candidate == null || target == null) return true;
    return candidate.host == target.host && candidate.path == target.path;
  }

  String _friendlyHttpError(int statusCode) {
    return GuideViewerScreen.describeHttpError(
      statusCode,
      isKhmer: _isKhmer,
    );
  }

  void _reload() {
    final uri = _targetUri;
    final ctrl = _webViewController;
    if (uri == null || ctrl == null) return;
    setState(() {
      _httpErrorStatusCode = null;
      _errorMessage = null;
      _hasLoadedMainPage = false;
      _progress = 10;
    });
    unawaited(ctrl.loadRequest(uri));
  }

  @override
  Widget build(BuildContext context) {
    final source = widget.source;
    final subtitleParts = <String>[
      if (source.isVideo) 'VIDEO' else if (source.isPdf) 'PDF' else 'GUIDE',
      if (source.formattedTimestampRange != null)
        source.formattedTimestampRange!,
      if (source.formattedPageRange != null) source.formattedPageRange!,
      if (source.language != null)
        source.isFallback
            ? '${source.language!.toUpperCase()} (${_isKhmer ? "ភាសាជំនួស" : "Fallback"})'
            : source.language!.toUpperCase(),
    ];

    return Scaffold(
      backgroundColor: source.isVideo
          ? const Color(0xFF0F172A)
          : KhemraColors.surface,
      appBar: KhemraAppBar(
        title: source.title,
        leadingIcon: Icons.close_rounded,
        leadingTooltip: _isKhmer ? 'បិទ' : 'Close',
        onLeadingPressed: () => Navigator.of(context).pop(),
        extraAction: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (source.hasDeepLink && widget.onOpenDeepLink != null)
              IconButton(
                tooltip: _isKhmer ? 'បើកទំព័រ' : 'Open Screen',
                icon: const Icon(
                  Icons.open_in_new_rounded,
                  size: 20,
                  color: KhemraColors.navyPrimary,
                ),
                onPressed: () {
                  final callback = widget.onOpenDeepLink;
                  Navigator.of(context).pop();
                  callback?.call();
                },
              ),
            if (_webViewController != null)
              IconButton(
                tooltip: _isKhmer ? 'ផ្ទុកឡើងវិញ' : 'Reload',
                icon: const Icon(
                  Icons.refresh_rounded,
                  size: 20,
                  color: KhemraColors.navyPrimary,
                ),
                onPressed: _reload,
              ),
          ],
        ),
      ),
      body: Column(
        children: [
          // Metadata strip
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: const BoxDecoration(
              color: KhemraColors.canvas,
              border: Border(bottom: BorderSide(color: KhemraColors.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    subtitleParts.join(' • '),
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
                if (source.viewerUrl != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: KhemraColors.positiveGreenSoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'Signed Viewer',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: KhemraColors.positiveGreen,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Live call mic status banner (§3.4)
          if (widget.liveController != null)
            ListenableBuilder(
              listenable: widget.liveController!,
              builder: (context, _) {
                final live = widget.liveController!;
                if (!live.isInCall) return const SizedBox.shrink();
                return _LiveCallGuideStatusBar(
                  isVideo: source.isVideo,
                  isKhmer: _isKhmer,
                  isMicMuted: live.isMicMuted,
                  onToggleMic: source.isVideo || !live.isLiveConnected
                      ? null
                      : live.toggleMicMute,
                );
              },
            ),

          if (_isWebViewSupported && _errorMessage == null && _progress < 100)
            LinearProgressIndicator(
              value: _progress > 0 ? _progress / 100.0 : null,
              minHeight: 2.5,
              backgroundColor: KhemraColors.border,
              color: KhemraColors.navyPrimary,
            ),

          // Main content: WebView, HTTP/Network Error, or Headless Test Fallback
          Expanded(
            child: _errorMessage != null
                ? _GuideViewerErrorState(
                    statusCode: _httpErrorStatusCode,
                    message: _errorMessage!,
                    isKhmer: _isKhmer,
                    canRetry:
                        _webViewController != null &&
                        _httpErrorStatusCode != 403 &&
                        _httpErrorStatusCode != 400,
                    onRetry: _reload,
                    onClose: () => Navigator.of(context).pop(),
                  )
                : (_isWebViewSupported && _webViewController != null)
                ? WebViewWidget(controller: _webViewController!)
                : _GuideViewerFallbackPreview(
                    source: source,
                    targetUrl: _targetUri.toString(),
                    isKhmer: _isKhmer,
                  ),
          ),
        ],
      ),
    );
  }
}

class _LiveCallGuideStatusBar extends StatelessWidget {
  const _LiveCallGuideStatusBar({
    required this.isVideo,
    required this.isKhmer,
    required this.isMicMuted,
    this.onToggleMic,
  });

  final bool isVideo;
  final bool isKhmer;
  final bool isMicMuted;
  final VoidCallback? onToggleMic;

  @override
  Widget build(BuildContext context) {
    final bgColor = isVideo
        ? KhemraColors.warningAmberSoft
        : KhemraColors.positiveGreenSoft;
    final fgColor = isVideo
        ? KhemraColors.warningAmber
        : KhemraColors.positiveGreen;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      color: bgColor,
      child: Row(
        children: [
          Icon(
            isVideo
                ? Icons.mic_off_rounded
                : (isMicMuted ? Icons.mic_off_rounded : Icons.mic_rounded),
            size: 16,
            color: fgColor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isVideo
                  ? (isKhmer
                        ? 'បានបិទមីក្រូហ្វូន AI Live ពេលមើលវីដេអូ • បិទទំព័រនេះដើម្បីបន្តសន្ទនា'
                        : 'AI Live mic muted during video • Close to resume call')
                  : (isKhmer
                        ? 'AI Live កំពុងដំណើរការ • អ្នកអាចសួរសំណួរបន្តពេលអាន PDF'
                        : 'AI Live active • Keep asking questions while reading'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: fgColor,
                fontFamilyFallback: KhemraTheme.fontFallbacks,
              ),
            ),
          ),
          if (onToggleMic != null) ...[
            const SizedBox(width: 8),
            InkWell(
              onTap: onToggleMic,
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: KhemraColors.surface,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  isMicMuted
                      ? (isKhmer ? 'បើកមីក្រូ' : 'Unmute')
                      : (isKhmer ? 'បិទមីក្រូ' : 'Mute'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: KhemraColors.navyPrimary,
                    fontFamilyFallback: KhemraTheme.fontFallbacks,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _GuideViewerErrorState extends StatelessWidget {
  const _GuideViewerErrorState({
    required this.statusCode,
    required this.message,
    required this.isKhmer,
    required this.canRetry,
    required this.onRetry,
    required this.onClose,
  });

  final int? statusCode;
  final String message;
  final bool isKhmer;
  final bool canRetry;
  final VoidCallback onRetry;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: KhemraColors.surface,
      padding: const EdgeInsets.all(24),
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: const BoxDecoration(
                color: KhemraColors.liveRedSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(
                statusCode == 403
                    ? Icons.lock_clock_outlined
                    : Icons.error_outline_rounded,
                size: 28,
                color: KhemraColors.liveRed,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              statusCode != null
                  ? 'Guide Unavailable (HTTP $statusCode)'
                  : (isKhmer ? 'មិនអាចបើកមគ្គុទ្ទេសក៍' : 'Guide Unavailable'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: KhemraColors.navyPrimary,
                fontFamilyFallback: KhemraTheme.fontFallbacks,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: KhemraColors.textSecondary,
                height: 1.45,
                fontFamilyFallback: KhemraTheme.fontFallbacks,
              ),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (canRetry)
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: Text(isKhmer ? 'សាកល្បងម្ដងទៀត' : 'Retry'),
                  ),
                OutlinedButton(
                  onPressed: onClose,
                  child: Text(isKhmer ? 'បិទ' : 'Close'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Deterministic preview rendered in headless tests / non-WebView platforms.
class _GuideViewerFallbackPreview extends StatelessWidget {
  const _GuideViewerFallbackPreview({
    required this.source,
    required this.targetUrl,
    required this.isKhmer,
  });

  final AiLiveSource source;
  final String targetUrl;
  final bool isKhmer;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: KhemraColors.canvas,
      padding: const EdgeInsets.all(20),
      alignment: Alignment.center,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: KhemraColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: KhemraColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              source.isVideo
                  ? Icons.ondemand_video_rounded
                  : Icons.picture_as_pdf_rounded,
              size: 40,
              color: KhemraColors.navyPrimary,
            ),
            const SizedBox(height: 10),
            Text(
              source.isVideo ? 'HTML5 Video Guide Viewer' : 'PDF.js Guide Viewer',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: KhemraColors.navyPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              source.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: KhemraColors.textPrimary,
                fontFamilyFallback: KhemraTheme.fontFallbacks,
              ),
            ),
            const SizedBox(height: 8),
            SelectableText(
              targetUrl,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                color: KhemraColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
