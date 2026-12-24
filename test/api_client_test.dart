import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:khemra_ai_live_test/controllers/ai_live_controller.dart';
import 'package:khemra_ai_live_test/models/ai_live_models.dart';
import 'package:khemra_ai_live_test/services/api_exceptions.dart';
import 'package:khemra_ai_live_test/services/debug_log_store.dart';
import 'package:khemra_ai_live_test/services/khemra_api_client.dart';
import 'package:khemra_ai_live_test/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late StorageService storage;
  late DebugLogStore debugLog;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'api_base_url': 'http://127.0.0.1:8000',
    });
    final prefs = await SharedPreferences.getInstance();
    storage = StorageService(prefs);
    debugLog = DebugLogStore();
  });

  group('StorageService', () {
    test('Defaults to Khemra dev server URL and migrates legacy local URL once', () async {
      SharedPreferences.setMockInitialValues({});
      var prefs = await SharedPreferences.getInstance();
      var freshStorage = StorageService(prefs);
      expect(
        freshStorage.baseUrl,
        'https://khemra-dev-api.khemranexus.com',
      );

      // Existing install with legacy local URL and local tokens gets migrated once
      SharedPreferences.setMockInitialValues({
        'api_base_url': 'http://10.0.2.2:8000',
        'access_token': 'local-access',
        'refresh_token': 'local-refresh',
      });
      prefs = await SharedPreferences.getInstance();
      final legacyStorage = StorageService(prefs);
      await legacyStorage.migrateToDefaultServerIfNeeded();

      expect(
        legacyStorage.baseUrl,
        'https://khemra-dev-api.khemranexus.com',
      );
      expect(legacyStorage.accessToken, isNull);
      expect(legacyStorage.refreshToken, isNull);

      // Subsequent manual switch to localhost is preserved across future startups
      await legacyStorage.setBaseUrl('http://127.0.0.1:8000');
      await legacyStorage.migrateToDefaultServerIfNeeded();
      expect(legacyStorage.baseUrl, 'http://127.0.0.1:8000');
    });
  });

  group('KhemraApiClient', () {
    test('Phone OTP send-to-phone and register-user parse exact envelopes', () async {
      final requests = <http.Request>[];
      final mockClient = MockClient((req) async {
        requests.add(req);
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
          expect(req.headers['Content-Type'], contains('application/json'));
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['phone_number'], '+85512345678');
          expect(body['pin_code'], '123456');
          return http.Response(
            jsonEncode({
              'data': {
                'results': {
                  'refresh_token': 'ref-123',
                  'access_token': 'acc-123',
                  'new_user': false,
                  'user_code': 'KN123400000001',
                  'key': null,
                },
              },
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final api = KhemraApiClient(
        storage: storage,
        debugLog: debugLog,
        httpClient: mockClient,
      );

      final otp = await api.sendOtp('+85512345678');
      expect(otp.devcode, 'SENDPHONE200');
      expect(otp.checkUser, isTrue);

      final tokens = await api.verifyOtpAndRegister(
        phoneNumber: '+85512345678',
        pinCode: '123456',
        fullname: 'AI Live Tester',
      );
      expect(tokens.accessToken, 'acc-123');
      expect(tokens.refreshToken, 'ref-123');
      expect(tokens.userCode, 'KN123400000001');
      expect(requests.length, 2);
    });

    test('Automatically refreshes expired token using trailing-slash refresh endpoint', () async {
      await storage.saveTokens(
        accessToken: 'expired-token',
        refreshToken: 'valid-refresh',
      );

      var profileCalls = 0;
      var refreshPath = '';
      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/v1/public/user/my-profile') {
          profileCalls++;
          if (req.headers['Authorization'] == 'Bearer expired-token') {
            return http.Response(
              jsonEncode({
                'errors': {
                  'devcode': 'TokenInvalid401',
                  'text': 'Token expired',
                },
              }),
              401,
            );
          }
          expect(req.headers['Authorization'], 'Bearer fresh-token');
          return http.Response(
            jsonEncode({
              'data': {
                'results': {
                  'fullname': 'Sok Dara',
                  'user_code': 'KN0001',
                },
              },
            }),
            200,
          );
        }
        if (req.url.path == '/api/v1/auth/token/refresh/') {
          refreshPath = req.url.path;
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['refresh'], 'valid-refresh');
          return http.Response(jsonEncode({'access': 'fresh-token'}), 200);
        }
        return http.Response('Not found', 404);
      });

      final api = KhemraApiClient(
        storage: storage,
        debugLog: debugLog,
        httpClient: mockClient,
      );

      final profile = await api.getMyProfile(languageCode: 'EN');
      expect(profileCalls, 2);
      expect(refreshPath, '/api/v1/auth/token/refresh/');
      expect(profile.displayName, 'Sok Dara');
      expect(storage.accessToken, 'fresh-token');
    });

    test('AI Live start, end, list, and detail parse exact response shapes', () async {
      await storage.saveTokens(
        accessToken: 'acc-live',
        refreshToken: 'ref-live',
      );

      final mockClient = MockClient((req) async {
        expect(req.headers['Authorization'], 'Bearer acc-live');
        if (req.url.path == '/api/v18/public/ai-live-session/add') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['language_code'], 'KH');
          expect(body['ecom_shop_chanel_id'], 12);
          return http.Response(
            jsonEncode({
              'messages': {
                'devcode': 'AiLiveSession200',
                'text': 'AI live session started successfully.',
                'data': {
                  'session_code': '550e8400-e29b-41d4-a716-446655440000',
                  'room_name': 'khemra-ai-live-550e8400',
                  'room_token': 'lk-jwt',
                  'livekit_url': 'wss://example.livekit.cloud',
                  'max_duration_seconds': 900,
                  'language_code': 'KH',
                  'provider_used': 'direct',
                  'default_shop_id': 12,
                  'shops': [
                    {'id': 12, 'name': 'Coffee Flower', 'role': 'SHOP_OWNER'},
                  ],
                },
              },
            }),
            200,
          );
        }
        if (req.url.path == '/api/v18/public/ai-live-session/end') {
          return http.Response(
            jsonEncode({
              'messages': {
                'devcode': 'AiLiveSessionEnd200',
                'text': 'AI live session ended successfully.',
                'data': {
                  'session_code': '550e8400-e29b-41d4-a716-446655440000',
                  'room_name': 'khemra-ai-live-550e8400',
                  'status': 'COMPLETED',
                  'closed': true,
                  'already_closed': false,
                  'room_closed': true,
                  'duration_seconds': 45,
                  'billed_minutes': '0.75',
                  'estimated_cost_usd': '0.0360',
                  'end_reason': 'user_ended',
                },
              },
            }),
            200,
          );
        }
        if (req.url.path == '/api/v18/public/ai-live-session/get-detail') {
          expect(
            req.url.queryParameters['session_code'],
            '550e8400-e29b-41d4-a716-446655440000',
          );
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'data': {
                  'results': {
                    'id': 1,
                    'session_code': '550e8400-e29b-41d4-a716-446655440000',
                    'room_name': 'khemra-ai-live-550e8400',
                    'title': 'Monthly Shop Sales Overview',
                    'ai_live_session_status_ref': {'id': 3, 'code': 'COMPLETED'},
                    'ai_live_session_status': {
                      'id': 5,
                      'name': 'Completed',
                      'language_code': 'EN',
                    },
                    'language_code': 'EN',
                    'max_duration_seconds': 900,
                    'duration_seconds': 45,
                    'billed_minutes': '0.75',
                    'estimated_cost_usd': '0.0360',
                    'transcripts': [
                      {
                        'id': 11,
                        'sequence_no': 2,
                        'speaker': 'assistant',
                        'text': 'Over the last 30 days, you had 12 orders.',
                        'timestamp_ms': 6800,
                        'charts': [
                          {
                            'chart_id': '9f8c2a1b-7d3e-4c11-9a22-123456789abc',
                            'intent_name': 'sales_summary',
                            'chart_type': 'bar',
                            'title': 'Sales by Shop (Last 30 Days)',
                            'subtitle': 'Total: \$2,140.50 · 28 orders',
                            'currency': 'USD',
                            'language_code': 'EN',
                            'library': 'echarts',
                            'option': {
                              'tooltip': {'trigger': 'axis', 'confine': true},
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
                        ],
                      },
                      {
                        'id': 10,
                        'sequence_no': 1,
                        'speaker': 'user',
                        'text': 'How were my sales in the last 30 days?',
                        'timestamp_ms': 4200,
                        'charts': null,
                      },
                    ],
                  },
                },
              }),
            ),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('Not found', 404);
      });

      final api = KhemraApiClient(
        storage: storage,
        debugLog: debugLog,
        httpClient: mockClient,
      );

      final started = await api.startAiLiveSession(
        languageCode: 'KH',
        ecomShopChanelId: 12,
      );
      expect(started.sessionCode, '550e8400-e29b-41d4-a716-446655440000');
      expect(started.shops.single.name, 'Coffee Flower');
      expect(started.defaultShopId, 12);

      final ended = await api.endAiLiveSession(
        sessionCode: started.sessionCode,
      );
      expect(ended.status, 'COMPLETED');
      expect(ended.durationSeconds, 45);
      expect(ended.estimatedCostUsd, '0.0360');

      final detail = await api.getSessionDetail(
        sessionCode: started.sessionCode,
        languageCode: 'EN',
      );
      expect(detail.summary.title, 'Monthly Shop Sales Overview');
      expect(detail.summary.hasTitle, isTrue);
      expect(detail.transcripts.length, 2);
      // Sorted by sequence_no even if returned out of order
      expect(detail.transcripts.first.sequenceNo, 1);
      expect(detail.transcripts.first.isUser, isTrue);
      expect(detail.transcripts.first.charts, isEmpty);
      expect(detail.transcripts.last.sequenceNo, 2);
      expect(detail.transcripts.last.isUser, isFalse);
      expect(detail.transcripts.last.hasCharts, isTrue);
      final chart = detail.transcripts.last.charts.single;
      expect(chart.chartId, '9f8c2a1b-7d3e-4c11-9a22-123456789abc');
      expect(chart.chartType, 'bar');
      expect(chart.title, 'Sales by Shop (Last 30 Days)');
      expect(chart.currency, 'USD');
      expect(chart.library, 'echarts');
      expect(chart.option['series'], isA<List>());
    });

    test('403 AiLiveShopAccessDenied403 does NOT trigger session expiry', () async {
      await storage.saveTokens(accessToken: 'acc-1', refreshToken: 'ref-1');
      var expiredCalled = false;

      final mockClient = MockClient((req) async {
        return http.Response(
          jsonEncode({
            'errors': {
              'devcode': 'AiLiveShopAccessDenied403',
              'text': 'Not authorized for shop 999',
            },
          }),
          403,
        );
      });

      final api = KhemraApiClient(
        storage: storage,
        debugLog: debugLog,
        httpClient: mockClient,
        onSessionExpired: () => expiredCalled = true,
      );

      await expectLater(
        () => api.startAiLiveSession(languageCode: 'EN', ecomShopChanelId: 999),
        throwsA(
          isA<ApiException>()
              .having((e) => e.isShopAccessDenied, 'isShopAccessDenied', isTrue)
              .having((e) => e.isTokenInvalid, 'isTokenInvalid', isFalse),
        ),
      );
      expect(expiredCalled, isFalse);
    });

    test('Decodes Khmer UTF-8 session title and chart labels even without charset header', () async {
      await storage.saveTokens(accessToken: 'acc-kh', refreshToken: 'ref-kh');

      final mockClient = MockClient((req) async {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'data': {
                'count': 1,
                'next': null,
                'previous': null,
                'results': [
                  {
                    'id': 101,
                    'session_code': '550e8400-e29b-41d4-a716-446655440000',
                    'room_name': 'khemra-ai-live-550e8400',
                    'title': 'សង្ខេបការលក់ប្រចាំខែ',
                    'ai_live_session_status_ref': {'id': 3, 'code': 'COMPLETED'},
                    'ai_live_session_status': {
                      'id': 6,
                      'name': 'បានបញ្ចប់',
                      'language_code': 'KH',
                    },
                    'language_code': 'KH',
                    'max_duration_seconds': 900,
                  },
                ],
              },
            }),
          ),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final api = KhemraApiClient(
        storage: storage,
        debugLog: debugLog,
        httpClient: mockClient,
      );

      final list = await api.listSessions(languageCode: 'KH');
      expect(list.results.single.title, 'សង្ខេបការលក់ប្រចាំខែ');
      expect(list.results.single.statusName, 'បានបញ្ចប់');
    });

    test('AI Live continue session parses Direct Mode resume payload and error codes', () async {
      await storage.saveTokens(accessToken: 'acc-cont', refreshToken: 'ref-cont');

      final mockClient = MockClient((req) async {
        expect(req.url.path, '/api/v18/public/ai-live-session/continue');
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        if (body['session_code'] == 'not-resumable-01') {
          return http.Response(
            jsonEncode({
              'errors': {
                'devcode': 'AiLiveSessionNotResumable400',
                'text': 'Session is FAILED and cannot be resumed.',
              },
            }),
            400,
          );
        }
        expect(body['session_code'], '550e8400-e29b-41d4-a716-446655440000');
        expect(body['language_code'], 'KH');
        expect(body['ecom_shop_chanel_id'], 12);
        return http.Response(
          jsonEncode({
            'messages': {
              'devcode': 'AiLiveSessionContinue200',
              'text': 'AI live session continued successfully.',
              'data': {
                'session_code': '550e8400-e29b-41d4-a716-446655440000',
                'room_name': 'khemra-ai-live-550e8400-e29b-41d4-a716-446655440000-r2',
                'room_token': 'lk-jwt-r2',
                'livekit_url': 'wss://example.livekit.cloud',
                'max_duration_seconds': 900,
                'language_code': 'KH',
                'provider_used': 'direct',
                'default_shop_id': 12,
                'shops': [
                  {'id': 12, 'name': 'Khemra Mart', 'role': 'SHOP_OWNER'},
                ],
                'is_resumed': true,
                'segment_no': 2,
                'sequence_offset': 14,
                'title': 'Monthly Sales Review',
              },
            },
          }),
          200,
        );
      });

      final api = KhemraApiClient(
        storage: storage,
        debugLog: debugLog,
        httpClient: mockClient,
      );

      final resumed = await api.continueAiLiveSession(
        sessionCode: '550e8400-e29b-41d4-a716-446655440000',
        languageCode: 'KH',
        ecomShopChanelId: 12,
      );
      expect(resumed.isResumed, isTrue);
      expect(resumed.segmentNo, 2);
      expect(resumed.sequenceOffset, 14);
      expect(resumed.title, 'Monthly Sales Review');
      expect(resumed.roomName, endsWith('-r2'));
      expect(resumed.shops.single.name, 'Khemra Mart');

      await expectLater(
        () => api.continueAiLiveSession(sessionCode: 'not-resumable-01'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.isSessionNotResumable,
            'isSessionNotResumable',
            isTrue,
          ),
        ),
      );
    });

    test('AI Live REST text message parses new/continued turns, charts, and 409 live-chat error', () async {
      await storage.saveTokens(accessToken: 'acc-msg', refreshToken: 'ref-msg');

      final mockClient = MockClient((req) async {
        expect(req.url.path, '/api/v18/public/ai-live-session/message');
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        if (body['session_code'] == 'active-live-call') {
          return http.Response(
            jsonEncode({
              'errors': {
                'devcode': 'AiLiveSessionActiveUseLiveChat409',
                'text': 'Session is active; use lk.chat.',
              },
            }),
            409,
          );
        }
        final isNew = !body.containsKey('session_code');
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'messages': {
                'devcode': 'AiLiveTextMessage200',
                'text': 'AI text message processed successfully.',
                'data': {
                  'session_code': '550e8400-e29b-41d4-a716-446655440000',
                  'is_new_session': isNew,
                  'title': 'Monthly Sales Review',
                  'language_code': 'KH',
                  'default_shop_id': 12,
                  'shops': [
                    {'id': 12, 'name': 'Khemra Mart', 'role': 'SHOP_OWNER'},
                  ],
                  'user_turn': {
                    'id': 15,
                    'sequence_no': 15,
                    'speaker': 'user',
                    'text': body['message'],
                    'language_code': 'KH',
                    'timestamp_ms': null,
                    'charts': null,
                    'created_at': '2026-12-22T09:40:00',
                  },
                  'assistant_turn': {
                    'id': 16,
                    'sequence_no': 16,
                    'speaker': 'assistant',
                    'text': 'ការលក់សរុបខែនេះគឺ ៣០០.០០ ដុល្លារ។',
                    'language_code': 'KH',
                    'timestamp_ms': null,
                    'charts': [
                      {
                        'chart_id': 'chart-msg-1',
                        'intent_name': 'sales_summary',
                        'chart_type': 'bar',
                        'title': 'ការលក់តាមហាង',
                        'library': 'echarts',
                        'option': {
                          'xAxis': {'type': 'category', 'data': ['Khemra Mart']},
                          'yAxis': {'type': 'value'},
                          'series': [
                            {'type': 'bar', 'data': [300.0]},
                          ],
                        },
                      },
                    ],
                    'created_at': '2026-12-22T09:40:01',
                  },
                },
              },
            }),
          ),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final api = KhemraApiClient(
        storage: storage,
        debugLog: debugLog,
        httpClient: mockClient,
      );

      final res = await api.sendAiLiveTextMessage(
        message: 'តើខែនេះហាងខ្ញុំលក់បានប៉ុន្មាន?',
        languageCode: 'KH',
      );
      expect(res.isNewSession, isTrue);
      expect(res.sessionCode, '550e8400-e29b-41d4-a716-446655440000');
      expect(res.userTurn.sequenceNo, 15);
      expect(res.assistantTurn.sequenceNo, 16);
      expect(res.assistantTurn.charts.single.title, 'ការលក់តាមហាង');

      await expectLater(
        () => api.sendAiLiveTextMessage(
          message: 'Hello',
          sessionCode: 'active-live-call',
        ),
        throwsA(
          isA<ApiException>()
              .having(
                (e) => e.isActiveSessionUseLiveChat,
                'isActiveSessionUseLiveChat',
                isTrue,
              )
              .having((e) => e.isSessionConflict, 'isSessionConflict', isFalse),
        ),
      );
    });
  });

  group('AiLiveController', () {
    test('Handles 409 conflict and recovers open ACTIVE session via /get-list + /end', () async {
      await storage.saveTokens(accessToken: 'acc-1', refreshToken: 'ref-1');
      final endedCodes = <String>[];

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/v18/public/ai-live-session/add') {
          return http.Response(
            jsonEncode({
              'errors': {
                'devcode': 'AiLiveSessionConflict409',
                'text': 'User already has an active session.',
              },
            }),
            409,
          );
        }
        if (req.url.path == '/api/v18/public/ai-live-session/get-list') {
          expect(req.url.queryParameters['status_code'], 'ACTIVE');
          return http.Response(
            jsonEncode({
              'data': {
                'count': 1,
                'next': null,
                'previous': null,
                'results': [
                  {
                    'id': 9,
                    'session_code': 'stuck-session-001',
                    'room_name': 'khemra-ai-live-stuck',
                    'ai_live_session_status_ref': {'id': 2, 'code': 'ACTIVE'},
                    'ai_live_session_status': {
                      'id': 2,
                      'name': 'Active',
                      'language_code': 'EN',
                    },
                    'language_code': 'EN',
                    'max_duration_seconds': 900,
                  },
                ],
              },
            }),
            200,
          );
        }
        if (req.url.path == '/api/v18/public/ai-live-session/end') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          endedCodes.add(body['session_code'].toString());
          return http.Response(
            jsonEncode({
              'messages': {
                'devcode': 'AiLiveSessionEnd200',
                'text': 'Ended',
                'data': {
                  'session_code': body['session_code'],
                  'room_name': 'khemra-ai-live-stuck',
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
        return http.Response('Not found', 404);
      });

      final api = KhemraApiClient(
        storage: storage,
        debugLog: debugLog,
        httpClient: mockClient,
      );
      final controller = AiLiveController(
        api: api,
        debugLog: debugLog,
        micPermissionRequester: () async => true,
      );

      final started = await controller.startCall(languageCode: 'EN');
      expect(started, isFalse);
      expect(controller.hasSessionConflict, isTrue);

      final recovered = await controller.recoverActiveSessionAndRetry(
        languageCode: 'EN',
        retryStart: false,
      );
      expect(recovered, isTrue);
      expect(controller.hasSessionConflict, isFalse);
      expect(endedCodes, ['stuck-session-001']);

      controller.dispose();
    });

    test('Live caption upsert appends chunks per streamId and replaces on new streamId', () {
      final api = KhemraApiClient(storage: storage, debugLog: debugLog);
      final controller = AiLiveController(api: api, debugLog: debugLog);
      final now = DateTime(2026, 12, 15, 9, 30);

      controller.upsertTranscriptionChunk(
        segmentId: 'seg-1',
        streamId: 'stream-a',
        speaker: 'assistant',
        chunkText: 'Hello ',
        isFinal: false,
        timestamp: now,
      );
      controller.upsertTranscriptionChunk(
        segmentId: 'seg-1',
        streamId: 'stream-a',
        speaker: 'assistant',
        chunkText: 'world',
        isFinal: false,
        timestamp: now,
      );
      expect(controller.captions.length, 1);
      expect(controller.captions.first.text, 'Hello world');
      expect(controller.captions.first.isFinal, isFalse);

      // Finalized stream replaces partial text for same segmentId
      controller.upsertTranscriptionChunk(
        segmentId: 'seg-1',
        streamId: 'stream-b',
        speaker: 'assistant',
        chunkText: 'Hello world!',
        isFinal: true,
        timestamp: now,
      );
      expect(controller.captions.length, 1);
      expect(controller.captions.first.text, 'Hello world!');
      expect(controller.captions.first.isFinal, isTrue);

      controller.dispose();
    });

    test('Chunked UTF-8 decoding handles 3-byte Khmer characters split across chunks', () async {
      const sample = 'សួស្តី តើការលក់ថ្ងៃនេះបានប៉ុន្មាន?';
      final bytes = utf8.encode(sample);
      final api = KhemraApiClient(storage: storage, debugLog: debugLog);
      final controller = AiLiveController(api: api, debugLog: debugLog);
      final now = DateTime(2026, 12, 15, 9, 45);

      // Split right inside 3-byte Khmer UTF-8 characters (every 4 bytes)
      final byteChunks = <List<int>>[
        for (var i = 0; i < bytes.length; i += 4)
          bytes.sublist(i, (i + 4).clamp(0, bytes.length)),
      ];

      await controller.consumeTranscriptionByteChunks(
        chunks: Stream.fromIterable(byteChunks),
        segmentId: 'kh-1',
        streamId: 'kh-stream-1',
        speaker: 'user',
        isFinal: true,
        timestamp: now,
      );

      expect(controller.captions.single.text, sample);
      expect(controller.captions.single.text.contains('\uFFFD'), isFalse);
      controller.dispose();
    });

    test('Handles ai_live.ui transcript and chart data packets with ordering and deduplication', () {
      final api = KhemraApiClient(storage: storage, debugLog: debugLog);
      final controller = AiLiveController(api: api, debugLog: debugLog);

      // Ignore unrelated topic or invalid JSON
      controller.handleUiDataPacket(
        utf8.encode(jsonEncode({'type': 'chart', 'chart': {}})),
        topic: 'other.topic',
      );
      controller.handleUiDataPacket(
        utf8.encode('{not-json'),
        topic: AiLiveController.uiDataTopic,
      );
      expect(controller.feedItems, isEmpty);

      // 1. User transcript via ai_live.ui
      controller.handleUiDataPacket(
        utf8.encode(
          jsonEncode({
            'version': 1,
            'type': 'transcript',
            'session_code': '550e8400-e29b-41d4-a716-446655440000',
            'sequence_no': 1,
            'speaker': 'user',
            'text': 'Show sales for the last 30 days',
            'language_code': 'EN',
            'timestamp_ms': 10000,
          }),
        ),
        topic: AiLiveController.uiDataTopic,
      );

      // 2. Interactive chart arrives via ai_live.ui
      final chartPayload = {
        'version': 1,
        'type': 'chart',
        'session_code': '550e8400-e29b-41d4-a716-446655440000',
        'chart': {
          'chart_id': 'chart-001',
          'intent_name': 'sales_summary',
          'chart_type': 'bar',
          'title': 'Sales by Shop (Last 30 Days)',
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
      };
      controller.handleUiDataPacket(
        utf8.encode(jsonEncode(chartPayload)),
        topic: AiLiveController.uiDataTopic,
      );

      // Sending same chart_id again updates in place without duplicating
      controller.handleUiDataPacket(
        utf8.encode(jsonEncode(chartPayload)),
        topic: AiLiveController.uiDataTopic,
      );

      // 3. Assistant live stream caption followed by finalized ai_live.ui transcript
      controller.upsertTranscriptionChunk(
        segmentId: 'seg-asst-1',
        streamId: 'stream-1',
        speaker: 'assistant',
        chunkText: 'Your total sales are \$2,140.50.',
        isFinal: true,
        timestamp: DateTime(2026, 12, 15, 14, 0),
      );
      controller.handleUiDataPacket(
        utf8.encode(
          jsonEncode({
            'version': 1,
            'type': 'transcript',
            'session_code': '550e8400-e29b-41d4-a716-446655440000',
            'sequence_no': 2,
            'speaker': 'assistant',
            'text': 'Your total sales are \$2,140.50.',
            'language_code': 'EN',
            'timestamp_ms': 18420,
          }),
        ),
        topic: AiLiveController.uiDataTopic,
      );

      expect(controller.charts.length, 1);
      expect(controller.charts.single.title, 'Sales by Shop (Last 30 Days)');
      expect(controller.charts.single.timestampMs, 18100);

      // Assistant caption was deduplicated in place and tagged with sequenceNo
      expect(controller.captions.length, 2);
      expect(controller.captions.last.sequenceNo, 2);

      // Feed preserves chronological order: user -> chart -> assistant
      expect(controller.feedItems.length, 3);
      expect(controller.feedItems[0].type, LiveConversationItemType.caption);
      expect(controller.feedItems[1].type, LiveConversationItemType.chart);
      expect(controller.feedItems[2].type, LiveConversationItemType.caption);

      controller.resetConversationView();
      expect(controller.charts, isEmpty);
      expect(controller.feedItems, isEmpty);
      controller.dispose();
    });

    test('Sends lk.chat live text, deduplicates ai_live.ui echo, and handles text_input_rejected', () async {
      final sentMessages = <(String, String)>[];
      final api = KhemraApiClient(storage: storage, debugLog: debugLog);
      final controller = AiLiveController(
        api: api,
        debugLog: debugLog,
        liveTextSender: (text, topic) async {
          sentMessages.add((text, topic));
        },
      );

      // Enforces 500-char limit locally
      final tooLong = await controller.sendLiveTextMessage('a' * 501);
      expect(tooLong, isFalse);
      expect(controller.lastTextRejection?.code, 'TEXT_INPUT_TOO_LONG');
      expect(controller.lastTextRejection?.maxChars, 500);
      expect(sentMessages, isEmpty);

      // Sends accepted message over lk.chat with optimistic bubble
      final sent = await controller.sendLiveTextMessage('Show my sales');
      expect(sent, isTrue);
      expect(sentMessages.single, ('Show my sales', 'lk.chat'));
      expect(controller.captions.length, 1);
      expect(controller.captions.single.isFinal, isFalse);

      // Matching ai_live.ui transcript replaces optimistic bubble in place (no duplicate)
      controller.handleUiDataPacket(
        utf8.encode(
          jsonEncode({
            'version': 1,
            'type': 'transcript',
            'session_code': 'sess-live-1',
            'sequence_no': 3,
            'speaker': 'user',
            'text': 'Show my sales',
            'language_code': 'EN',
            'timestamp_ms': 12000,
          }),
        ),
        topic: AiLiveController.uiDataTopic,
      );
      expect(controller.captions.length, 1);
      expect(controller.captions.single.isFinal, isTrue);
      expect(controller.captions.single.sequenceNo, 3);

      // Sends another message that gets rejected via ai_live.ui text_input_rejected
      final sent2 = await controller.sendLiveTextMessage('สวัสดี');
      expect(sent2, isTrue);
      expect(controller.captions.length, 2);

      controller.handleUiDataPacket(
        utf8.encode(
          jsonEncode({
            'version': 1,
            'type': 'text_input_rejected',
            'session_code': 'sess-live-1',
            'code': 'TEXT_INPUT_UNSUPPORTED_LANGUAGE',
            'message': 'Only Khmer and English are supported.',
            'language_code': 'EN',
            'timestamp_ms': 14000,
          }),
        ),
        topic: AiLiveController.uiDataTopic,
      );

      // Optimistic bubble for rejected message is removed and notice is exposed
      expect(controller.captions.length, 1);
      expect(
        controller.lastTextRejection?.code,
        'TEXT_INPUT_UNSUPPORTED_LANGUAGE',
      );
      expect(
        controller.lastTextRejection?.message,
        'Only Khmer and English are supported.',
      );

      controller.dispose();
    });

    test('REST text chat starts and continues a session and handles TEXT_INPUT_* guardrails', () async {
      await storage.saveTokens(accessToken: 'acc-rest', refreshToken: 'ref-rest');
      final receivedSessionCodes = <String?>[];

      final mockClient = MockClient((req) async {
        expect(req.url.path, '/api/v18/public/ai-live-session/message');
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        receivedSessionCodes.add(body['session_code']?.toString());

        if (body['message'] == 'blocked prompt') {
          return http.Response(
            jsonEncode({
              'errors': {
                'devcode': 'TEXT_INPUT_BLOCKED',
                'text': 'Message blocked by safety filter.',
              },
            }),
            400,
          );
        }

        final turnBase = receivedSessionCodes.length * 2 - 1;
        return http.Response(
          jsonEncode({
            'messages': {
              'devcode': 'AiLiveTextMessage200',
              'text': 'OK',
              'data': {
                'session_code': 'sess-text-001',
                'is_new_session': body['session_code'] == null,
                'title': 'Sales Q&A',
                'language_code': 'EN',
                'default_shop_id': 12,
                'shops': [
                  {'id': 12, 'name': 'Khemra Mart', 'role': 'SHOP_OWNER'},
                ],
                'user_turn': {
                  'id': turnBase,
                  'sequence_no': turnBase,
                  'speaker': 'user',
                  'text': body['message'],
                  'language_code': 'EN',
                },
                'assistant_turn': {
                  'id': turnBase + 1,
                  'sequence_no': turnBase + 1,
                  'speaker': 'assistant',
                  'text': 'Sales total \$500.',
                  'language_code': 'EN',
                  'charts': [
                    {
                      'chart_id': 'rest-chart-$turnBase',
                      'intent_name': 'sales_summary',
                      'chart_type': 'bar',
                      'title': 'Sales Overview',
                      'library': 'echarts',
                      'option': {
                        'xAxis': {'type': 'category', 'data': ['Mart']},
                        'yAxis': {'type': 'value'},
                        'series': [
                          {'type': 'bar', 'data': [500]},
                        ],
                      },
                    },
                  ],
                },
              },
            },
          }),
          200,
        );
      });

      final api = KhemraApiClient(
        storage: storage,
        debugLog: debugLog,
        httpClient: mockClient,
      );
      final controller = AiLiveController(api: api, debugLog: debugLog);

      // 1. First REST text message starts a new session
      final first = await controller.sendRestTextMessage(
        message: 'How are sales?',
        languageCode: 'EN',
      );
      expect(first, isNotNull);
      expect(receivedSessionCodes.first, isNull);
      expect(controller.currentSessionCode, 'sess-text-001');
      expect(controller.currentSessionTitle, 'Sales Q&A');
      expect(controller.captions.length, 2);
      expect(controller.charts.length, 1);

      // 2. Second REST text message continues the same session automatically
      final second = await controller.sendRestTextMessage(
        message: 'Compare with last week',
        languageCode: 'EN',
      );
      expect(second, isNotNull);
      expect(receivedSessionCodes[1], 'sess-text-001');
      expect(controller.captions.length, 4);

      // 3. Guardrail rejection removes optimistic bubble and sets lastTextRejection
      final blocked = await controller.sendRestTextMessage(
        message: 'blocked prompt',
        languageCode: 'EN',
      );
      expect(blocked, isNull);
      expect(controller.captions.length, 4);
      expect(controller.lastTextRejection?.code, 'TEXT_INPUT_BLOCKED');

      controller.dispose();
    });
  });
}
