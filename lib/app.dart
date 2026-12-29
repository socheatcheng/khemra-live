import 'package:flutter/material.dart';

import 'controllers/ai_live_controller.dart';
import 'controllers/auth_controller.dart';
import 'controllers/minute_tracker_controller.dart';
import 'controllers/session_history_controller.dart';
import 'screens/ai_live_screen.dart';
import 'screens/login_screen.dart';
import 'services/debug_log_store.dart';
import 'services/khemra_api_client.dart';
import 'services/khemra_deep_link_router.dart';
import 'services/storage_service.dart';
import 'theme/khemra_theme.dart';
import 'widgets/ai_live_floating_mini_bar.dart';

class KhemraAiLiveApp extends StatefulWidget {
  const KhemraAiLiveApp({
    super.key,
    required this.storage,
    this.apiClient,
    this.debugLog,
    this.liveController,
  });

  final StorageService storage;
  final KhemraApiClient? apiClient;
  final DebugLogStore? debugLog;
  final AiLiveController? liveController;

  @override
  State<KhemraAiLiveApp> createState() => _KhemraAiLiveAppState();
}

class _KhemraAiLiveAppState extends State<KhemraAiLiveApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late final AiLiveRouteObserver _routeObserver;
  late final DebugLogStore _debugLog;
  late final KhemraApiClient _api;
  late final AuthController _authController;
  late final AiLiveController _liveController;
  late final SessionHistoryController _historyController;
  late final MinuteTrackerController _minuteController;
  late final KhemraDeepLinkRouter _deepLinkRouter;

  @override
  void initState() {
    super.initState();
    _routeObserver = AiLiveRouteObserver();
    _debugLog = widget.debugLog ?? DebugLogStore();
    _api =
        widget.apiClient ??
        KhemraApiClient(storage: widget.storage, debugLog: _debugLog);
    _authController = AuthController(
      storage: widget.storage,
      api: _api,
      debugLog: _debugLog,
    );
    _liveController =
        widget.liveController ??
        AiLiveController(api: _api, debugLog: _debugLog);
    _historyController = SessionHistoryController(
      api: _api,
      debugLog: _debugLog,
    );
    _minuteController = MinuteTrackerController(
      api: _api,
      debugLog: _debugLog,
    );
    _deepLinkRouter = KhemraDeepLinkRouter(
      navigatorKey: _navigatorKey,
      routeObserver: _routeObserver,
      authController: _authController,
      liveController: _liveController,
      debugLog: _debugLog,
    );
    _liveController.onOpenDeepLinkRpc = _deepLinkRouter.openFromAiLive;
    _authController.initialize();
  }

  @override
  void dispose() {
    if (_liveController.onOpenDeepLinkRpc == _deepLinkRouter.openFromAiLive) {
      _liveController.onOpenDeepLinkRpc = null;
    }
    if (widget.liveController == null) {
      _liveController.dispose();
    }
    _historyController.dispose();
    _minuteController.dispose();
    _authController.dispose();
    _routeObserver.dispose();
    if (widget.debugLog == null) {
      _debugLog.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      navigatorObservers: [_routeObserver],
      title: 'ខេមរាបុត្រ • Khemra AI Live',
      debugShowCheckedModeBanner: false,
      theme: KhemraTheme.build(),
      builder: (context, child) {
        return Stack(
          children: [
            ?child,
            ListenableBuilder(
              listenable: Listenable.merge([
                _authController,
                _liveController,
                _routeObserver,
              ]),
              builder: (context, _) {
                if (!_liveController.isInCall ||
                    _routeObserver.isAtRoot ||
                    _routeObserver.isGuideViewerOpen) {
                  return const SizedBox.shrink();
                }
                return Align(
                  alignment: Alignment.bottomCenter,
                  child: AiLiveFloatingMiniBar(
                    controller: _liveController,
                    languageCode: _authController.languageCode,
                    onReturnToCall: _deepLinkRouter.returnToAiLive,
                    onEndCall: () =>
                        _liveController.endCall(endReason: 'user_ended'),
                  ),
                );
              },
            ),
          ],
        );
      },
      home: ListenableBuilder(
        listenable: _authController,
        builder: (context, _) {
          if (_authController.isInitializing) {
            return const Scaffold(
              backgroundColor: KhemraColors.surface,
              body: Center(
                child: CircularProgressIndicator(
                  color: KhemraColors.navyPrimary,
                ),
              ),
            );
          }

          if (!_authController.isAuthenticated) {
            return LoginScreen(
              authController: _authController,
              debugLog: _debugLog,
            );
          }

          return AiLiveScreen(
            authController: _authController,
            liveController: _liveController,
            historyController: _historyController,
            minuteController: _minuteController,
            deepLinkRouter: _deepLinkRouter,
            debugLog: _debugLog,
          );
        },
      ),
    );
  }
}
