import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../controllers/minute_tracker_controller.dart';
import '../models/minute_tracker_models.dart';
import '../theme/khemra_theme.dart';

enum _CaptureMode { record, upload }

/// Opens the Record or Upload Meeting Audio bottom sheet and returns the newly
/// created `meeting_id` once the 3-step upload + confirm pipeline finishes.
Future<int?> showRecordOrUploadMeetingSheet(
  BuildContext context, {
  required MinuteTrackerController controller,
  required String languageCode,
}) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: KhemraColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _RecordOrUploadMeetingSheet(
      controller: controller,
      languageCode: languageCode,
    ),
  );
}

class _RecordOrUploadMeetingSheet extends StatefulWidget {
  const _RecordOrUploadMeetingSheet({
    required this.controller,
    required this.languageCode,
  });

  final MinuteTrackerController controller;
  final String languageCode;

  @override
  State<_RecordOrUploadMeetingSheet> createState() =>
      _RecordOrUploadMeetingSheetState();
}

class _RecordOrUploadMeetingSheetState
    extends State<_RecordOrUploadMeetingSheet> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _durationController = TextEditingController();

  _CaptureMode _mode = _CaptureMode.record;
  late String _outputLanguage;

  // Recorder state
  AudioRecorder? _recorder;
  StreamSubscription<Amplitude>? _ampSub;
  Timer? _recordTimer;
  bool _isRecording = false;
  bool _isPaused = false;
  int _recordedSeconds = 0;
  final List<int> _recordedPeaks = [];

  // Ready-to-upload audio payload
  Uint8List? _audioBytes;
  String? _audioFileName;
  String _audioMimeType = 'audio/mp4';
  int _durationSeconds = 0;
  List<int> _waveformPeaks = const [];
  String? _localError;

  @override
  void initState() {
    super.initState();
    widget.controller.resetUploadState();
    _outputLanguage = MeetingLanguageInfo.normalizeContentLanguage(
      widget.languageCode,
    );
    final now = DateTime.now();
    _titleController.text =
        'Meeting ${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _ampSub?.cancel();
    _recorder?.dispose();
    _titleController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
    setState(() {
      _localError = null;
      _audioBytes = null;
      _audioFileName = null;
      _recordedSeconds = 0;
      _recordedPeaks.clear();
    });

    try {
      _recorder ??= AudioRecorder();
      final permitted = await _recorder!.hasPermission();
      if (!permitted) {
        setState(() {
          _localError =
              'Microphone permission denied. Please grant mic access to record.';
        });
        return;
      }

      final tempDir = await getTemporaryDirectory();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final outPath = '${tempDir.path}/khemra_meeting_$ts.m4a';

      await _recorder!.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 96000,
          sampleRate: 44100,
          numChannels: 1,
        ),
        path: outPath,
      );

      _ampSub?.cancel();
      _ampSub = _recorder!
          .onAmplitudeChanged(const Duration(milliseconds: 180))
          .listen((amp) {
            if (!_isRecording || _isPaused || !mounted) return;
            // Convert dBFS (-60..0) to 0..100 integer peaks
            final db = amp.current.isFinite ? amp.current : -60.0;
            final normalized = (((db + 60.0) / 60.0) * 100)
                .round()
                .clamp(5, 100);
            setState(() => _recordedPeaks.add(normalized));
          });

      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!_isRecording || _isPaused || !mounted) return;
        setState(() => _recordedSeconds++);
      });

      setState(() {
        _isRecording = true;
        _isPaused = false;
      });
    } catch (e) {
      setState(() {
        _localError = 'Could not start audio recording: $e';
      });
    }
  }

  Future<void> _togglePauseRecording() async {
    if (_recorder == null || !_isRecording) return;
    try {
      if (_isPaused) {
        await _recorder!.resume();
        setState(() => _isPaused = false);
      } else {
        await _recorder!.pause();
        setState(() => _isPaused = true);
      }
    } catch (e) {
      setState(() => _localError = 'Recorder error: $e');
    }
  }

  Future<void> _stopRecording() async {
    if (_recorder == null || !_isRecording) return;
    _recordTimer?.cancel();
    _ampSub?.cancel();

    try {
      final path = await _recorder!.stop();
      setState(() {
        _isRecording = false;
        _isPaused = false;
      });

      if (path == null || path.isEmpty) {
        setState(() => _localError = 'Recording produced no file.');
        return;
      }

      final file = File(path);
      final bytes = await file.readAsBytes();
      final peaks = _recordedPeaks.isNotEmpty
          ? MinuteAudioRules.normalizeWaveformPeaks(_recordedPeaks)
          : MinuteAudioRules.synthesizeWaveformFromBytes(bytes);

      final durationSec = _recordedSeconds > 0 ? _recordedSeconds : 1;
      setState(() {
        _audioBytes = bytes;
        _audioFileName = path.split(Platform.pathSeparator).last;
        _audioMimeType = 'audio/mp4';
        _durationSeconds = durationSec;
        _durationController.text = durationSec.toString();
        _waveformPeaks = peaks;
      });
    } catch (e) {
      setState(() {
        _isRecording = false;
        _isPaused = false;
        _localError = 'Failed to finalize recording: $e';
      });
    }
  }

  Future<void> _discardRecording() async {
    _recordTimer?.cancel();
    _ampSub?.cancel();
    try {
      if (_isRecording) {
        await _recorder?.cancel();
      }
    } catch (_) {}
    setState(() {
      _isRecording = false;
      _isPaused = false;
      _recordedSeconds = 0;
      _recordedPeaks.clear();
      _audioBytes = null;
      _audioFileName = null;
      _durationSeconds = 0;
      _durationController.clear();
      _waveformPeaks = const [];
      _localError = null;
    });
  }

  Future<void> _pickAudioFile() async {
    setState(() => _localError = null);
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'Select Meeting Audio (.m4a, .mp3, .wav)',
        type: FileType.custom,
        allowedExtensions: MinuteAudioRules.allowedExtensions,
      );
      if (picked == null) return;

      final filename = picked.name;
      final mime = MinuteAudioRules.mimeTypeFromFilename(filename);
      final reportedSize = picked.lengthSync() ?? await picked.length() ?? 0;
      final validationError = MinuteAudioRules.validateAudioFile(
        filename: filename,
        sizeBytes: reportedSize,
        explicitMimeType: mime,
      );
      if (validationError != null) {
        setState(() => _localError = validationError);
        return;
      }

      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) {
        setState(() => _localError = 'Selected audio file is empty.');
        return;
      }

      final sizeCheck = MinuteAudioRules.validateAudioFile(
        filename: filename,
        sizeBytes: bytes.length,
        explicitMimeType: mime,
      );
      if (sizeCheck != null) {
        setState(() => _localError = sizeCheck);
        return;
      }

      var probedDurationSec = 0;
      if (!kIsWeb && picked.path != null && picked.path!.isNotEmpty) {
        probedDurationSec = await _probeLocalAudioDuration(picked.path!);
      }

      final peaks = MinuteAudioRules.synthesizeWaveformFromBytes(bytes);

      // Update default title if user hasn't customized it away from default
      final baseTitle = filename.replaceAll(RegExp(r'\.[^.]+$'), '').trim();
      if (_titleController.text.startsWith('Meeting ') &&
          baseTitle.isNotEmpty) {
        _titleController.text = baseTitle;
      }

      setState(() {
        _audioBytes = bytes;
        _audioFileName = filename;
        _audioMimeType = mime ?? 'audio/mp4';
        _durationSeconds = probedDurationSec;
        _durationController.text =
            probedDurationSec > 0 ? probedDurationSec.toString() : '';
        _waveformPeaks = peaks;
      });
    } catch (e) {
      setState(() => _localError = 'File selection failed: $e');
    }
  }

  Future<int> _probeLocalAudioDuration(String path) async {
    AudioPlayer? probe;
    try {
      probe = AudioPlayer();
      final dur = await probe.setFilePath(path);
      return dur?.inSeconds ?? 0;
    } catch (_) {
      return 0;
    } finally {
      try {
        await probe?.dispose();
      } catch (_) {}
    }
  }

  Future<void> _submitUpload() async {
    if (_audioBytes == null || _audioBytes!.isEmpty) {
      setState(() => _localError = 'Record or pick an audio file first.');
      return;
    }
    setState(() => _localError = null);

    final parsedDuration =
        int.tryParse(_durationController.text.trim()) ?? _durationSeconds;

    final meetingId = await widget.controller.uploadAndQueueMeeting(
      title: _titleController.text,
      audioBytes: _audioBytes!,
      audioMimeType: _audioMimeType,
      durationSeconds: parsedDuration < 0 ? 0 : parsedDuration,
      waveformPeaks: _waveformPeaks,
      languageCode: widget.languageCode,
      outputLanguage: _outputLanguage,
    );

    if (meetingId != null && mounted) {
      Navigator.of(context).pop(meetingId);
    }
  }

  String _stageText(MeetingUploadStage stage) {
    switch (stage) {
      case MeetingUploadStage.idle:
        return '';
      case MeetingUploadStage.requestingUrl:
        return 'Step 1/3: Requesting pre-signed S3 upload URL...';
      case MeetingUploadStage.uploadingToS3:
        return 'Step 2/3: Uploading audio directly to S3...';
      case MeetingUploadStage.confirmingUpload:
        return 'Step 3/3: Confirming upload & queuing AI pipeline...';
      case MeetingUploadStage.completed:
        return 'Queued for AI transcription!';
      case MeetingUploadStage.failed:
        return 'Upload failed';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final busy = ctrl.isUploading;
        final error = _localError ?? ctrl.uploadError;

        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            MediaQuery.viewInsetsOf(context).bottom + 20,
          ),
          child: SingleChildScrollView(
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
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'New Meeting Minute',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: KhemraColors.navyPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: busy ? null : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SegmentedButton<_CaptureMode>(
                  segments: const [
                    ButtonSegment(
                      value: _CaptureMode.record,
                      icon: Icon(Icons.mic_rounded, size: 17),
                      label: Text('Record (.m4a)'),
                    ),
                    ButtonSegment(
                      value: _CaptureMode.upload,
                      icon: Icon(Icons.upload_file_rounded, size: 17),
                      label: Text('Upload Audio'),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (busy || _isRecording)
                      ? null
                      : (sel) => setState(() {
                            _mode = sel.first;
                            _localError = null;
                          }),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _titleController,
                  enabled: !busy,
                  maxLength: 255,
                  decoration: const InputDecoration(
                    labelText: 'Meeting Title *',
                    hintText: 'e.g. Weekly Product Sync',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),

                if (_mode == _CaptureMode.record)
                  _buildRecorderCard(busy)
                else
                  _buildFilePickerCard(busy),

                if (_audioBytes != null) ...[
                  const SizedBox(height: 12),
                  _ReadyAudioSummary(
                    filename: _audioFileName ?? 'recording.m4a',
                    mimeType: _audioMimeType,
                    sizeBytes: _audioBytes!.length,
                    waveformPeaks: _waveformPeaks,
                    onClear: busy ? null : _discardRecording,
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _durationController,
                    enabled: !busy,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Duration (seconds)',
                      helperText:
                          'Sent in confirm-upload to optimize sync vs async & diarization (<= 15m multi-speaker).',
                    ),
                  ),
                ],

                const SizedBox(height: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'AI Minutes Output Language',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: KhemraColors.navyPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final code
                            in MeetingLanguageInfo.defaultSupportedLanguages)
                          ChoiceChip(
                            label: Text(
                              MeetingLanguageInfo.shortLabelFor(code),
                            ),
                            selected: _outputLanguage == code,
                            selectedColor: KhemraColors.navyPrimary,
                            backgroundColor: KhemraColors.canvas,
                            labelStyle: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _outputLanguage == code
                                  ? Colors.white
                                  : KhemraColors.textSecondary,
                              fontFamilyFallback: KhemraTheme.fontFallbacks,
                            ),
                            onSelected: busy
                                ? null
                                : (_) =>
                                    setState(() => _outputLanguage = code),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Default language for initial summary, tasks, notes & next meeting (switchable later).',
                      style: TextStyle(
                        fontSize: 11,
                        color: KhemraColors.textMuted,
                      ),
                    ),
                  ],
                ),

                if (busy) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: KhemraColors.assistantBubble,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _stageText(ctrl.uploadStage),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: KhemraColors.navyPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                if (error != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: KhemraColors.liveRedSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      error,
                      style: const TextStyle(
                        color: KhemraColors.liveRed,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: (busy || _isRecording || _audioBytes == null)
                      ? null
                      : _submitUpload,
                  icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: Text(
                    busy ? 'Uploading...' : 'Upload & Generate Minutes',
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildRecorderCard(bool busy) {
    final visiblePeaks = _recordedPeaks.length > 36
        ? _recordedPeaks.sublist(_recordedPeaks.length - 36)
        : _recordedPeaks;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KhemraColors.canvas,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isRecording ? KhemraColors.liveRed : KhemraColors.border,
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_isRecording)
                Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _isPaused
                        ? KhemraColors.warningAmber
                        : KhemraColors.liveRed,
                  ),
                ),
              Text(
                MinuteAudioRules.formatDurationSeconds(_recordedSeconds),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: KhemraColors.navyPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _isRecording
                ? (_isPaused ? 'Paused' : 'Recording AAC .m4a mono (96 kbps)')
                : 'Recommended: .m4a AAC mono • Multi-speaker diarization <= 15 min',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11.5,
              color: KhemraColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          // Live waveform preview
          SizedBox(
            height: 36,
            child: visiblePeaks.isEmpty
                ? const Center(
                    child: Text(
                      'Tap Start Recording to capture live waveform',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: KhemraColors.textMuted,
                      ),
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final peak in visiblePeaks)
                        Container(
                          width: 4,
                          height: 6 + (peak / 100.0) * 28,
                          margin: const EdgeInsets.symmetric(horizontal: 1.5),
                          decoration: BoxDecoration(
                            color: _isRecording
                                ? KhemraColors.liveRed
                                : KhemraColors.navyPrimary,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 14),
          if (!_isRecording)
            FilledButton.icon(
              onPressed: busy ? null : _startRecording,
              style: FilledButton.styleFrom(
                backgroundColor: KhemraColors.liveRed,
              ),
              icon: const Icon(Icons.fiber_manual_record_rounded, size: 18),
              label: Text(
                _audioBytes == null ? 'Start Recording' : 'Re-record',
              ),
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: _togglePauseRecording,
                  icon: Icon(
                    _isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    size: 18,
                  ),
                  label: Text(_isPaused ? 'Resume' : 'Pause'),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  onPressed: _stopRecording,
                  icon: const Icon(Icons.stop_rounded, size: 18),
                  label: const Text('Stop & Use'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildFilePickerCard(bool busy) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KhemraColors.canvas,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: KhemraColors.border),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.audio_file_rounded,
            size: 36,
            color: KhemraColors.navyPrimary,
          ),
          const SizedBox(height: 8),
          const Text(
            'Allowed formats: .m4a, .mp3, .wav (Max 500 MB)',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: KhemraColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: busy ? null : _pickAudioFile,
            icon: const Icon(Icons.folder_open_rounded, size: 18),
            label: Text(
              _audioBytes == null ? 'Choose Audio File' : 'Choose Different File',
            ),
          ),
        ],
      ),
    );
  }
}

class _ReadyAudioSummary extends StatelessWidget {
  const _ReadyAudioSummary({
    required this.filename,
    required this.mimeType,
    required this.sizeBytes,
    required this.waveformPeaks,
    this.onClear,
  });

  final String filename;
  final String mimeType;
  final int sizeBytes;
  final List<int> waveformPeaks;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: KhemraColors.positiveGreenSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: KhemraColors.positiveGreen.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.check_circle_rounded,
            color: KhemraColors.positiveGreen,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  filename,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: KhemraColors.navyPrimary,
                  ),
                ),
                Text(
                  '$mimeType • ${MinuteAudioRules.formatBytes(sizeBytes)} • ${waveformPeaks.length} peaks',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: KhemraColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (onClear != null)
            IconButton(
              onPressed: onClear,
              tooltip: 'Remove audio',
              icon: const Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: KhemraColors.textSecondary,
              ),
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              padding: EdgeInsets.zero,
            ),
        ],
      ),
    );
  }
}
