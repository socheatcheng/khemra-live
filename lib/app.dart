import 'package:flutter/material.dart';

import 'controllers/ai_live_controller.dart';
import 'controllers/auth_controller.dart';
import 'controllers/minute_tracker_controller.dart';
import 'controllers/session_history_controller.dart';
import 'screens/ai_live_screen.dart';
import 'screens/login_screen.dart';
import 'services/debug_log_store.dart';
import 'services/khemra_api_client.dart';
import 'services/storage_service.dart';
import 'theme/khemra_theme.dart';

class KhemraAiLiveApp extends StatefulWidget {
  const KhemraAiLiveApp({
    super.key,
    required this.storage,
    this.apiClient,
    this.debugLog,
  });

  final StorageService storage;
  final KhemraApiClient? apiClient;
  final DebugLogStore? debugLog;

  @override
  State<KhemraAiLiveApp> createState() => _KhemraAiLiveAppState();
}

class _KhemraAiLiveAppState extends State<KhemraAiLiveApp> {
  late final DebugLogStore _debugLog;
  late final KhemraApiClient _api;
  late final AuthController _authController;
  late final AiLiveController _liveController;
  late final SessionHistoryController _historyController;
  late final MinuteTrackerController _minuteController;

  @override
  void initState() {
    super.initState();
    _debugLog = widget.debugLog ?? DebugLogStore();
    _api =
        widget.apiClient ??
        KhemraApiClient(storage: widget.storage, debugLog: _debugLog);
    _authController = AuthController(
      storage: widget.storage,
      api: _api,
      debugLog: _debugLog,
    );
    _liveController = AiLiveController(api: _api, debugLog: _debugLog);
    _historyController = SessionHistoryController(
      api: _api,
      debugLog: _debugLog,
    );
    _minuteController = MinuteTrackerController(
      api: _api,
      debugLog: _debugLog,
    );
    _authController.initialize();
  }

  @override
  void dispose() {
    _liveController.dispose();
    _historyController.dispose();
    _minuteController.dispose();
    _authController.dispose();
    if (widget.debugLog == null) {
      _debugLog.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ខេមរាបុត្រ • Khemra AI Live',
      debugShowCheckedModeBanner: false,
      theme: KhemraTheme.build(),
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
            debugLog: _debugLog,
          );
        },
      ),
    );
  }
}
