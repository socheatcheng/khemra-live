import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:khemra_ai_live_test/controllers/ai_live_controller.dart';
import 'package:khemra_ai_live_test/models/ai_live_models.dart';
import 'package:khemra_ai_live_test/screens/guide_viewer_screen.dart';
import 'package:khemra_ai_live_test/services/debug_log_store.dart';
import 'package:khemra_ai_live_test/services/khemra_api_client.dart';
import 'package:khemra_ai_live_test/services/khemra_deep_link_router.dart';
import 'package:khemra_ai_live_test/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('AiLiveSource & AiLiveSourcesBundle', () {
    test('parses video source packet with viewer_url, timestamps, and deep_link', () {
      final packet = <String, dynamic>{
        'version': 1,
        'type': 'sources',
        'session_code': '550e8400-e29b-41d4-a716-446655440000',
        'timestamp_ms': 14250,
        'sources': [
          {
            'n': 1,
            'segment_id': 'a0000000-0000-4000-8000-000000000001',
            'title':
                'Complete Product Creation, Retail & Wholesale Pricing, and Catalog Publishing Workflow',
            'knowledge_title':
                'How to Add Products and Configure Retail & Wholesale Pricing in Khemra Nexus',
            'source_type': 'video',
            'file_url':
                'https://cdn.khemranexus.com/videos/khemra_nexus_add_product_km.mp4',
            'viewer_url':
                'https://ai.khemranexus.com/v1/voice/guide-viewer?token=v1.abc.sig',
            'deep_link': 'khemra://my-busines/add-item',
            'language': 'km',
            'is_fallback': false,
            'start_seconds': 0.0,
            'end_seconds': 127.1,
            'duration_seconds': 127.1,
          },
        ],
      };

      final bundle = AiLiveSourcesBundle.fromJson(packet);
      expect(bundle.sessionCode, '550e8400-e29b-41d4-a716-446655440000');
      expect(bundle.timestampMs, 14250);
      expect(bundle.sources, hasLength(1));

      final source = bundle.sources.single;
      expect(source.n, 1);
      expect(source.segmentId, 'a0000000-0000-4000-8000-000000000001');
      expect(source.isVideo, isTrue);
      expect(source.isPdf, isFalse);
      expect(source.language, 'km');
      expect(source.isFallback, isFalse);
      expect(
        source.preferredViewerUrl,
        'https://ai.khemranexus.com/v1/voice/guide-viewer?token=v1.abc.sig',
      );
      expect(source.deepLink, 'khemra://my-busines/add-item');
      expect(source.formattedTimestampRange, '0:00–2:07');
      expect(source.formattedPageRange, isNull);
    });

    test('parses PDF source packet with page range, fallback flag, and file_url fallback', () {
      final source = AiLiveSource.fromJson({
        'n': 1,
        'segment_id': 'a0000000-0000-4000-8000-000000000002',
        'title': 'Print a receipt',
        'knowledge_title': 'Getting started with your shop',
        'source_type': 'pdf',
        'file_url': 'https://cdn.khemranexus.com/docs/getting-started-en.pdf',
        'viewer_url': null,
        'deep_link': 'khemra://sales/receipts',
        'language': 'en',
        'is_fallback': true,
        'page_start': 3,
        'page_end': 4,
        'page_count': 14,
      });

      expect(source.isPdf, isTrue);
      expect(source.isVideo, isFalse);
      expect(source.isFallback, isTrue);
      expect(
        source.preferredViewerUrl,
        'https://cdn.khemranexus.com/docs/getting-started-en.pdf',
      );
      expect(source.formattedPageRange, 'p. 3–4 / 14');
      expect(source.formattedTimestampRange, isNull);
    });

    test('rejects non-HTTP(S) schemes in preferredViewerUrl and caps bundle at 3 sources', () {
      final bundle = AiLiveSourcesBundle.fromJson({
        'timestamp_ms': 5000,
        'sources': [
          {
            'n': 1,
            'title': 'Malicious scheme',
            'source_type': 'pdf',
            'viewer_url': 'javascript:alert(1)',
            'file_url': 'file:///etc/passwd',
          },
          {'n': 2, 'title': 'Guide 2', 'source_type': 'text'},
          {'n': 3, 'title': 'Guide 3', 'source_type': 'text'},
          {'n': 4, 'title': 'Guide 4 (should be trimmed)', 'source_type': 'text'},
        ],
      });

      expect(bundle.sources, hasLength(3));
      expect(bundle.sources.first.preferredViewerUrl, isNull);
      expect(bundle.sources.first.hasOpenableGuide, isFalse);
    });

    test('TranscriptTurn parses optional Phase 2 sources array', () {
      final turn = TranscriptTurn.fromJson({
        'id': 4,
        'sequence_no': 4,
        'speaker': 'assistant',
        'text': 'To add a product, open Business Management and tap Add Product.',
        'language_code': 'EN',
        'timestamp_ms': 14800,
        'sources': [
          {
            'n': 1,
            'segment_id': 'a0000000-0000-4000-8000-000000000001',
            'title': 'Add a new product',
            'knowledge_title': 'How to Add Products',
            'source_type': 'video',
            'file_url':
                'https://cdn.khemranexus.com/videos/khemra_nexus_add_product_km.mp4',
            'deep_link': 'khemra://my-busines/add-item',
            'language': 'km',
            'is_fallback': false,
            'start_seconds': 0.0,
            'end_seconds': 127.1,
            'duration_seconds': 127.1,
          },
        ],
      });

      expect(turn.hasSources, isTrue);
      expect(turn.sources, hasLength(1));
      expect(turn.sources.single.title, 'Add a new product');
      expect(
        turn.sources.single.preferredViewerUrl,
        'https://cdn.khemranexus.com/videos/khemra_nexus_add_product_km.mp4',
      );
    });
  });

  group('DeepLinkRpcRequest & DeepLinkRpcResult', () {
    test('parses valid open_deep_link JSON payload and rejects invalid JSON', () {
      final parsed = DeepLinkRpcRequest.tryParsePayload(
        jsonEncode({
          'version': 1,
          'session_code': '550e8400-e29b-41d4-a716-446655440000',
          'deep_link': '  khemra://my-busines/add-item  ',
          'title': 'Add a new product',
          'segment_id': 'a0000000-0000-4000-8000-000000000001',
        }),
      );

      expect(parsed, isNotNull);
      expect(parsed!.version, 1);
      expect(parsed.sessionCode, '550e8400-e29b-41d4-a716-446655440000');
      expect(parsed.deepLink, 'khemra://my-busines/add-item');
      expect(parsed.title, 'Add a new product');
      expect(parsed.segmentId, 'a0000000-0000-4000-8000-000000000001');

      expect(DeepLinkRpcRequest.tryParsePayload('not-json'), isNull);
      expect(DeepLinkRpcRequest.tryParsePayload('[]'), isNull);
    });

    test('serializes DeepLinkRpcResult success and failure with <=50 char reason', () {
      expect(
        jsonDecode(const DeepLinkRpcResult.success().toJsonString()),
        {'ok': true},
      );

      final fail = const DeepLinkRpcResult.failure(
        DeepLinkRpcResult.reasonUnsupportedRoute,
      );
      expect(
        jsonDecode(fail.toJsonString()),
        {'ok': false, 'reason': 'unsupported_route'},
      );

      final longReason = DeepLinkRpcResult.failure('x' * 80);
      final decodedLong =
          jsonDecode(longReason.toJsonString()) as Map<String, dynamic>;
      expect(decodedLong['ok'], isFalse);
      expect((decodedLong['reason'] as String).length, lessThanOrEqualTo(50));
    });
  });

  group('AiLiveController — sources, RPC, and video mic management', () {
    late StorageService storage;
    late DebugLogStore debugLog;
    late KhemraApiClient api;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'api_base_url': 'http://127.0.0.1:8000',
      });
      final prefs = await SharedPreferences.getInstance();
      storage = StorageService(prefs);
      debugLog = DebugLogStore();
      api = KhemraApiClient(storage: storage, debugLog: debugLog);
    });

    test('handles ai_live.ui sources packet inline in feed order without duplication', () {
      final controller = AiLiveController(api: api, debugLog: debugLog);

      final sourcesPayload = utf8.encode(
        jsonEncode({
          'version': 1,
          'type': 'sources',
          'session_code': 'sess-guide-1',
          'timestamp_ms': 14250,
          'sources': [
            {
              'n': 1,
              'segment_id': 'seg-add-product',
              'title': 'Add a new product',
              'knowledge_title': 'How to Add Products',
              'source_type': 'video',
              'file_url': 'https://cdn.khemranexus.com/videos/add_product.mp4',
              'viewer_url':
                  'https://ai.khemranexus.com/v1/voice/guide-viewer?token=v1.tok.sig',
              'deep_link': 'khemra://my-busines/add-item',
              'language': 'km',
              'is_fallback': false,
              'start_seconds': 0.0,
              'end_seconds': 127.1,
              'duration_seconds': 127.1,
            },
          ],
        }),
      );

      controller.handleUiDataPacket(
        sourcesPayload,
        topic: AiLiveController.uiDataTopic,
      );
      // Duplicate packet with same timestamp & segment updates in place
      controller.handleUiDataPacket(
        sourcesPayload,
        topic: AiLiveController.uiDataTopic,
      );
      // Followed by spoken assistant transcript
      controller.handleUiDataPacket(
        utf8.encode(
          jsonEncode({
            'version': 1,
            'type': 'transcript',
            'session_code': 'sess-guide-1',
            'sequence_no': 2,
            'speaker': 'assistant',
            'text': 'Open Business Management and tap Add Product.',
            'language_code': 'EN',
            'timestamp_ms': 14800,
          }),
        ),
        topic: AiLiveController.uiDataTopic,
      );

      expect(controller.sourcesBundles, hasLength(1));
      expect(controller.feedItems, hasLength(2));
      expect(controller.feedItems[0].type, LiveConversationItemType.sources);
      expect(
        controller.feedItems[0].sourcesBundle!.sources.single.title,
        'Add a new product',
      );
      expect(controller.feedItems[1].type, LiveConversationItemType.caption);

      // Empty sources array is ignored
      controller.handleUiDataPacket(
        utf8.encode(
          jsonEncode({
            'version': 1,
            'type': 'sources',
            'timestamp_ms': 20000,
            'sources': [],
          }),
        ),
        topic: AiLiveController.uiDataTopic,
      );
      expect(controller.sourcesBundles, hasLength(1));

      controller.dispose();
    });

    test('dispatches open_deep_link RPC payload to handler and returns JSON confirmation', () async {
      final controller = AiLiveController(api: api, debugLog: debugLog);
      DeepLinkRpcRequest? received;

      controller.onOpenDeepLinkRpc = (request) async {
        received = request;
        return const DeepLinkRpcResult.success();
      };

      final responseStr = await controller.handleOpenDeepLinkRpcPayload(
        jsonEncode({
          'version': 1,
          'session_code': 'sess-rpc-1',
          'deep_link': 'khemra://my-busines/add-item',
          'title': 'Add a new product',
          'segment_id': 'seg-1',
        }),
        callerIdentity: 'khemra-voice-agent',
        requestId: 'req-1',
      );

      expect(received, isNotNull);
      expect(received!.deepLink, 'khemra://my-busines/add-item');
      expect(jsonDecode(responseStr), {'ok': true});

      // Invalid JSON returns unsupported_route without throwing
      final badRes = await controller.handleOpenDeepLinkRpcPayload('not-json');
      expect(jsonDecode(badRes), {
        'ok': false,
        'reason': DeepLinkRpcResult.reasonUnsupportedRoute,
      });

      // Handler exception returns not_available
      controller.onOpenDeepLinkRpc = (_) async {
        throw StateError('router crashed');
      };
      final errRes = await controller.handleOpenDeepLinkRpcPayload(
        jsonEncode({'deep_link': 'khemra://my-busines/add-item'}),
      );
      expect(jsonDecode(errRes), {
        'ok': false,
        'reason': DeepLinkRpcResult.reasonNotAvailable,
      });

      controller.dispose();
    });

    test('auto-mutes mic and ducks remote audio during video guide, restores on close', () async {
      final micCalls = <bool>[];
      final remoteMuteCalls = <bool>[];
      final controller = AiLiveController(
        api: api,
        debugLog: debugLog,
        micEnabledSetter: (enabled) async => micCalls.add(enabled),
        remoteAudioMuteSetter: (muted) async => remoteMuteCalls.add(muted),
      );
      controller.setCallStateForTesting(
        AiLiveCallState.agentJoined,
        isMicMuted: false,
      );

      await controller.beginVideoGuidePlayback();
      expect(controller.isMicMuted, isTrue);
      expect(controller.isMicAutoMutedForVideo, isTrue);
      expect(micCalls, [false]);
      expect(remoteMuteCalls, [true]);

      await controller.endVideoGuidePlayback();
      expect(controller.isMicMuted, isFalse);
      expect(controller.isMicAutoMutedForVideo, isFalse);
      expect(micCalls, [false, true]);
      expect(remoteMuteCalls, [true, false]);

      controller.dispose();
    });

    test('keeps mic muted on video close if user had already muted mic beforehand', () async {
      final micCalls = <bool>[];
      final controller = AiLiveController(
        api: api,
        debugLog: debugLog,
        micEnabledSetter: (enabled) async => micCalls.add(enabled),
      );
      controller.setCallStateForTesting(
        AiLiveCallState.agentJoined,
        isMicMuted: true,
      );

      await controller.beginVideoGuidePlayback();
      expect(controller.isMicMuted, isTrue);
      expect(micCalls, isEmpty);

      await controller.endVideoGuidePlayback();
      expect(controller.isMicMuted, isTrue);
      expect(controller.isMicAutoMutedForVideo, isFalse);
      expect(micCalls, isEmpty);

      controller.dispose();
    });
  });

  group('KhemraDeepLinkRouter — allowlist and role guards', () {
    test('allows all 7 documented khemra://my-busines/* routes for seller with shop', () {
      const sellerShops = [
        AiLiveShop(id: 12, name: 'Khemra Mart', role: 'SHOP_OWNER'),
      ];
      expect(KhemraDeepLinkRouter.allowedRoutes, hasLength(7));

      for (final route in KhemraDeepLinkRouter.allowedRoutes) {
        final result = KhemraDeepLinkRouter.validateRoute(
          route,
          isAuthenticated: true,
          hasKnownShopContext: true,
          shops: sellerShops,
        );
        expect(result.ok, isTrue, reason: 'Expected $route to be allowed');
      }
    });

    test('rejects unknown, external, or misspelled routes with unsupported_route', () {
      const sellerShops = [
        AiLiveShop(id: 12, name: 'Khemra Mart', role: 'SHOP_OWNER'),
      ];
      for (final badRoute in const [
        'https://evil.example.com/phish',
        'khemra://admin/delete-all',
        'khemra://sales/receipts',
        'khemra://my-business/add-item',
        '',
      ]) {
        final result = KhemraDeepLinkRouter.validateRoute(
          badRoute,
          isAuthenticated: true,
          hasKnownShopContext: true,
          shops: sellerShops,
        );
        expect(result.ok, isFalse);
        expect(result.reason, DeepLinkRpcResult.reasonUnsupportedRoute);
      }
    });

    test('enforces seller_required and permission_denied guards on seller-only routes', () {
      // Unauthenticated -> permission_denied
      final unauth = KhemraDeepLinkRouter.validateRoute(
        'khemra://my-busines/register',
        isAuthenticated: false,
        hasKnownShopContext: false,
        shops: const [],
      );
      expect(unauth.ok, isFalse);
      expect(unauth.reason, DeepLinkRpcResult.reasonPermissionDenied);

      // Authenticated user with NO registered store:
      // - seller-only screen -> seller_required
      final noStoreAddItem = KhemraDeepLinkRouter.validateRoute(
        'khemra://my-busines/add-item',
        isAuthenticated: true,
        hasKnownShopContext: true,
        shops: const [],
      );
      expect(noStoreAddItem.ok, isFalse);
      expect(noStoreAddItem.reason, DeepLinkRpcResult.reasonSellerRequired);

      // - new seller registration & buyer screens -> allowed!
      expect(
        KhemraDeepLinkRouter.validateRoute(
          'khemra://my-busines/register',
          isAuthenticated: true,
          hasKnownShopContext: true,
          shops: const [],
        ).ok,
        isTrue,
      );
      expect(
        KhemraDeepLinkRouter.validateRoute(
          'khemra://my-busines/repay-installment',
          isAuthenticated: true,
          hasKnownShopContext: true,
          shops: const [],
        ).ok,
        isTrue,
      );

      // Authenticated user whose shop role is non-seller (e.g. VIEWER) -> permission_denied
      final viewerOnly = KhemraDeepLinkRouter.validateRoute(
        'khemra://my-busines/collect-payment',
        isAuthenticated: true,
        hasKnownShopContext: true,
        shops: const [AiLiveShop(id: 9, name: 'ReadOnly', role: 'VIEWER')],
      );
      expect(viewerOnly.ok, isFalse);
      expect(viewerOnly.reason, DeepLinkRpcResult.reasonPermissionDenied);
    });
  });

  group('GuideViewerScreen — HTTP error messages (§3)', () {
    test('maps 400, 403, and 429 to clear localized messages', () {
      expect(
        GuideViewerScreen.describeHttpError(400, isKhmer: false),
        contains('HTTP 400'),
      );
      expect(
        GuideViewerScreen.describeHttpError(403, isKhmer: false),
        contains('expired'),
      );
      expect(
        GuideViewerScreen.describeHttpError(429, isKhmer: false),
        contains('HTTP 429'),
      );
      expect(
        GuideViewerScreen.describeHttpError(403, isKhmer: true),
        contains('HTTP 403'),
      );
    });
  });
}
