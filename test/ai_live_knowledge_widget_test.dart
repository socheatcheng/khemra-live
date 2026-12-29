import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:khemra_ai_live_test/app.dart';
import 'package:khemra_ai_live_test/controllers/ai_live_controller.dart';
import 'package:khemra_ai_live_test/controllers/auth_controller.dart';
import 'package:khemra_ai_live_test/controllers/session_history_controller.dart';
import 'package:khemra_ai_live_test/models/ai_live_models.dart';
import 'package:khemra_ai_live_test/screens/ai_live_screen.dart';
import 'package:khemra_ai_live_test/screens/guide_viewer_screen.dart';
import 'package:khemra_ai_live_test/screens/session_detail_screen.dart';
import 'package:khemra_ai_live_test/services/debug_log_store.dart';
import 'package:khemra_ai_live_test/services/khemra_api_client.dart';
import 'package:khemra_ai_live_test/services/storage_service.dart';
import 'package:khemra_ai_live_test/theme/khemra_theme.dart';
import 'package:khemra_ai_live_test/widgets/ai_live_floating_mini_bar.dart';
import 'package:khemra_ai_live_test/widgets/ai_live_sources_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _utf8Json(Map<String, dynamic> data, [int statusCode = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(data)),
    statusCode,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  testWidgets(
    'Live sources card renders without auto-opening WebView; Video mutes/restores mic while PDF keeps mic active',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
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
      final mockClient = MockClient(
        (_) async => _utf8Json({
          'data': {'count': 0, 'next': null, 'previous': null, 'results': []},
        }),
      );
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
      final micCalls = <bool>[];
      final live = AiLiveController(
        api: api,
        debugLog: debugLog,
        micEnabledSetter: (enabled) async => micCalls.add(enabled),
      );
      final history = SessionHistoryController(api: api, debugLog: debugLog);

      live.setCallStateForTesting(
        AiLiveCallState.agentJoined,
        isMicMuted: false,
        shops: const [
          AiLiveShop(id: 12, name: 'Khemra Mart', role: 'SHOP_OWNER'),
        ],
        sessionCode: 'sess-guide-live',
      );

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
      await tester.pump();

      // Emit sources packet with 1 Video + 1 PDF (fallback language)
      live.handleUiDataPacket(
        utf8.encode(
          jsonEncode({
            'version': 1,
            'type': 'sources',
            'session_code': 'sess-guide-live',
            'timestamp_ms': 14250,
            'sources': [
              {
                'n': 1,
                'segment_id': 'seg-vid-1',
                'title': 'Add a new product',
                'knowledge_title': 'How to Add Products in Khemra Nexus',
                'source_type': 'video',
                'file_url': 'https://cdn.khemranexus.com/videos/add_product.mp4',
                'viewer_url':
                    'https://ai.khemranexus.com/v1/voice/guide-viewer?token=v1.vid.sig',
                'deep_link': 'khemra://my-busines/add-item',
                'language': 'km',
                'is_fallback': false,
                'start_seconds': 0.0,
                'end_seconds': 127.1,
                'duration_seconds': 127.1,
              },
              {
                'n': 2,
                'segment_id': 'seg-pdf-2',
                'title': 'Print a receipt',
                'knowledge_title': 'Getting started with your shop',
                'source_type': 'pdf',
                'file_url': 'https://cdn.khemranexus.com/docs/getting-started-en.pdf',
                'viewer_url':
                    'https://ai.khemranexus.com/v1/voice/guide-viewer?token=v1.pdf.sig',
                'language': 'en',
                'is_fallback': true,
                'page_start': 3,
                'page_end': 4,
                'page_count': 14,
              },
            ],
          }),
        ),
        topic: AiLiveController.uiDataTopic,
      );
      await tester.pump(const Duration(milliseconds: 300));

      // Guide card appears inline and does NOT auto-open GuideViewerScreen
      expect(find.byType(GuideViewerScreen), findsNothing);
      expect(find.text('Khemra Guides'), findsOneWidget);
      expect(find.text('Add a new product'), findsOneWidget);
      expect(find.text('0:00–2:07'), findsOneWidget);
      expect(find.text('Print a receipt'), findsOneWidget);
      expect(find.text('p. 3–4 / 14'), findsOneWidget);
      expect(find.text('EN • Fallback'), findsOneWidget);
      expect(micCalls, isEmpty);

      // Tap Video guide -> opens GuideViewerScreen, auto-mutes mic
      await tester.ensureVisible(find.text('Watch Video'));
      await tester.tap(find.text('Watch Video'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(GuideViewerScreen), findsOneWidget);
      expect(find.text('HTML5 Video Guide Viewer'), findsOneWidget);
      expect(
        find.text(
          'https://ai.khemranexus.com/v1/voice/guide-viewer?token=v1.vid.sig',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('mic muted during video'), findsOneWidget);
      expect(live.isMicMuted, isTrue);
      expect(micCalls, [false]);

      // Close Video viewer -> restores mic
      await tester.tap(find.byTooltip('Close'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.byType(GuideViewerScreen), findsNothing);
      expect(live.isMicMuted, isFalse);
      expect(micCalls, [false, true]);

      // Tap PDF guide -> opens GuideViewerScreen, keeps mic active!
      await tester.ensureVisible(find.text('View PDF'));
      await tester.tap(find.text('View PDF'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(GuideViewerScreen), findsOneWidget);
      expect(find.text('PDF.js Guide Viewer'), findsOneWidget);
      expect(
        find.textContaining('Keep asking questions while reading'),
        findsOneWidget,
      );
      expect(live.isMicMuted, isFalse);
      expect(micCalls, [false, true]);

      await tester.tap(find.byTooltip('Close'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      auth.dispose();
      live.dispose();
      history.dispose();
    },
  );

  testWidgets(
    'Voice RPC open_deep_link navigates to allowlisted screen with floating AI Live mini-bar and refuses unauthorized routes',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'api_base_url': 'http://127.0.0.1:8000',
        'access_token': 'acc-token',
        'refresh_token': 'ref-token',
        'language_code': 'EN',
      });
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      final debugLog = DebugLogStore();

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/v1/public/user/my-profile') {
          return _utf8Json({
            'data': {
              'results': {'fullname': 'Seller Tester', 'user_code': 'KN001'},
            },
          });
        }
        if (req.url.path == '/api/v18/public/ai-live-session/get-list') {
          return _utf8Json({
            'data': {'count': 0, 'next': null, 'previous': null, 'results': []},
          });
        }
        return _utf8Json({});
      });

      final api = KhemraApiClient(
        storage: storage,
        debugLog: debugLog,
        httpClient: mockClient,
      );
      final live = AiLiveController(
        api: api,
        debugLog: debugLog,
        micEnabledSetter: (_) async {},
      );

      await tester.pumpWidget(
        KhemraAiLiveApp(
          storage: storage,
          apiClient: api,
          debugLog: debugLog,
          liveController: live,
        ),
      );
      await tester.pumpAndSettle();

      // Simulate active call with a seller shop
      live.setCallStateForTesting(
        AiLiveCallState.agentJoined,
        isMicMuted: false,
        shops: const [
          AiLiveShop(id: 12, name: 'Khemra Mart', role: 'SHOP_OWNER'),
        ],
        sessionCode: 'sess-rpc-live',
      );
      await tester.pump();

      // 1. Unsupported route -> refused, stays on AI Live screen
      final unsupportedRes = await live.handleOpenDeepLinkRpcPayload(
        jsonEncode({
          'version': 1,
          'session_code': 'sess-rpc-live',
          'deep_link': 'khemra://unknown/screen',
          'title': 'Unknown',
        }),
      );
      await tester.pump();
      expect(jsonDecode(unsupportedRes), {
        'ok': false,
        'reason': DeepLinkRpcResult.reasonUnsupportedRoute,
      });
      expect(find.byType(AiLiveFloatingMiniBar), findsNothing);

      // 2. Allowlisted seller route -> navigates to Add Product + shows floating mini-bar
      final okRes = await live.handleOpenDeepLinkRpcPayload(
        jsonEncode({
          'version': 1,
          'session_code': 'sess-rpc-live',
          'deep_link': 'khemra://my-busines/add-item',
          'title': 'Add a new product',
          'segment_id': 'seg-add-item',
        }),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(
        jsonDecode(okRes),
        {'ok': true},
        reason: debugLog.entries
            .map((e) => '${e.title}: ${e.detail}')
            .join('\n'),
      );
      expect(find.text('Add Product'), findsAtLeastNWidgets(1));
      expect(find.text('khemra://my-busines/add-item'), findsOneWidget);
      expect(find.text('Opened via Voice RPC'), findsOneWidget);
      expect(find.byType(AiLiveFloatingMiniBar), findsOneWidget);
      expect(find.textContaining('Tap to return to call'), findsOneWidget);

      // 3. Tap floating mini-bar -> returns to AI Live root and hides mini-bar
      await tester.tap(find.textContaining('Tap to return to call'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.byType(AiLiveFloatingMiniBar), findsNothing);

      // 4. Seller-only route when user has NO registered shop -> seller_required
      live.setCallStateForTesting(
        AiLiveCallState.agentJoined,
        isMicMuted: false,
        shops: const [],
        sessionCode: 'sess-rpc-live',
      );
      final noShopRes = await live.handleOpenDeepLinkRpcPayload(
        jsonEncode({
          'version': 1,
          'session_code': 'sess-rpc-live',
          'deep_link': 'khemra://my-busines/create-invoice',
        }),
      );
      await tester.pump();
      expect(jsonDecode(noShopRes), {
        'ok': false,
        'reason': DeepLinkRpcResult.reasonSellerRequired,
      });

      // Avoid disposing live before widget tree unmounts
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      live.dispose();
    },
  );

  testWidgets('SessionDetailScreen renders persisted Phase 2 guide sources under assistant turns', (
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

    final mockClient = MockClient((req) async {
      if (req.url.path == '/api/v18/public/ai-live-session/get-detail') {
        return _utf8Json({
          'data': {
            'results': {
              'id': 7,
              'session_code': 'sess-hist-guide',
              'room_name': 'khemra-ai-live-007',
              'title': 'Product Guide Help',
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
                  'speaker': 'assistant',
                  'text': 'Open Business Management and tap Add Product.',
                  'sources': [
                    {
                      'n': 1,
                      'segment_id': 'seg-1',
                      'title': 'Add a new product',
                      'knowledge_title': 'How to Add Products',
                      'source_type': 'video',
                      'file_url':
                          'https://cdn.khemranexus.com/videos/add_product.mp4',
                      'deep_link': 'khemra://my-busines/add-item',
                      'language': 'km',
                      'start_seconds': 0.0,
                      'end_seconds': 127.1,
                    },
                  ],
                },
              ],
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
    final history = SessionHistoryController(api: api, debugLog: debugLog);

    await tester.pumpWidget(
      MaterialApp(
        theme: KhemraTheme.build(),
        home: SessionDetailScreen(
          sessionCode: 'sess-hist-guide',
          languageCode: 'EN',
          historyController: history,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Khemra Guides'), findsOneWidget);
    expect(find.text('Add a new product'), findsOneWidget);
    expect(find.text('Watch Video'), findsOneWidget);

    history.dispose();
  });

  testWidgets('AiLiveSourcesCard and AiLiveFloatingMiniBar fit cleanly on 320px width', (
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
    live.setCallStateForTesting(AiLiveCallState.agentJoined);

    const sources = [
      AiLiveSource(
        n: 1,
        title:
            'Complete Product Creation, Retail & Wholesale Pricing, and Catalog Publishing Workflow',
        knowledgeTitle:
            'How to Add Products and Configure Retail & Wholesale Pricing in Khemra Nexus',
        sourceType: 'video',
        viewerUrl:
            'https://ai.khemranexus.com/v1/voice/guide-viewer?token=v1.tok.sig',
        deepLink: 'khemra://my-busines/add-item',
        language: 'km',
        isFallback: true,
        startSeconds: 12,
        endSeconds: 135,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: KhemraTheme.build(),
        home: Scaffold(
          body: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    AiLiveSourcesCard(
                      sources: sources,
                      isKhmer: true,
                      onOpenGuide: (_) {},
                      onOpenDeepLink: (_) {},
                    ),
                  ],
                ),
              ),
              AiLiveFloatingMiniBar(
                controller: live,
                languageCode: 'KH',
                onReturnToCall: () {},
                onEndCall: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('មគ្គុទ្ទេសក៍ណែនាំ'), findsOneWidget);
    expect(find.text('LIVE'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    live.dispose();
  });

  testWidgets('GuideViewerScreen renders error state when source URL is missing or unsafe', (
    tester,
  ) async {
    const unsafeSource = AiLiveSource(
      n: 1,
      title: 'Tampered Guide',
      sourceType: 'pdf',
      viewerUrl: 'javascript:alert(1)',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: KhemraTheme.build(),
        home: const GuideViewerScreen(
          source: unsafeSource,
          languageCode: 'EN',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Guide Unavailable'), findsOneWidget);
    expect(find.text('PDF.js Guide Viewer'), findsNothing);
  });
}
