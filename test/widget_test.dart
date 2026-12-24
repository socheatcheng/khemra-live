import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:khemra_ai_live_test/app.dart';
import 'package:khemra_ai_live_test/controllers/ai_live_controller.dart';
import 'package:khemra_ai_live_test/controllers/auth_controller.dart';
import 'package:khemra_ai_live_test/controllers/session_history_controller.dart';
import 'package:khemra_ai_live_test/screens/ai_live_screen.dart';
import 'package:khemra_ai_live_test/screens/session_detail_screen.dart';
import 'package:khemra_ai_live_test/screens/session_history_screen.dart';
import 'package:khemra_ai_live_test/services/debug_log_store.dart';
import 'package:khemra_ai_live_test/services/khemra_api_client.dart';
import 'package:khemra_ai_live_test/services/storage_service.dart';
import 'package:khemra_ai_live_test/theme/khemra_theme.dart';
import 'package:khemra_ai_live_test/widgets/live_voice_overlay_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _utf8Json(Map<String, dynamic> data, [int statusCode = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(data)),
    statusCode,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  testWidgets('Full Phone OTP login -> AI Live -> Menu -> Analytics flow', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'api_base_url': 'http://127.0.0.1:8000',
    });
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    final debugLog = DebugLogStore();

    final mockClient = MockClient((req) async {
      if (req.url.path == '/api/v1/public/send-to-phone') {
        return http.Response(
          jsonEncode({
            'success': {
              'devcode': 'SENDPHONE200',
              'text': null,
              'check_user': true,
            },
          }),
          200,
        );
      }
      if (req.url.path == '/api/v1/public/register-user') {
        return http.Response(
          jsonEncode({
            'data': {
              'results': {
                'refresh_token': 'ref-token',
                'access_token': 'acc-token',
                'new_user': false,
                'user_code': 'KN123400000001',
              },
            },
          }),
          200,
        );
      }
      if (req.url.path == '/api/v1/public/user/my-profile') {
        return http.Response(
          jsonEncode({
            'data': {
              'results': {
                'fullname': 'AI Live Tester',
                'user_code': 'KN123400000001',
              },
            },
          }),
          200,
        );
      }
      if (req.url.path == '/api/v18/public/ai-live-session/get-list') {
        return _utf8Json({
          'data': {
            'next': null,
            'previous': null,
            'count': 1,
            'results': [
              {
                'id': 1,
                'session_code': '550e8400-e29b-41d4-a716-446655440000',
                'room_name': 'khemra-ai-live-550e8400',
                'title': 'សង្ខេបការលក់ប្រចាំខែ',
                'ai_live_session_status_ref': {'id': 3, 'code': 'COMPLETED'},
                'ai_live_session_status': {
                  'id': 5,
                  'name': 'Completed',
                  'language_code': 'KH',
                },
                'language_code': 'KH',
                'max_duration_seconds': 900,
                'duration_seconds': 45,
                'billed_minutes': '0.75',
                'estimated_cost_usd': '0.0360',
              },
            ],
          },
        });
      }
      return http.Response('{}', 200);
    });

    final api = KhemraApiClient(
      storage: storage,
      debugLog: debugLog,
      httpClient: mockClient,
    );

    await tester.pumpWidget(
      KhemraAiLiveApp(storage: storage, apiClient: api, debugLog: debugLog),
    );
    await tester.pumpAndSettle();

    // 1. Verify Login Screen renders Khemra branding, Dev Server & LAN presets, health check, and Phone OTP flow
    expect(find.text('ខេមរាបុត្រ'), findsOneWidget);
    expect(find.text('Dev Server (khemra-dev-api)'), findsOneWidget);
    expect(find.text('LAN Wi-Fi (172.16.10.197)'), findsOneWidget);
    expect(find.text('Test /health/'), findsOneWidget);
    expect(find.text('Step 1: Send OTP'), findsOneWidget);

    await tester.tap(find.text('Test /health/'));
    await tester.pumpAndSettle();
    expect(find.textContaining('/health/ (200 OK)'), findsOneWidget);

    await tester.ensureVisible(find.widgetWithText(TextField, 'Phone Number'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Phone Number'),
      '+85512345678',
    );
    await tester.ensureVisible(find.text('Step 1: Send OTP'));
    await tester.tap(find.text('Step 1: Send OTP'));
    await tester.pumpAndSettle();
    expect(find.textContaining('SENDPHONE200'), findsOneWidget);

    await tester.ensureVisible(find.text('Step 2: Verify & Login'));
    await tester.tap(find.text('Step 2: Verify & Login'));
    await tester.pumpAndSettle();

    // 2. Verify AI Live main screen renders mockup elements
    expect(find.text('ខេមរាបុត្រ'), findsOneWidget);
    expect(find.text('\$1,420'), findsOneWidget);
    expect(find.text('KH'), findsOneWidget);
    expect(find.text('EN'), findsOneWidget);

    // 3. Open right-hand Menu Drawer matching `menu` mockup
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    expect(find.text('ការជជែកថ្មី'), findsOneWidget);
    expect(find.text('សំឡេងផ្ទាល់'), findsOneWidget);
    expect(find.text('ប្រវត្តិការជជែក'), findsOneWidget);
    expect(find.text('សង្ខេបការលក់ប្រចាំខែ'), findsOneWidget);

    // 4. Navigate to Analytics screen matching `analytic` mockup
    await tester.tap(find.text('របាយការណ៍វិភាគ'));
    await tester.pumpAndSettle();
    expect(find.text('\$41,800'), findsOneWidget);
    expect(find.text('ចំណូល ធៀបនឹង ចំណាយ (6 ខែ)'), findsOneWidget);
    expect(find.text('ទំនិញលក់ដាច់ជាងគេ'), findsOneWidget);
  });

  testWidgets('SessionHistory inline End button and SessionDetail transcripts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({
      'api_base_url': 'http://127.0.0.1:8000',
      'access_token': 'acc-token',
      'refresh_token': 'ref-token',
      'language_code': 'EN',
    });
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    final debugLog = DebugLogStore();

    var activeEnded = false;
    final mockClient = MockClient((req) async {
      if (req.url.path == '/api/v18/public/ai-live-session/get-list') {
        return http.Response(
          jsonEncode({
            'data': {
              'count': 1,
              'next': null,
              'previous': null,
              'results': [
                {
                  'id': 2,
                  'session_code': 'sess-active-001',
                  'room_name': 'khemra-ai-live-001',
                  'title': 'Monthly Income Summary',
                  'ai_live_session_status_ref': {
                    'id': activeEnded ? 3 : 2,
                    'code': activeEnded ? 'COMPLETED' : 'ACTIVE',
                  },
                  'ai_live_session_status': {
                    'id': activeEnded ? 5 : 2,
                    'name': activeEnded ? 'Completed' : 'Active',
                    'language_code': 'EN',
                  },
                  'language_code': 'EN',
                  'max_duration_seconds': 900,
                  'duration_seconds': 30,
                  'billed_minutes': '0.50',
                  'estimated_cost_usd': '0.0240',
                },
              ],
            },
          }),
          200,
        );
      }
      if (req.url.path == '/api/v18/public/ai-live-session/end') {
        activeEnded = true;
        return http.Response(
          jsonEncode({
            'messages': {
              'devcode': 'AiLiveSessionEnd200',
              'text': 'Ended',
              'data': {
                'session_code': 'sess-active-001',
                'room_name': 'khemra-ai-live-001',
                'status': 'COMPLETED',
                'closed': true,
                'already_closed': false,
                'room_closed': true,
              },
            },
          }),
          200,
        );
      }
      if (req.url.path == '/api/v18/public/ai-live-session/get-detail') {
        return _utf8Json({
          'data': {
            'results': {
              'id': 2,
              'session_code': 'sess-active-001',
              'room_name': 'khemra-ai-live-001',
              'title': 'Monthly Income Summary',
              'ai_live_session_status_ref': {'id': 3, 'code': 'COMPLETED'},
              'ai_live_session_status': {
                'id': 5,
                'name': 'Completed',
                'language_code': 'EN',
              },
              'language_code': 'EN',
              'max_duration_seconds': 900,
              'duration_seconds': 30,
              'billed_minutes': '0.50',
              'estimated_cost_usd': '0.0240',
              'end_reason': 'user_ended',
              'transcripts': [
                {
                  'id': 1,
                  'sequence_no': 1,
                  'speaker': 'user',
                  'text': 'What is my income summary for this month?',
                },
                {
                  'id': 2,
                  'sequence_no': 2,
                  'speaker': 'assistant',
                  'text': 'Your net income this month is \$10,300.',
                  'charts': [
                    {
                      'chart_id': 'chart-income-01',
                      'intent_name': 'income_summary',
                      'chart_type': 'bar',
                      'title': 'Sales by Shop (Last 30 Days)',
                      'subtitle': 'Total: \$10,300 · 28 orders',
                      'currency': 'USD',
                      'language_code': 'EN',
                      'library': 'echarts',
                      'option': {
                        'xAxis': {
                          'type': 'category',
                          'data': ['Shop A', 'Shop B'],
                        },
                        'yAxis': {'type': 'value'},
                        'series': [
                          {
                            'name': 'Income',
                            'type': 'bar',
                            'data': [6300, 4000],
                          },
                        ],
                      },
                    },
                  ],
                },
              ],
            },
          },
        });
      }
      return http.Response('{}', 200);
    });

    final api = KhemraApiClient(
      storage: storage,
      debugLog: debugLog,
      httpClient: mockClient,
    );
    final auth = AuthController(
      storage: storage,
      api: api,
      debugLog: debugLog,
    );
    final history = SessionHistoryController(api: api, debugLog: debugLog);

    await tester.pumpWidget(
      MaterialApp(
        theme: KhemraTheme.build(),
        home: Builder(
          builder: (context) => SessionHistoryScreen(
            authController: auth,
            historyController: history,
            onSelectSession: (session) {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SessionDetailScreen(
                    sessionCode: session.sessionCode,
                    languageCode: 'EN',
                    historyController: history,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Active row displays session title, code, and inline End button
    expect(find.text('Monthly Income Summary'), findsOneWidget);
    expect(find.text('sess-active-001'), findsOneWidget);
    expect(find.text('End'), findsOneWidget);

    await tester.tap(find.text('End'));
    await tester.pumpAndSettle();
    expect(activeEnded, isTrue);
    expect(find.text('Completed (COMPLETED)'), findsOneWidget);

    // Tap row -> opens Session Detail with session title, transcripts, and chart
    await tester.tap(find.text('Monthly Income Summary'));
    await tester.pumpAndSettle();
    expect(find.text('Monthly Income Summary'), findsAtLeastNWidgets(1));
    expect(
      find.text('What is my income summary for this month?'),
      findsOneWidget,
    );
    expect(
      find.text('Your net income this month is \$10,300.'),
      findsOneWidget,
    );
    expect(find.text('Sales by Shop (Last 30 Days)'), findsOneWidget);
    expect(find.text('Total: \$10,300 · 28 orders'), findsOneWidget);
    expect(find.text('USD'), findsOneWidget);

    auth.dispose();
    history.dispose();
  });

  testWidgets('LiveVoiceOverlayCard renders LIVE indicator and controls on 320px width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    final debugLog = DebugLogStore();
    final api = KhemraApiClient(storage: storage, debugLog: debugLog);
    final live = AiLiveController(api: api, debugLog: debugLog);

    await tester.pumpWidget(
      MaterialApp(
        theme: KhemraTheme.build(),
        home: Scaffold(
          body: Center(
            child: LiveVoiceOverlayCard(
              controller: live,
              languageCode: 'KH',
              onEndCall: () {},
              onOpenDebugLog: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('LIVE'), findsOneWidget);
    expect(find.text('បញ្ចប់'), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);

    live.dispose();
  });

  testWidgets('AiLiveScreen renders live interactive charts and transcripts from ai_live.ui', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'api_base_url': 'http://127.0.0.1:8000',
      'access_token': 'acc-token',
      'refresh_token': 'ref-token',
      'language_code': 'EN',
    });
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    final debugLog = DebugLogStore();
    final mockClient = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'data': {'count': 0, 'next': null, 'previous': null, 'results': []},
        }),
        200,
      ),
    );
    final api = KhemraApiClient(
      storage: storage,
      debugLog: debugLog,
      httpClient: mockClient,
    );
    final auth = AuthController(storage: storage, api: api, debugLog: debugLog);
    final live = AiLiveController(api: api, debugLog: debugLog);
    final history = SessionHistoryController(api: api, debugLog: debugLog);

    await tester.pumpWidget(
      MaterialApp(
        theme: KhemraTheme.build(),
        home: AiLiveScreen(
          authController: auth,
          liveController: live,
          historyController: history,
          debugLog: debugLog,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Simulate receiving live chart + assistant transcript via ai_live.ui
    live.handleUiDataPacket(
      utf8.encode(
        jsonEncode({
          'version': 1,
          'type': 'chart',
          'session_code': 'sess-live-01',
          'chart': {
            'chart_id': 'live-chart-1',
            'intent_name': 'sales_summary',
            'chart_type': 'bar',
            'title': 'Live Sales Breakdown',
            'subtitle': 'Total: \$2,140.50 · 28 orders',
            'currency': 'USD',
            'language_code': 'EN',
            'library': 'echarts',
            'option': {
              'xAxis': {
                'type': 'category',
                'data': ['Shop A', 'Shop B'],
              },
              'yAxis': {'type': 'value'},
              'series': [
                {
                  'name': 'Sales',
                  'type': 'bar',
                  'data': [1250.5, 890.0],
                },
              ],
            },
          },
          'timestamp_ms': 18100,
        }),
      ),
      topic: AiLiveController.uiDataTopic,
    );
    live.handleUiDataPacket(
      utf8.encode(
        jsonEncode({
          'version': 1,
          'type': 'transcript',
          'session_code': 'sess-live-01',
          'sequence_no': 4,
          'speaker': 'assistant',
          'text': 'Your total sales over the last 30 days are \$2,140.50.',
          'language_code': 'EN',
          'timestamp_ms': 18420,
        }),
      ),
      topic: AiLiveController.uiDataTopic,
    );
    await tester.pumpAndSettle();

    expect(find.text('Live Sales Breakdown'), findsOneWidget);
    expect(find.text('Total: \$2,140.50 · 28 orders'), findsOneWidget);
    expect(
      find.text('Your total sales over the last 30 days are \$2,140.50.'),
      findsOneWidget,
    );

    auth.dispose();
    live.dispose();
    history.dispose();
  });

  testWidgets('AiLiveScreen sends REST text chat, shows charts, and continues past session by text', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'api_base_url': 'http://127.0.0.1:8000',
      'access_token': 'acc-token',
      'refresh_token': 'ref-token',
      'language_code': 'EN',
    });
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    final debugLog = DebugLogStore();
    final sentSessionCodes = <String?>[];

    final mockClient = MockClient((req) async {
      if (req.url.path == '/api/v18/public/ai-live-session/get-list') {
        return _utf8Json({
          'data': {
            'count': 1,
            'next': null,
            'previous': null,
            'results': [
              {
                'id': 5,
                'session_code': 'old-sess-005',
                'room_name': 'khemra-ai-live-005',
                'title': 'Last Week Sales',
                'ai_live_session_status_ref': {'id': 3, 'code': 'COMPLETED'},
                'ai_live_session_status': {
                  'id': 5,
                  'name': 'Completed',
                  'language_code': 'EN',
                },
                'language_code': 'EN',
                'max_duration_seconds': 900,
              },
            ],
          },
        });
      }
      if (req.url.path == '/api/v18/public/ai-live-session/get-detail') {
        return _utf8Json({
          'data': {
            'results': {
              'id': 5,
              'session_code': 'old-sess-005',
              'room_name': 'khemra-ai-live-005',
              'title': 'Last Week Sales',
              'ai_live_session_status_ref': {'id': 3, 'code': 'COMPLETED'},
              'ai_live_session_status': {
                'id': 5,
                'name': 'Completed',
                'language_code': 'EN',
              },
              'language_code': 'EN',
              'max_duration_seconds': 900,
              'transcripts': [
                {
                  'id': 1,
                  'sequence_no': 1,
                  'speaker': 'user',
                  'text': 'How were sales last week?',
                },
                {
                  'id': 2,
                  'sequence_no': 2,
                  'speaker': 'assistant',
                  'text': 'Sales last week were \$850.',
                },
              ],
            },
          },
        });
      }
      if (req.url.path == '/api/v18/public/ai-live-session/message') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        sentSessionCodes.add(body['session_code']?.toString());
        return _utf8Json({
          'messages': {
            'devcode': 'AiLiveTextMessage200',
            'text': 'AI text message processed successfully.',
            'data': {
              'session_code': body['session_code'] ?? 'new-text-sess-001',
              'is_new_session': body['session_code'] == null,
              'title': body['session_code'] == null
                  ? 'Monthly Revenue Check'
                  : 'Last Week Sales',
              'language_code': 'EN',
              'default_shop_id': 12,
              'shops': [
                {'id': 12, 'name': 'Khemra Mart', 'role': 'SHOP_OWNER'},
              ],
              'user_turn': {
                'id': 3,
                'sequence_no': 3,
                'speaker': 'user',
                'text': body['message'],
                'language_code': 'EN',
              },
              'assistant_turn': {
                'id': 4,
                'sequence_no': 4,
                'speaker': 'assistant',
                'text': 'This month sales are \$1,200.',
                'language_code': 'EN',
                'charts': [],
              },
            },
          },
        });
      }
      return _utf8Json({});
    });

    final api = KhemraApiClient(
      storage: storage,
      debugLog: debugLog,
      httpClient: mockClient,
    );
    final auth = AuthController(storage: storage, api: api, debugLog: debugLog);
    final live = AiLiveController(api: api, debugLog: debugLog);
    final history = SessionHistoryController(api: api, debugLog: debugLog);

    await tester.pumpWidget(
      MaterialApp(
        theme: KhemraTheme.build(),
        home: AiLiveScreen(
          authController: auth,
          liveController: live,
          historyController: history,
          debugLog: debugLog,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Type a text message and tap Send -> starts new REST text session
    await tester.enterText(find.byType(TextField), 'What are my sales?');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded).last);
    await tester.pumpAndSettle();

    expect(sentSessionCodes, [null]);
    expect(find.text('What are my sales?'), findsOneWidget);
    expect(find.text('This month sales are \$1,200.'), findsOneWidget);
    expect(find.text('Monthly Revenue Check'), findsOneWidget);
    expect(find.text('Continue Voice'), findsOneWidget);

    // 2. Open Session History -> Session Detail -> tap Continue Text
    await tester.tap(find.byTooltip('Session History'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Last Week Sales'));
    await tester.pumpAndSettle();

    expect(find.text('Continue Voice'), findsOneWidget);
    expect(find.text('Continue Text'), findsOneWidget);
    await tester.tap(find.text('Continue Text'));
    await tester.pumpAndSettle();

    // Prior transcripts from old-sess-005 are visible in AiLiveScreen
    expect(find.text('How were sales last week?'), findsOneWidget);
    expect(find.text('Sales last week were \$850.'), findsOneWidget);

    // Sending a follow-up text message passes old-sess-005 to POST /message
    await tester.enterText(find.byType(TextField), 'And this week?');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded).last);
    await tester.pumpAndSettle();

    expect(sentSessionCodes, [null, 'old-sess-005']);
    expect(find.text('And this week?'), findsOneWidget);

    auth.dispose();
    live.dispose();
    history.dispose();
  });
}
