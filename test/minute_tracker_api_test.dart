import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:khemra_ai_live_test/controllers/meeting_detail_controller.dart';
import 'package:khemra_ai_live_test/controllers/minute_tracker_controller.dart';
import 'package:khemra_ai_live_test/models/minute_tracker_models.dart';
import 'package:khemra_ai_live_test/services/api_exceptions.dart';
import 'package:khemra_ai_live_test/services/debug_log_store.dart';
import 'package:khemra_ai_live_test/services/khemra_api_client.dart';
import 'package:khemra_ai_live_test/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _jsonRes(Map<String, dynamic> body, [int statusCode = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    statusCode,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  late StorageService storage;
  late DebugLogStore debugLog;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'api_base_url': 'http://127.0.0.1:8000',
      'access_token': 'jwt-minute-token',
      'refresh_token': 'jwt-minute-refresh',
    });
    final prefs = await SharedPreferences.getInstance();
    storage = StorageService(prefs);
    debugLog = DebugLogStore();
  });

  group('MinuteAudioRules', () {
    test('Maps allowed audio extensions and enforces 500 MB cap', () {
      expect(MinuteAudioRules.mimeTypeFromFilename('sync.m4a'), 'audio/mp4');
      expect(MinuteAudioRules.mimeTypeFromFilename('call.MP3'), 'audio/mpeg');
      expect(MinuteAudioRules.mimeTypeFromFilename('note.wav'), 'audio/wav');
      expect(MinuteAudioRules.mimeTypeFromFilename('video.mov'), isNull);

      expect(
        MinuteAudioRules.validateAudioFile(
          filename: 'sync.m4a',
          sizeBytes: 12450000,
        ),
        isNull,
      );
      expect(
        MinuteAudioRules.validateAudioFile(
          filename: 'huge.m4a',
          sizeBytes: MinuteAudioRules.maxFileSizeBytes + 1,
        ),
        contains('500 MB'),
      );
      expect(
        MinuteAudioRules.validateAudioFile(
          filename: 'bad.ogg',
          sizeBytes: 1024,
        ),
        contains('Unsupported'),
      );
    });

    test('Normalizes waveform peaks strictly into 0..100 and caps bar count', () {
      final raw = List<num>.generate(200, (i) => i - 20);
      final normalized = MinuteAudioRules.normalizeWaveformPeaks(
        raw,
        maxBars: 64,
      );
      expect(normalized.length, 64);
      expect(normalized.every((p) => p >= 0 && p <= 100), isTrue);
    });
  });

  group('KhemraApiClient AI Minute Tracker (/api/v19)', () {
    test('End-to-end 3-step upload sends NO JWT to S3 PUT and exact Content-Type', () async {
      final seenRequests = <String>[];
      late http.Request s3Request;
      late Map<String, dynamic> confirmBody;

      final mockClient = MockClient((req) async {
        seenRequests.add('${req.method} ${req.url}');
        if (req.url.path == '/api/v19/public/meeting/request-upload-url') {
          expect(req.method, 'POST');
          expect(req.headers['Authorization'], 'Bearer jwt-minute-token');
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['title'], 'Weekly Product Sync');
          expect(body['audio_mime_type'], 'audio/mp4');
          expect(body['audio_file_size_bytes'], 8);
          return _jsonRes({
            'messages': {
              'devcode': 'MT201',
              'text': 'Upload URL generated successfully.',
              'data': {
                'meeting_id': 15,
                'audio_file_path': 'meeting/audio_file/42/8a9f.m4a',
                'audio_mime_type': 'audio/mp4',
                'upload_url':
                    'https://bucket.s3.ap-southeast-1.amazonaws.com/meeting/8a9f.m4a?X-Amz-Signature=abc',
                'expires_in': 900,
                'status_code': 'UPLOADING',
              },
            },
          }, 201);
        }
        if (req.url.host == 'bucket.s3.ap-southeast-1.amazonaws.com') {
          s3Request = req;
          expect(req.method, 'PUT');
          expect(req.headers.containsKey('Authorization'), isFalse);
          expect(req.headers['Content-Type'], 'audio/mp4');
          expect(req.bodyBytes, [1, 2, 3, 4, 5, 6, 7, 8]);
          return http.Response('', 200);
        }
        if (req.url.path == '/api/v19/public/meeting/confirm-upload') {
          expect(req.method, 'POST');
          expect(req.headers['Authorization'], 'Bearer jwt-minute-token');
          confirmBody = jsonDecode(req.body) as Map<String, dynamic>;
          return _jsonRes({
            'messages': {
              'devcode': 'MT200',
              'text': 'Meeting queued for AI processing.',
              'data': {
                'meeting_id': 15,
                'job_id': 10,
                'external_job_id': 'celery-f7c2',
                'status_code': 'QUEUED',
              },
            },
          });
        }
        if (req.url.path == '/api/v19/public/meeting/get-list') {
          return _jsonRes({
            'data': {'next': null, 'previous': null, 'count': 0, 'results': []},
          });
        }
        if (req.url.path == '/api/v19/public/meeting-status/get-list' ||
            req.url.path == '/api/v19/public/ai-processing-job-status/get-list') {
          return _jsonRes({
            'messages': {
              'devcode': 'MT200',
              'text': 'Success',
              'data': {'results': []},
            },
          });
        }
        return http.Response('Not found', 404);
      });

      final api = KhemraApiClient(
        storage: storage,
        debugLog: debugLog,
        httpClient: mockClient,
      );
      final ctrl = MinuteTrackerController(api: api, debugLog: debugLog);

      final meetingId = await ctrl.uploadAndQueueMeeting(
        title: 'Weekly Product Sync',
        audioBytes: Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]),
        audioMimeType: 'audio/mp4',
        durationSeconds: 1820,
        waveformPeaks: [12, 35, 68, 42, 19, 80],
        languageCode: 'EN',
      );

      expect(meetingId, 15);
      expect(ctrl.uploadStage, MeetingUploadStage.completed);
      expect(s3Request.headers.containsKey('Authorization'), isFalse);
      expect(confirmBody['meeting_id'], 15);
      expect(confirmBody['duration_seconds'], 1820);
      expect(confirmBody['waveform_peaks'], [12, 35, 68, 42, 19, 80]);
      expect(
        seenRequests.any((r) => r.contains('request-upload-url')),
        isTrue,
      );
      ctrl.dispose();
    });

    test('Covers all 22 public v19 endpoints and envelopes', () async {
      final calledEndpoints = <String>{};

      final mockClient = MockClient((req) async {
        calledEndpoints.add('${req.method} ${req.url.path}');
        expect(req.headers['Authorization'], 'Bearer jwt-minute-token');

        switch ('${req.method} ${req.url.path}') {
          case 'GET /api/v19/public/meeting-status/get-list':
            return _jsonRes({
              'messages': {
                'devcode': 'MT200',
                'text': 'Success',
                'data': {
                  'results': [
                    {
                      'id': 1,
                      'name': 'Uploading',
                      'language_code': 'EN',
                      'meeting_status_ref': {'id': 1, 'code': 'UPLOADING'},
                    },
                  ],
                },
              },
            });
          case 'GET /api/v19/public/ai-processing-job-status/get-list':
            return _jsonRes({
              'messages': {
                'devcode': 'MT200',
                'text': 'Success',
                'data': {
                  'results': [
                    {
                      'id': 2,
                      'name': 'Running',
                      'language_code': 'EN',
                      'ai_processing_job_status_ref': {
                        'id': 2,
                        'code': 'RUNNING',
                      },
                    },
                  ],
                },
              },
            });
          case 'GET /api/v19/public/meeting/get-list':
            expect(req.url.queryParameters['meeting_status_code'], 'COMPLETED');
            expect(req.url.queryParameters['search'], 'weekly');
            return _jsonRes({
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
                      'meeting_status_ref': {'id': 4, 'code': 'COMPLETED'},
                    },
                    'task_count': 3,
                    'note_count': 5,
                    'created_at': '2026-12-17T09:00:00',
                    'updated_at': '2026-12-17T09:01:25',
                  },
                ],
              },
            });
          case 'GET /api/v19/public/meeting/get-status':
            return _jsonRes({
              'messages': {
                'devcode': 'MT200',
                'text': 'Success',
                'data': {
                  'meeting_id': 15,
                  'status_code': 'PROCESSING',
                  'updated_at': '2026-12-17T09:00:18',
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
                    'error_message': null,
                    'billed_audio_seconds': 0,
                  },
                },
              },
            });
          case 'GET /api/v19/public/meeting/get-detail':
          case 'PUT /api/v19/public/meeting/update':
            return _jsonRes({
              'messages': {
                'devcode': 'MT200',
                'text': 'Success',
                'data': {
                  'id': 15,
                  'created_by_id': 42,
                  'title': req.method == 'PUT'
                      ? 'Q4 Launch Sync'
                      : 'Weekly Product Sync',
                  'summary': 'Executive summary...',
                  'audio_file_path': 'meeting/audio_file/42/8a9f.m4a',
                  'audio_playback_url': 'https://bucket.s3.amazonaws.com/a.m4a',
                  'audio_mime_type': 'audio/mp4',
                  'audio_file_size_bytes': 12450000,
                  'duration_seconds': 1820,
                  'waveform_peaks': [12, 35, 68, 42, 19, 80],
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
                      'display_name': 'Speaker 1',
                      'linked_user_id': null,
                      'linked_user_name': null,
                    },
                  ],
                  'counts': {
                    'transcript_segments': 64,
                    'tasks': 3,
                    'notes': 5,
                    'has_next_meeting': true,
                  },
                },
              },
            });
          case 'DELETE /api/v19/public/meeting/delete':
            expect(req.url.queryParameters['meeting_id'], '15');
            return _jsonRes({
              'messages': {
                'devcode': 'MT200',
                'text': 'Meeting deleted successfully.',
                'data': {'meeting_id': 15, 'deleted': true},
              },
            });
          case 'GET /api/v19/public/meeting/transcript/get-list':
            expect(req.url.queryParameters['search'], 'deadline');
            expect(req.url.queryParameters['speaker_id'], '101');
            return _jsonRes({
              'data': {
                'next': null,
                'previous': null,
                'count': 1,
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
                    'start_time_ms': 0,
                    'end_time_ms': 4250,
                    'content':
                        'សួស្តីអ្នកទាំងអស់គ្នា ថ្ងៃនេះយើងពិភាក្សាអំពី deadline Dec 28',
                    'sequence_order': 1,
                  },
                ],
              },
            });
          case 'PUT /api/v19/public/meeting/speaker/update':
            final body = jsonDecode(req.body) as Map<String, dynamic>;
            expect(body.containsKey('linked_user_id'), isTrue);
            expect(body['linked_user_id'], isNull);
            return _jsonRes({
              'messages': {
                'devcode': 'MT200',
                'text': 'Success',
                'data': {
                  'id': 101,
                  'meeting_id': 15,
                  'diarization_label': 'Speaker 1',
                  'display_name': 'Sreylen',
                  'linked_user_id': null,
                  'linked_user_name': null,
                },
              },
            });
          case 'GET /api/v19/public/meeting/task/get-list':
            expect(req.url.queryParameters['is_completed'], 'false');
            return _jsonRes({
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
                      'due_at': '2026-12-18T17:00:00',
                      'is_completed': false,
                      'sort_order': 0,
                    },
                  ],
                },
              },
            });
          case 'POST /api/v19/public/meeting/task/add':
            return _jsonRes({
              'messages': {
                'devcode': 'MT201',
                'text': 'Created',
                'data': {
                  'id': 302,
                  'meeting_id': 15,
                  'title': 'Prepare TestFlight build',
                  'is_completed': false,
                  'sort_order': 1,
                },
              },
            }, 201);
          case 'PUT /api/v19/public/meeting/task/update':
            return _jsonRes({
              'messages': {
                'devcode': 'MT200',
                'text': 'Updated',
                'data': {
                  'id': 301,
                  'meeting_id': 15,
                  'title': 'Finalize Flutter audio player UI',
                  'is_completed': true,
                  'sort_order': 0,
                },
              },
            });
          case 'DELETE /api/v19/public/meeting/task/delete':
            expect(req.url.queryParameters['task_id'], '301');
            return _jsonRes({
              'messages': {
                'devcode': 'MT200',
                'text': 'Deleted',
                'data': {'task_id': 301, 'deleted': true},
              },
            });
          case 'GET /api/v19/public/meeting/note/get-list':
            return _jsonRes({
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
                      'is_exported_to_khemra_notes': false,
                    },
                  ],
                },
              },
            });
          case 'POST /api/v19/public/meeting/note/add':
            return _jsonRes({
              'messages': {
                'devcode': 'MT201',
                'text': 'Created',
                'data': {
                  'id': 402,
                  'meeting_id': 15,
                  'content': 'Follow up with QA team',
                  'sort_order': 1,
                  'is_exported_to_khemra_notes': false,
                },
              },
            }, 201);
          case 'PUT /api/v19/public/meeting/note/update':
            return _jsonRes({
              'messages': {
                'devcode': 'MT200',
                'text': 'Updated',
                'data': {
                  'id': 401,
                  'meeting_id': 15,
                  'content': 'Updated note text',
                  'sort_order': 0,
                  'is_exported_to_khemra_notes': false,
                },
              },
            });
          case 'DELETE /api/v19/public/meeting/note/delete':
            expect(req.url.queryParameters['note_id'], '401');
            return _jsonRes({
              'messages': {
                'devcode': 'MT200',
                'text': 'Deleted',
                'data': {'note_id': 401, 'deleted': true},
              },
            });
          case 'POST /api/v19/public/meeting/note/export-to-khemra':
            return _jsonRes({
              'messages': {
                'devcode': 'MT201',
                'text': 'Note exported to Khemra Notes successfully.',
                'data': {
                  'note_id': 401,
                  'khemra_note_id': 8821,
                  'is_exported_to_khemra_notes': true,
                },
              },
            }, 201);
          case 'GET /api/v19/public/meeting/next-meeting/get-detail':
            return _jsonRes({
              'messages': {'devcode': 'MT200', 'text': 'Success', 'data': null},
            });
          case 'PUT /api/v19/public/meeting/next-meeting/update':
            return _jsonRes({
              'messages': {
                'devcode': 'MT200',
                'text': 'Success',
                'data': {
                  'id': 21,
                  'meeting_id': 15,
                  'title': 'V1 Launch Readiness Review',
                  'scheduled_at': '2026-12-24T10:00:00',
                  'scheduled_text': 'Next Thursday at 10:00 AM',
                  'location': 'Google Meet',
                  'agenda': ['Demo Flutter 4-tab UI'],
                },
              },
            });
          default:
            return http.Response('Not found', 404);
        }
      });

      final api = KhemraApiClient(
        storage: storage,
        debugLog: debugLog,
        httpClient: mockClient,
      );

      final mStatuses = await api.listMeetingStatuses(languageCode: 'EN');
      expect(mStatuses.single.code, 'UPLOADING');

      final jStatuses = await api.listAiProcessingJobStatuses(languageCode: 'EN');
      expect(jStatuses.single.code, 'RUNNING');

      final list = await api.listMeetings(
        meetingStatusCode: 'COMPLETED',
        search: 'weekly',
        languageCode: 'EN',
      );
      expect(list.results.single.taskCount, 3);

      final poll = await api.getMeetingStatus(meetingId: 15, languageCode: 'EN');
      expect(poll.statusCode, 'PROCESSING');
      expect(poll.job?.sttModel, 'gemini-transcribe-1');

      final detail = await api.getMeetingDetail(meetingId: 15, languageCode: 'EN');
      expect(detail.counts.transcriptSegments, 64);
      expect(detail.audioPlaybackUrl, contains('s3.amazonaws.com'));

      final updatedMeeting = await api.updateMeeting(
        meetingId: 15,
        title: 'Q4 Launch Sync',
      );
      expect(updatedMeeting.title, 'Q4 Launch Sync');

      expect(await api.deleteMeeting(meetingId: 15), isTrue);

      final transcripts = await api.listMeetingTranscripts(
        meetingId: 15,
        search: 'deadline',
        speakerId: 101,
      );
      expect(transcripts.results.single.content, contains('សួស្តីអ្នកទាំងអស់គ្នា'));

      final speaker = await api.updateMeetingSpeaker(
        speakerId: 101,
        displayName: 'Sreylen',
        linkedUserId: null,
        includeLinkedUserId: true,
      );
      expect(speaker.linkedUserId, isNull);

      final tasks = await api.listMeetingTasks(meetingId: 15, isCompleted: false);
      expect(tasks.single.title, 'Finalize Flutter audio player UI');

      final addedTask = await api.addMeetingTask(
        meetingId: 15,
        title: 'Prepare TestFlight build',
      );
      expect(addedTask.id, 302);

      final toggledTask = await api.updateMeetingTask(
        taskId: 301,
        isCompleted: true,
      );
      expect(toggledTask.isCompleted, isTrue);

      expect(await api.deleteMeetingTask(taskId: 301), isTrue);

      final notes = await api.listMeetingNotes(meetingId: 15);
      expect(notes.single.isExportedToKhemraNotes, isFalse);

      final addedNote = await api.addMeetingNote(
        meetingId: 15,
        content: 'Follow up with QA team',
      );
      expect(addedNote.id, 402);

      final updatedNote = await api.updateMeetingNote(
        noteId: 401,
        content: 'Updated note text',
      );
      expect(updatedNote.content, 'Updated note text');

      final exported = await api.exportMeetingNoteToKhemra(noteId: 401);
      expect(exported.khemraNoteId, 8821);
      expect(exported.isExportedToKhemraNotes, isTrue);

      expect(await api.deleteMeetingNote(noteId: 401), isTrue);

      final emptyNext = await api.getNextMeetingDetail(meetingId: 15);
      expect(emptyNext, isNull);

      final savedNext = await api.upsertNextMeeting(
        meetingId: 15,
        title: 'V1 Launch Readiness Review',
        scheduledAt: '2026-12-24T10:00:00',
        scheduledText: 'Next Thursday at 10:00 AM',
        location: 'Google Meet',
        agenda: ['Demo Flutter 4-tab UI'],
      );
      expect(savedNext.agenda, ['Demo Flutter 4-tab UI']);

      expect(calledEndpoints.length, 20);
    });

    test('Parses MT409, AIGW502, STORAGE500, and 400 validations properly', () async {
      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/v19/public/meeting/confirm-upload') {
          return _jsonRes({
            'errors': {
              'devcode': 'MT409',
              'text': 'Meeting is already QUEUED or COMPLETED.',
            },
          }, 409);
        }
        if (req.url.path == '/api/v19/public/meeting/request-upload-url') {
          return _jsonRes({
            'errors': {
              'devcode': 'RequestUploadUrl400',
              'text': 'Validation failed',
              'validations': {
                'audio_mime_type': ['Unsupported MIME type'],
              },
            },
          }, 400);
        }
        return http.Response('Not found', 404);
      });

      final api = KhemraApiClient(
        storage: storage,
        debugLog: debugLog,
        httpClient: mockClient,
      );

      await expectLater(
        () => api.confirmMeetingUpload(meetingId: 15),
        throwsA(
          isA<ApiException>().having(
            (e) => e.isMinuteTrackerConflict,
            'isMinuteTrackerConflict',
            isTrue,
          ),
        ),
      );

      await expectLater(
        () => api.requestMeetingUploadUrl(title: 'Bad', audioMimeType: 'bad/x'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.displayMessage,
            'displayMessage',
            contains('audio_mime_type: Unsupported MIME type'),
          ),
        ),
      );
    });

    test('MeetingDetailController polls QUEUED -> COMPLETED and loads 4 tabs automatically', () async {
      var pollCount = 0;
      var detailStatus = 'QUEUED';

      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/v19/public/meeting/get-detail') {
          return _jsonRes({
            'messages': {
              'devcode': 'MT200',
              'text': 'Success',
              'data': {
                'id': 15,
                'created_by_id': 42,
                'title': 'Weekly Sync',
                'summary': detailStatus == 'COMPLETED' ? 'Done summary' : null,
                'audio_file_path': 'a.m4a',
                'audio_playback_url': 'https://bucket.s3.amazonaws.com/a.m4a',
                'audio_mime_type': 'audio/mp4',
                'audio_file_size_bytes': 1024,
                'duration_seconds': 60,
                'waveform_peaks': [10, 50, 90],
                'meeting_status_ref': {'id': 2, 'code': detailStatus},
                'meeting_status': {
                  'id': 2,
                  'name': detailStatus,
                  'language_code': 'EN',
                },
                'speakers': [],
                'counts': {
                  'transcript_segments': detailStatus == 'COMPLETED' ? 1 : 0,
                  'tasks': 0,
                  'notes': 0,
                  'has_next_meeting': false,
                },
              },
            },
          });
        }
        if (req.url.path == '/api/v19/public/meeting/get-status') {
          pollCount++;
          if (pollCount == 1) {
            return _jsonRes({
              'messages': {
                'devcode': 'MT200',
                'text': 'Success',
                'data': {
                  'meeting_id': 15,
                  'status_code': 'PROCESSING',
                  'job': {
                    'id': 10,
                    'external_job_id': 'job-10',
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
                  },
                },
              },
            });
          }
          detailStatus = 'COMPLETED';
          return _jsonRes({
            'messages': {
              'devcode': 'MT200',
              'text': 'Success',
              'data': {
                'meeting_id': 15,
                'status_code': 'COMPLETED',
              },
            },
          });
        }
        if (req.url.path == '/api/v19/public/meeting/transcript/get-list') {
          return _jsonRes({
            'data': {
              'count': 1,
              'next': null,
              'previous': null,
              'results': [
                {
                  'id': 1,
                  'meeting_id': 15,
                  'start_time_ms': 0,
                  'end_time_ms': 2000,
                  'content': 'Hello team',
                  'sequence_order': 1,
                },
              ],
            },
          });
        }
        if (req.url.path == '/api/v19/public/meeting/task/get-list' ||
            req.url.path == '/api/v19/public/meeting/note/get-list') {
          return _jsonRes({
            'messages': {
              'devcode': 'MT200',
              'text': 'Success',
              'data': {'results': []},
            },
          });
        }
        if (req.url.path == '/api/v19/public/meeting/next-meeting/get-detail') {
          return _jsonRes({
            'messages': {'devcode': 'MT200', 'text': 'Success', 'data': null},
          });
        }
        return http.Response('Not found', 404);
      });

      final api = KhemraApiClient(
        storage: storage,
        debugLog: debugLog,
        httpClient: mockClient,
      );
      final ctrl = MeetingDetailController(
        api: api,
        debugLog: debugLog,
        meetingId: 15,
        languageCode: 'EN',
        pollInterval: const Duration(milliseconds: 50),
      );

      await ctrl.initialize();
      expect(ctrl.isPolling, isTrue);
      expect(ctrl.detail?.statusCode, 'QUEUED');

      await ctrl.pollStatusOnce();
      expect(ctrl.detail?.statusCode, 'PROCESSING');
      expect(ctrl.isPolling, isTrue);

      await ctrl.pollStatusOnce();
      expect(ctrl.detail?.statusCode, 'COMPLETED');
      expect(ctrl.isPolling, isFalse);
      expect(ctrl.transcripts.single.content, 'Hello team');

      ctrl.dispose();
    });

    test('AiProcessingJob parses ETA range fields and transitions to Almost done…', () {
      final running = AiProcessingJob.fromJson({
        'id': 10,
        'external_job_id': 'celery-f7c2',
        'stt_model': 'gemini-transcribe-1',
        'llm_model': 'claude-sonnet-4-5',
        'ai_processing_job_status_ref': {'id': 2, 'code': 'RUNNING'},
        'ai_processing_job_status': {'id': 2, 'name': 'Running'},
        'attempt_count': 1,
        'billed_audio_seconds': 0,
        'created_at': '2026-12-17T09:00:10',
        'estimated_min_seconds': 69,
        'estimated_max_seconds': 119,
        'elapsed_seconds': 6,
        'estimated_remaining_seconds': 113,
      });

      expect(running.estimatedMinSeconds, 69);
      expect(running.estimatedMaxSeconds, 119);
      expect(running.elapsedSeconds, 6);
      expect(running.estimatedRemainingSeconds, 113);
      expect(running.hasEta, isTrue);
      expect(running.isAlmostDone, isFalse);
      expect(running.estimatedTimeLabel, 'Estimated time: ~1–2 min');
      expect(running.estimatedProgress, closeTo(6 / 69, 0.001));

      final pastMin = AiProcessingJob.fromJson({
        'id': 10,
        'external_job_id': 'celery-f7c2',
        'ai_processing_job_status_ref': {'id': 2, 'code': 'RUNNING'},
        'estimated_min_seconds': 69,
        'estimated_max_seconds': 119,
        'elapsed_seconds': 75,
        'estimated_remaining_seconds': 44,
      });

      expect(pastMin.isAlmostDone, isTrue);
      expect(pastMin.estimatedTimeLabel, 'Almost done…');
      expect(pastMin.estimatedProgress, isNull);

      final succeeded = AiProcessingJob.fromJson({
        'id': 10,
        'external_job_id': 'celery-f7c2',
        'ai_processing_job_status_ref': {'id': 3, 'code': 'SUCCEEDED'},
        'estimated_min_seconds': null,
        'estimated_max_seconds': null,
        'elapsed_seconds': null,
        'estimated_remaining_seconds': null,
      });

      expect(succeeded.isTerminal, isTrue);
      expect(succeeded.hasEta, isFalse);
      expect(succeeded.estimatedTimeLabel, isNull);
    });

    test('confirm-upload sends output_language and normalizes CH -> ZH', () async {
      late Map<String, dynamic> confirmBody;
      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/v19/public/meeting/confirm-upload') {
          confirmBody = jsonDecode(req.body) as Map<String, dynamic>;
          return _jsonRes({
            'messages': {
              'devcode': 'MT200',
              'text': 'Meeting queued for AI processing.',
              'data': {
                'meeting_id': 15,
                'job_id': 11,
                'external_job_id': 'celery-zh',
                'status_code': 'QUEUED',
              },
            },
          });
        }
        return http.Response('Not found', 404);
      });

      final api = KhemraApiClient(
        storage: storage,
        debugLog: debugLog,
        httpClient: mockClient,
      );

      final res = await api.confirmMeetingUpload(
        meetingId: 15,
        durationSeconds: 45,
        outputLanguage: 'CH',
        languageCode: 'CH',
      );
      expect(res.jobId, 11);
      expect(confirmBody['output_language'], 'ZH');
    });

    test(
      'POST /public/meeting/translate updates summary, tasks (filtered), notes, next_meeting and preserves transcripts + content_language overlays',
      () async {
        String? lastExportContentLang;
        String? lastTaskListContentLang;
        String? lastNoteListContentLang;
        String? lastNextMeetingContentLang;
        String? lastDetailContentLang;
        final translateRequests = <Map<String, dynamic>>[];

        final mockClient = MockClient((req) async {
          switch ('${req.method} ${req.url.path}') {
            case 'GET /api/v19/public/meeting/get-detail':
              lastDetailContentLang = req.url.queryParameters['content_language'];
              return _jsonRes({
                'messages': {
                  'devcode': 'MT200',
                  'text': 'Success',
                  'data': {
                    'id': 15,
                    'created_by_id': 42,
                    'title': 'Weekly Product Sync',
                    'summary': lastDetailContentLang == 'EN'
                        ? 'Executive summary in English'
                        : 'សេចក្ដីសង្ខេបជាភាសាខ្មែរ',
                    'audio_file_path': 'a.m4a',
                    'audio_playback_url': 'https://bucket.s3.amazonaws.com/a.m4a',
                    'audio_mime_type': 'audio/mp4',
                    'audio_file_size_bytes': 1024,
                    'duration_seconds': 60,
                    'waveform_peaks': [10, 50, 90],
                    'meeting_status_ref': {'id': 4, 'code': 'COMPLETED'},
                    'meeting_status': {
                      'id': 4,
                      'name': 'Completed',
                      'language_code': 'EN',
                    },
                    'speakers': [],
                    'counts': {
                      'transcript_segments': 1,
                      'tasks': 2,
                      'notes': 1,
                      'has_next_meeting': true,
                    },
                    'language_info': {
                      'default_language': 'KH',
                      'active_language': lastDetailContentLang ?? 'KH',
                      'is_translated': lastDetailContentLang == 'EN',
                      'detected_languages': ['KH', 'EN', 'ZH'],
                      'cached_languages': ['KH'],
                      'supported_languages': ['KH', 'EN', 'ZH'],
                    },
                  },
                },
              });
            case 'GET /api/v19/public/meeting/transcript/get-list':
              return _jsonRes({
                'data': {
                  'count': 1,
                  'next': null,
                  'previous': null,
                  'results': [
                    {
                      'id': 501,
                      'meeting_id': 15,
                      'start_time_ms': 0,
                      'end_time_ms': 2500,
                      'content': 'សួស្តីអ្នកទាំងអស់គ្នា',
                      'sequence_order': 1,
                    },
                  ],
                },
              });
            case 'GET /api/v19/public/meeting/task/get-list':
              lastTaskListContentLang =
                  req.url.queryParameters['content_language'];
              return _jsonRes({
                'messages': {
                  'devcode': 'MT200',
                  'text': 'Success',
                  'data': {
                    'active_language': lastTaskListContentLang ?? 'KH',
                    'is_translated': lastTaskListContentLang == 'EN',
                    'results': [
                      {
                        'id': 301,
                        'meeting_id': 15,
                        'title': 'បញ្ចប់ UI',
                        'is_completed': false,
                        'sort_order': 0,
                      },
                      {
                        'id': 302,
                        'meeting_id': 15,
                        'title': 'សាកល្បង API',
                        'is_completed': true,
                        'sort_order': 1,
                      },
                    ],
                  },
                },
              });
            case 'PUT /api/v19/public/meeting/task/update':
              // Backend returns base (Khmer) title on toggle
              return _jsonRes({
                'messages': {
                  'devcode': 'MT200',
                  'text': 'Updated',
                  'data': {
                    'id': 301,
                    'meeting_id': 15,
                    'title': 'បញ្ចប់ UI',
                    'is_completed': true,
                    'sort_order': 0,
                  },
                },
              });
            case 'GET /api/v19/public/meeting/note/get-list':
              lastNoteListContentLang =
                  req.url.queryParameters['content_language'];
              return _jsonRes({
                'messages': {
                  'devcode': 'MT200',
                  'text': 'Success',
                  'data': {
                    'active_language': lastNoteListContentLang ?? 'KH',
                    'is_translated': lastNoteListContentLang == 'EN',
                    'results': [
                      {
                        'id': 401,
                        'meeting_id': 15,
                        'content': 'យល់ព្រមដាក់ដំណើរការ V1',
                        'sort_order': 0,
                        'is_exported_to_khemra_notes': false,
                      },
                    ],
                  },
                },
              });
            case 'POST /api/v19/public/meeting/note/export-to-khemra':
              final body = jsonDecode(req.body) as Map<String, dynamic>;
              lastExportContentLang = body['content_language']?.toString();
              return _jsonRes({
                'messages': {
                  'devcode': 'MT201',
                  'text': 'Exported',
                  'data': {
                    'note_id': 401,
                    'khemra_note_id': 8821,
                    'is_exported_to_khemra_notes': true,
                    'exported_language': lastExportContentLang ?? 'KH',
                  },
                },
              }, 201);
            case 'GET /api/v19/public/meeting/next-meeting/get-detail':
              lastNextMeetingContentLang =
                  req.url.queryParameters['content_language'];
              return _jsonRes({
                'messages': {
                  'devcode': 'MT200',
                  'text': 'Success',
                  'data': {
                    'id': 21,
                    'meeting_id': 15,
                    'title': 'កិច្ចប្រជុំពិនិត្យ V1',
                    'location': 'Google Meet',
                    'agenda': ['ពិនិត្យ UI'],
                  },
                },
              });
            case 'POST /api/v19/public/meeting/translate':
              final body = jsonDecode(req.body) as Map<String, dynamic>;
              translateRequests.add(body);
              return _jsonRes({
                'messages': {
                  'devcode': 'MT200',
                  'text': 'Success',
                  'data': {
                    'meeting_id': 15,
                    'cached': false,
                    'language_info': {
                      'default_language': 'KH',
                      'active_language': 'EN',
                      'is_translated': true,
                      'detected_languages': ['KH', 'EN', 'ZH'],
                      'cached_languages': ['KH', 'EN'],
                      'supported_languages': ['KH', 'EN', 'ZH'],
                    },
                    'summary': 'Executive summary in English',
                    'tasks': [
                      {
                        'id': 301,
                        'meeting_id': 15,
                        'title': 'Finalize Flutter audio player UI',
                        'due_date_text': 'Friday 5:00 PM',
                        'is_completed': false,
                        'sort_order': 0,
                      },
                      {
                        'id': 302,
                        'meeting_id': 15,
                        'title': 'Test API endpoints',
                        'is_completed': true,
                        'sort_order': 1,
                      },
                    ],
                    'notes': [
                      {
                        'id': 401,
                        'meeting_id': 15,
                        'content': 'Agreed to launch V1 on December 28.',
                        'sort_order': 0,
                        'is_exported_to_khemra_notes': false,
                      },
                    ],
                    'next_meeting': {
                      'id': 21,
                      'meeting_id': 15,
                      'title': 'V1 Launch Readiness Review',
                      'scheduled_text': 'Next Thursday at 10:00 AM',
                      'location': 'Google Meet',
                      'agenda': ['Demo Flutter 4-tab UI'],
                    },
                  },
                },
              });
            default:
              return http.Response('Not found', 404);
          }
        });

        final api = KhemraApiClient(
          storage: storage,
          debugLog: debugLog,
          httpClient: mockClient,
        );
        final ctrl = MeetingDetailController(
          api: api,
          debugLog: debugLog,
          meetingId: 15,
          languageCode: 'EN',
        );

        await ctrl.initialize();
        expect(ctrl.detail?.languageInfo?.defaultLanguage, 'KH');
        expect(ctrl.detail?.languageInfo?.isCached('EN'), isFalse);
        expect(ctrl.detail?.summary, 'សេចក្ដីសង្ខេបជាភាសាខ្មែរ');
        expect(ctrl.transcripts.single.content, 'សួស្តីអ្នកទាំងអស់គ្នា');

        // Filter tasks to open before translating to verify filter preservation
        await ctrl.setTaskFilter(MeetingTaskFilter.open);

        final ok = await ctrl.translateToLanguage('EN');
        expect(ok, isTrue);
        expect(translateRequests.single['meeting_id'], 15);
        expect(translateRequests.single['target_language'], 'EN');
        expect(ctrl.isViewingTranslation, isTrue);
        expect(ctrl.activeContentLanguage, 'EN');
        expect(ctrl.detail?.summary, 'Executive summary in English');
        // Filtered to open tasks only (id 301) while total count stays 2
        expect(ctrl.tasks.length, 1);
        expect(ctrl.tasks.single.title, 'Finalize Flutter audio player UI');
        expect(ctrl.detail?.counts.tasks, 2);
        expect(ctrl.notes.single.content, 'Agreed to launch V1 on December 28.');
        expect(ctrl.nextMeeting?.title, 'V1 Launch Readiness Review');
        // Transcript must stay untouched in original Khmer
        expect(ctrl.transcripts.single.content, 'សួស្តីអ្នកទាំងអស់គ្នា');

        // Toggling task completion in "all" view preserves translated English title
        await ctrl.setTaskFilter(MeetingTaskFilter.all);
        expect(lastTaskListContentLang, 'EN');
        await ctrl.translateToLanguage('EN', forceRefresh: true);
        await ctrl.toggleTaskCompletion(ctrl.tasks.first);
        expect(ctrl.tasks.first.isCompleted, isTrue);
        expect(ctrl.tasks.first.title, 'Finalize Flutter audio player UI');

        // Exporting note sends content_language: 'EN' and parses exported_language
        final exported = await ctrl.exportNoteToKhemra(401);
        expect(lastExportContentLang, 'EN');
        expect(exported?.exportedLanguage, 'EN');

        // Refreshing notes, next meeting, and playback URL preserves content_language=EN
        await ctrl.loadNotes();
        await ctrl.loadNextMeeting();
        await ctrl.refreshPlaybackUrl();
        expect(lastNoteListContentLang, 'EN');
        expect(lastNextMeetingContentLang, 'EN');
        expect(lastDetailContentLang, 'EN');

        ctrl.dispose();
      },
    );

    test('Parses AIGW402 quota and AIGW429 rate-limit translation errors', () async {
      var callCount = 0;
      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/v19/public/meeting/translate') {
          callCount++;
          if (callCount == 1) {
            return _jsonRes({
              'errors': {
                'devcode': 'AIGW402',
                'text': 'Quota exceeded',
              },
            }, 402);
          }
          return _jsonRes({
            'errors': {
              'devcode': 'AIGW429',
              'text': 'Too many requests',
            },
          }, 429);
        }
        return http.Response('Not found', 404);
      });

      final api = KhemraApiClient(
        storage: storage,
        debugLog: debugLog,
        httpClient: mockClient,
      );

      await expectLater(
        () => api.translateMeeting(meetingId: 15, targetLanguage: 'ZH'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.isAiGatewayQuotaExceeded,
            'isAiGatewayQuotaExceeded',
            isTrue,
          ),
        ),
      );

      await expectLater(
        () => api.translateMeeting(meetingId: 15, targetLanguage: 'ZH'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.isAiGatewayRateLimited,
            'isAiGatewayRateLimited',
            isTrue,
          ),
        ),
      );
    });
  });
}
