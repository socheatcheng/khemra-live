import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:khemra_ai_live_test/controllers/auth_controller.dart';
import 'package:khemra_ai_live_test/controllers/minute_tracker_controller.dart';
import 'package:khemra_ai_live_test/screens/minute_tracker_screen.dart';
import 'package:khemra_ai_live_test/services/debug_log_store.dart';
import 'package:khemra_ai_live_test/services/khemra_api_client.dart';
import 'package:khemra_ai_live_test/services/storage_service.dart';
import 'package:khemra_ai_live_test/theme/khemra_theme.dart';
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
    'MinuteTrackerScreen list -> MeetingDetail 4-Tab workspace (Transcript, Tasks, Notes export, Next Meeting upsert)',
    (tester) async {
      tester.view.physicalSize = const Size(420, 860);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        'api_base_url': 'http://127.0.0.1:8000',
        'access_token': 'acc-minute',
        'refresh_token': 'ref-minute',
        'language_code': 'EN',
      });
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      final debugLog = DebugLogStore();

      var taskCompleted = false;
      var noteExported = false;
      Map<String, dynamic>? savedNextMeeting;

      final mockClient = MockClient((req) async {
        switch ('${req.method} ${req.url.path}') {
          case 'GET /api/v19/public/meeting-status/get-list':
            return _utf8Json({
              'messages': {
                'devcode': 'MT200',
                'text': 'Success',
                'data': {
                  'results': [
                    {
                      'id': 4,
                      'name': 'Completed',
                      'language_code': 'EN',
                      'meeting_status_ref': {'id': 4, 'code': 'COMPLETED'},
                    },
                    {
                      'id': 5,
                      'name': 'Failed',
                      'language_code': 'EN',
                      'meeting_status_ref': {'id': 5, 'code': 'FAILED'},
                    },
                  ],
                },
              },
            });
          case 'GET /api/v19/public/ai-processing-job-status/get-list':
            return _utf8Json({
              'messages': {
                'devcode': 'MT200',
                'text': 'Success',
                'data': {'results': []},
              },
            });
          case 'GET /api/v19/public/meeting/get-list':
            return _utf8Json({
              'data': {
                'next': null,
                'previous': null,
                'count': 1,
                'results': [
                  {
                    'id': 15,
                    'title': 'Weekly Product Sync',
                    'summary': 'Team agreed to launch V1 on Dec 28.',
                    'audio_file_path': 'meeting/audio_file/42/8a9f.m4a',
                    'audio_mime_type': 'audio/mp4',
                    'audio_file_size_bytes': 12450000,
                    'duration_seconds': 1820,
                    'meeting_status_ref': {'id': 4, 'code': 'COMPLETED'},
                    'meeting_status': {
                      'id': 4,
                      'name': 'Completed',
                      'language_code': 'EN',
                    },
                    'task_count': 1,
                    'note_count': 1,
                    'created_at': '2026-12-17T09:00:00',
                  },
                ],
              },
            });
          case 'GET /api/v19/public/meeting/get-detail':
            return _utf8Json({
              'messages': {
                'devcode': 'MT200',
                'text': 'Success',
                'data': {
                  'id': 15,
                  'created_by_id': 42,
                  'title': 'Weekly Product Sync',
                  'summary': 'Team agreed to launch V1 on Dec 28.',
                  'audio_file_path': 'meeting/audio_file/42/8a9f.m4a',
                  'audio_playback_url':
                      'https://bucket.s3.amazonaws.com/audio.m4a',
                  'audio_mime_type': 'audio/mp4',
                  'audio_file_size_bytes': 12450000,
                  'duration_seconds': 1820,
                  'waveform_peaks': [15, 40, 75, 50, 30, 85],
                  'meeting_status_ref': {'id': 4, 'code': 'COMPLETED'},
                  'meeting_status': {
                    'id': 4,
                    'name': 'Completed',
                    'language_code': 'EN',
                  },
                  'speakers': [
                    {
                      'id': 101,
                      'meeting_id': 15,
                      'diarization_label': 'Speaker 1',
                      'display_name': 'Sreylen',
                      'linked_user_id': 55,
                      'linked_user_name': 'Sreylen Meas',
                    },
                  ],
                  'counts': {
                    'transcript_segments': 1,
                    'tasks': 1,
                    'notes': 1,
                    'has_next_meeting': savedNextMeeting != null,
                  },
                },
              },
            });
          case 'GET /api/v19/public/meeting/transcript/get-list':
            return _utf8Json({
              'data': {
                'count': 1,
                'next': null,
                'previous': null,
                'results': [
                  {
                    'id': 501,
                    'meeting_id': 15,
                    'speaker': {
                      'id': 101,
                      'meeting_id': 15,
                      'diarization_label': 'Speaker 1',
                      'display_name': 'Sreylen',
                      'linked_user_id': 55,
                      'linked_user_name': 'Sreylen Meas',
                    },
                    'start_time_ms': 4200,
                    'end_time_ms': 9500,
                    'content': 'Let us finalize the Flutter audio player by Friday.',
                    'sequence_order': 1,
                  },
                ],
              },
            });
          case 'GET /api/v19/public/meeting/task/get-list':
            return _utf8Json({
              'messages': {
                'devcode': 'MT200',
                'text': 'Success',
                'data': {
                  'results': [
                    {
                      'id': 301,
                      'meeting_id': 15,
                      'assignee_name_raw': 'Sreylen',
                      'title': 'Finalize Flutter audio player UI',
                      'due_date_text': 'Friday 5:00 PM',
                      'is_completed': taskCompleted,
                      'sort_order': 0,
                    },
                  ],
                },
              },
            });
          case 'PUT /api/v19/public/meeting/task/update':
            taskCompleted = true;
            return _utf8Json({
              'messages': {
                'devcode': 'MT200',
                'text': 'Updated',
                'data': {
                  'id': 301,
                  'meeting_id': 15,
                  'assignee_name_raw': 'Sreylen',
                  'title': 'Finalize Flutter audio player UI',
                  'due_date_text': 'Friday 5:00 PM',
                  'is_completed': true,
                  'sort_order': 0,
                },
              },
            });
          case 'GET /api/v19/public/meeting/note/get-list':
            return _utf8Json({
              'messages': {
                'devcode': 'MT200',
                'text': 'Success',
                'data': {
                  'results': [
                    {
                      'id': 401,
                      'meeting_id': 15,
                      'content': 'Agreed to launch V1 on December 28.',
                      'sort_order': 0,
                      'is_exported_to_khemra_notes': noteExported,
                    },
                  ],
                },
              },
            });
          case 'POST /api/v19/public/meeting/note/export-to-khemra':
            noteExported = true;
            return _utf8Json({
              'messages': {
                'devcode': 'MT201',
                'text': 'Note exported',
                'data': {
                  'note_id': 401,
                  'khemra_note_id': 8821,
                  'is_exported_to_khemra_notes': true,
                },
              },
            }, 201);
          case 'GET /api/v19/public/meeting/next-meeting/get-detail':
            return _utf8Json({
              'messages': {
                'devcode': 'MT200',
                'text': 'Success',
                'data': savedNextMeeting,
              },
            });
          case 'PUT /api/v19/public/meeting/next-meeting/update':
            final body = jsonDecode(req.body) as Map<String, dynamic>;
            savedNextMeeting = {
              'id': 21,
              'meeting_id': 15,
              'title': body['title'],
              'scheduled_text': body['scheduled_text'],
              'location': body['location'],
              'agenda': body['agenda'],
            };
            return _utf8Json({
              'messages': {
                'devcode': 'MT200',
                'text': 'Saved',
                'data': savedNextMeeting,
              },
            });
          default:
            return http.Response('{}', 200);
        }
      });

      final api = KhemraApiClient(
        storage: storage,
        debugLog: debugLog,
        httpClient: mockClient,
      );
      final auth = AuthController(storage: storage, api: api, debugLog: debugLog);
      final minuteCtrl = MinuteTrackerController(api: api, debugLog: debugLog);

      await tester.pumpWidget(
        MaterialApp(
          theme: KhemraTheme.build(),
          home: MinuteTrackerScreen(
            authController: auth,
            minuteController: minuteCtrl,
            debugLog: debugLog,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Meeting list renders card
      expect(find.text('AI Minute Tracker'), findsOneWidget);
      expect(find.text('Weekly Product Sync'), findsOneWidget);
      expect(find.text('1 tasks'), findsOneWidget);
      expect(find.text('1 notes'), findsOneWidget);

      // 2. Tap meeting -> opens 4-Tab detail screen
      await tester.tap(find.text('Weekly Product Sync'));
      await tester.pumpAndSettle();

      expect(find.text('Transcript (1)'), findsOneWidget);
      expect(find.text('Tasks (1)'), findsOneWidget);
      expect(find.text('Notes (1)'), findsOneWidget);
      expect(
        find.text('Let us finalize the Flutter audio player by Friday.'),
        findsOneWidget,
      );

      // 3. Switch to Tab 2 (Tasks) & toggle completion checkbox
      await tester.tap(find.text('Tasks (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Finalize Flutter audio player UI'), findsOneWidget);
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(taskCompleted, isTrue);

      // 4. Switch to Tab 3 (Notes) & export to Khemra Notes (button disables after export)
      await tester.tap(find.text('Notes (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Agreed to launch V1 on December 28.'), findsOneWidget);
      expect(find.text('Export to Khemra Notes'), findsOneWidget);
      await tester.tap(find.text('Export to Khemra Notes'));
      await tester.pumpAndSettle();
      expect(noteExported, isTrue);
      expect(find.text('Exported to Khemra Notes'), findsOneWidget);

      // 5. Switch to Tab 4 (Next Meeting) -> empty state -> create follow-up meeting
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('No Follow-Up Meeting Scheduled'), findsOneWidget);

      await tester.tap(find.text('Schedule Follow-Up Meeting'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Title *'),
        'V1 Launch Readiness Review',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Location'),
        'Google Meet',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Agenda (one item per line)'),
        'Demo Flutter 4-tab UI\nVerify Khmer transcription',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('V1 Launch Readiness Review'), findsOneWidget);
      expect(find.text('Google Meet'), findsOneWidget);
      expect(find.text('Demo Flutter 4-tab UI'), findsOneWidget);

      auth.dispose();
      minuteCtrl.dispose();
    },
  );

  testWidgets(
    'Processing card shows ETA range then transitions to Almost done… on poll',
    (tester) async {
      tester.view.physicalSize = const Size(420, 860);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        'api_base_url': 'http://127.0.0.1:8000',
        'access_token': 'acc-minute',
        'refresh_token': 'ref-minute',
        'language_code': 'EN',
      });
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      final debugLog = DebugLogStore();

      var elapsed = 6;
      var remaining = 113;

      final mockClient = MockClient((req) async {
        switch ('${req.method} ${req.url.path}') {
          case 'GET /api/v19/public/meeting-status/get-list':
          case 'GET /api/v19/public/ai-processing-job-status/get-list':
            return _utf8Json({
              'messages': {
                'devcode': 'MT200',
                'text': 'Success',
                'data': {'results': []},
              },
            });
          case 'GET /api/v19/public/meeting/get-list':
            return _utf8Json({
              'data': {
                'next': null,
                'previous': null,
                'count': 1,
                'results': [
                  {
                    'id': 15,
                    'title': 'Weekly Product Sync',
                    'audio_file_path': 'meeting/audio_file/42/8a9f.m4a',
                    'audio_mime_type': 'audio/mp4',
                    'audio_file_size_bytes': 12450000,
                    'duration_seconds': 1820,
                    'meeting_status_ref': {'id': 3, 'code': 'PROCESSING'},
                    'meeting_status': {
                      'id': 3,
                      'name': 'Processing',
                      'language_code': 'EN',
                    },
                    'task_count': 0,
                    'note_count': 0,
                    'created_at': '2026-12-17T09:00:00',
                  },
                ],
              },
            });
          case 'GET /api/v19/public/meeting/get-detail':
            return _utf8Json({
              'messages': {
                'devcode': 'MT200',
                'text': 'Success',
                'data': {
                  'id': 15,
                  'created_by_id': 42,
                  'title': 'Weekly Product Sync',
                  'audio_file_path': 'meeting/audio_file/42/8a9f.m4a',
                  'audio_mime_type': 'audio/mp4',
                  'audio_file_size_bytes': 12450000,
                  'duration_seconds': 1820,
                  'waveform_peaks': [],
                  'meeting_status_ref': {'id': 3, 'code': 'PROCESSING'},
                  'meeting_status': {
                    'id': 3,
                    'name': 'Processing',
                    'language_code': 'EN',
                  },
                  'speakers': [],
                  'latest_job': {
                    'id': 10,
                    'external_job_id': 'celery-f7c2',
                    'stt_model': 'gemini-transcribe-1',
                    'llm_model': 'claude-sonnet-4-5',
                    'ai_processing_job_status_ref': {'id': 2, 'code': 'RUNNING'},
                    'ai_processing_job_status': {
                      'id': 2,
                      'name': 'Running',
                      'language_code': 'EN',
                    },
                    'attempt_count': 1,
                    'billed_audio_seconds': 0,
                    'created_at': '2026-12-17T09:00:10',
                    'estimated_min_seconds': 69,
                    'estimated_max_seconds': 119,
                    'elapsed_seconds': elapsed,
                    'estimated_remaining_seconds': remaining,
                  },
                  'counts': {
                    'transcript_segments': 0,
                    'tasks': 0,
                    'notes': 0,
                    'has_next_meeting': false,
                  },
                },
              },
            });
          case 'GET /api/v19/public/meeting/get-status':
            elapsed = 72;
            remaining = 47;
            return _utf8Json({
              'messages': {
                'devcode': 'MT200',
                'text': 'Success',
                'data': {
                  'meeting_id': 15,
                  'status_code': 'PROCESSING',
                  'job': {
                    'id': 10,
                    'external_job_id': 'celery-f7c2',
                    'stt_model': 'gemini-transcribe-1',
                    'llm_model': 'claude-sonnet-4-5',
                    'ai_processing_job_status_ref': {'id': 2, 'code': 'RUNNING'},
                    'ai_processing_job_status': {
                      'id': 2,
                      'name': 'Running',
                      'language_code': 'EN',
                    },
                    'attempt_count': 1,
                    'billed_audio_seconds': 0,
                    'created_at': '2026-12-17T09:00:10',
                    'estimated_min_seconds': 69,
                    'estimated_max_seconds': 119,
                    'elapsed_seconds': elapsed,
                    'estimated_remaining_seconds': remaining,
                  },
                },
              },
            });
          default:
            return http.Response('{}', 200);
        }
      });

      final api = KhemraApiClient(
        storage: storage,
        debugLog: debugLog,
        httpClient: mockClient,
      );
      final auth = AuthController(storage: storage, api: api, debugLog: debugLog);
      final minuteCtrl = MinuteTrackerController(api: api, debugLog: debugLog);

      await tester.pumpWidget(
        MaterialApp(
          theme: KhemraTheme.build(),
          home: MinuteTrackerScreen(
            authController: auth,
            minuteController: minuteCtrl,
            debugLog: debugLog,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.text('Weekly Product Sync'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Estimated time: ~1–2 min'), findsOneWidget);
      expect(find.text('Elapsed 00:06'), findsOneWidget);

      await tester.tap(find.text('Check Now'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Almost done…'), findsOneWidget);
      expect(find.text('Elapsed 01:12'), findsOneWidget);

      // Navigate away cleanly to cancel periodic polling timer.
      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      auth.dispose();
      minuteCtrl.dispose();
    },
  );
}
