import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../models/minute_tracker_models.dart';
import '../theme/khemra_theme.dart';

/// Bridges external tap-to-seek commands (from Transcript segments) and exposes
/// the current playback position for active segment highlighting.
class MeetingAudioPlayerController extends ChangeNotifier {
  Future<void> Function(Duration position, {bool autoPlay})? _seekHandler;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _isPlaying = false;

  Duration get position => _position;
  int get positionMs => _position.inMilliseconds;
  Duration get duration => _duration;
  bool get isPlaying => _isPlaying;

  void _attach(
    Future<void> Function(Duration position, {bool autoPlay}) handler,
  ) {
    _seekHandler = handler;
  }

  void _detach() {
    _seekHandler = null;
  }

  void _updateState({
    Duration? position,
    Duration? duration,
    bool? isPlaying,
  }) {
    var changed = false;
    if (position != null && position != _position) {
      _position = position;
      changed = true;
    }
    if (duration != null && duration != _duration) {
      _duration = duration;
      changed = true;
    }
    if (isPlaying != null && isPlaying != _isPlaying) {
      _isPlaying = isPlaying;
      changed = true;
    }
    if (changed) {
      notifyListeners();
    }
  }

  Future<void> seekTo(Duration position, {bool autoPlay = true}) async {
    _updateState(position: position);
    final handler = _seekHandler;
    if (handler != null) {
      await handler(position, autoPlay: autoPlay);
    }
  }
}

/// Interactive audio player card backed by `just_audio` with waveform peaks,
/// tap-to-seek, speed toggle, and automatic 403 pre-signed URL refresh.
class MeetingAudioPlayerCard extends StatefulWidget {
  const MeetingAudioPlayerCard({
    super.key,
    required this.playbackUrl,
    required this.durationSeconds,
    required this.waveformPeaks,
    required this.onRefreshPlaybackUrl,
    this.controller,
  });

  final String? playbackUrl;
  final int durationSeconds;
  final List<int> waveformPeaks;
  final Future<String?> Function() onRefreshPlaybackUrl;
  final MeetingAudioPlayerController? controller;

  @override
  State<MeetingAudioPlayerCard> createState() => _MeetingAudioPlayerCardState();
}

class _MeetingAudioPlayerCardState extends State<MeetingAudioPlayerCard> {
  AudioPlayer? _player;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<PlayerState>? _playerStateSub;

  String? _loadedUrl;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _isPlaying = false;
  bool _isBuffering = false;
  bool _isRefreshingUrl = false;
  bool _pluginUnavailable = false;
  double _speed = 1.0;
  String? _errorText;

  static const _speeds = [1.0, 1.25, 1.5, 2.0];

  @override
  void initState() {
    super.initState();
    _duration = Duration(seconds: widget.durationSeconds);
    widget.controller?._attach(_handleExternalSeek);
    _initPlayer();
  }

  @override
  void didUpdateWidget(covariant MeetingAudioPlayerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._detach();
      widget.controller?._attach(_handleExternalSeek);
    }
    if (oldWidget.durationSeconds != widget.durationSeconds &&
        _duration.inSeconds == 0) {
      _duration = Duration(seconds: widget.durationSeconds);
    }
    if (oldWidget.playbackUrl != widget.playbackUrl &&
        widget.playbackUrl != null &&
        widget.playbackUrl != _loadedUrl) {
      _loadUrl(widget.playbackUrl!, preservePosition: false);
    }
  }

  void _initPlayer() {
    try {
      final player = AudioPlayer();
      _player = player;
      _positionSub = player.positionStream.listen((pos) {
        if (!mounted) return;
        setState(() => _position = pos);
        widget.controller?._updateState(position: pos);
      });
      _durationSub = player.durationStream.listen((dur) {
        if (!mounted || dur == null) return;
        setState(() => _duration = dur);
        widget.controller?._updateState(duration: dur);
      });
      _playerStateSub = player.playerStateStream.listen((state) {
        if (!mounted) return;
        final buffering =
            state.processingState == ProcessingState.loading ||
            state.processingState == ProcessingState.buffering;
        final playing =
            state.playing &&
            state.processingState != ProcessingState.completed;
        if (state.processingState == ProcessingState.completed) {
          player.pause();
          player.seek(Duration.zero);
        }
        setState(() {
          _isBuffering = buffering;
          _isPlaying = playing;
        });
        widget.controller?._updateState(isPlaying: playing);
      });

      if (widget.playbackUrl != null && widget.playbackUrl!.isNotEmpty) {
        _loadUrl(widget.playbackUrl!, preservePosition: false);
      }
    } on MissingPluginException {
      _pluginUnavailable = true;
    } catch (_) {
      _pluginUnavailable = true;
    }
  }

  Future<bool> _loadUrl(
    String url, {
    required bool preservePosition,
    bool allow403Retry = true,
  }) async {
    final player = _player;
    if (player == null || _pluginUnavailable) return false;
    final resumeAt = preservePosition ? _position : Duration.zero;

    setState(() {
      _isBuffering = true;
      _errorText = null;
    });

    try {
      final loadedDuration = await player.setUrl(url);
      _loadedUrl = url;
      if (loadedDuration != null && loadedDuration > Duration.zero) {
        _duration = loadedDuration;
      } else if (widget.durationSeconds > 0) {
        _duration = Duration(seconds: widget.durationSeconds);
      }
      if (resumeAt > Duration.zero) {
        await player.seek(resumeAt);
      }
      await player.setSpeed(_speed);
      if (mounted) {
        setState(() => _isBuffering = false);
      }
      widget.controller?._updateState(duration: _duration);
      return true;
    } on MissingPluginException {
      if (mounted) {
        setState(() {
          _pluginUnavailable = true;
          _isBuffering = false;
        });
      }
      return false;
    } catch (e) {
      final errStr = e.toString().toLowerCase();
      final looksExpired =
          errStr.contains('403') ||
          errStr.contains('forbidden') ||
          errStr.contains('expired') ||
          errStr.contains('source error');

      if (looksExpired && allow403Retry) {
        return _recoverExpiredUrl(autoPlay: false);
      }

      if (mounted) {
        setState(() {
          _isBuffering = false;
          _errorText = 'Audio unavailable: $e';
        });
      }
      return false;
    }
  }

  Future<bool> _recoverExpiredUrl({required bool autoPlay}) async {
    if (_isRefreshingUrl) return false;
    setState(() {
      _isRefreshingUrl = true;
      _errorText = null;
    });
    try {
      final freshUrl = await widget.onRefreshPlaybackUrl();
      if (freshUrl == null || freshUrl.isEmpty) {
        if (mounted) {
          setState(() {
            _errorText = 'Playback link expired and could not be refreshed.';
          });
        }
        return false;
      }
      final ok = await _loadUrl(
        freshUrl,
        preservePosition: true,
        allow403Retry: false,
      );
      if (ok && autoPlay && _player != null) {
        await _player!.play();
      }
      return ok;
    } finally {
      if (mounted) {
        setState(() => _isRefreshingUrl = false);
      }
    }
  }

  Future<void> _handleExternalSeek(
    Duration position, {
    bool autoPlay = true,
  }) async {
    final clamped = _clampPosition(position);
    if (mounted) {
      setState(() => _position = clamped);
    }
    widget.controller?._updateState(position: clamped);

    final player = _player;
    if (player == null || _pluginUnavailable) return;

    if (_loadedUrl == null &&
        widget.playbackUrl != null &&
        widget.playbackUrl!.isNotEmpty) {
      final loaded = await _loadUrl(
        widget.playbackUrl!,
        preservePosition: false,
      );
      if (!loaded) return;
    }

    try {
      await player.seek(clamped);
      if (autoPlay) {
        await player.play();
      }
    } catch (e) {
      if (e.toString().contains('403')) {
        await _recoverExpiredUrl(autoPlay: autoPlay);
      }
    }
  }

  Duration _clampPosition(Duration pos) {
    if (pos < Duration.zero) return Duration.zero;
    if (_duration > Duration.zero && pos > _duration) return _duration;
    return pos;
  }

  Future<void> _togglePlayPause() async {
    final player = _player;
    if (player == null || _pluginUnavailable) return;

    if (_isPlaying) {
      await player.pause();
      return;
    }

    if (_loadedUrl == null) {
      final url = widget.playbackUrl;
      if (url == null || url.isEmpty) {
        final recovered = await _recoverExpiredUrl(autoPlay: true);
        if (!recovered) return;
        return;
      }
      final loaded = await _loadUrl(url, preservePosition: true);
      if (!loaded) return;
    }

    try {
      await player.play();
    } catch (e) {
      if (e.toString().contains('403')) {
        await _recoverExpiredUrl(autoPlay: true);
      } else if (mounted) {
        setState(() => _errorText = 'Playback failed: $e');
      }
    }
  }

  Future<void> _skipBy(int deltaSeconds) async {
    final target = _clampPosition(_position + Duration(seconds: deltaSeconds));
    await _handleExternalSeek(target, autoPlay: _isPlaying);
  }

  Future<void> _cycleSpeed() async {
    final idx = _speeds.indexOf(_speed);
    final next = _speeds[(idx + 1) % _speeds.length];
    setState(() => _speed = next);
    if (_player != null && !_pluginUnavailable) {
      try {
        await _player!.setSpeed(next);
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    widget.controller?._detach();
    _positionSub?.cancel();
    _durationSub?.cancel();
    _playerStateSub?.cancel();
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final totalMs = _duration.inMilliseconds > 0
        ? _duration.inMilliseconds
        : (widget.durationSeconds * 1000);
    final progress = totalMs > 0
        ? (_position.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : 0.0;
    final hasUrl =
        widget.playbackUrl != null && widget.playbackUrl!.trim().isNotEmpty;

    final peaks = widget.waveformPeaks.isNotEmpty
        ? widget.waveformPeaks
        : const <int>[
            20, 38, 52, 30, 64, 78, 45, 58, 86, 62, 40, 74, 55, 32, 68, 48,
            36, 72, 84, 50, 42, 66, 54, 28, 60, 76, 44, 34, 58, 46, 30, 22,
          ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: KhemraColors.navyPrimary,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // Play / Pause circle
              Material(
                color: hasUrl ? KhemraColors.goldAccent : KhemraColors.navySurface,
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: (!hasUrl || _isBuffering || _isRefreshingUrl)
                      ? null
                      : _togglePlayPause,
                  customBorder: const CircleBorder(),
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: (_isBuffering || _isRefreshingUrl)
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: KhemraColors.navyDark,
                            ),
                          )
                        : Icon(
                            _isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: hasUrl
                                ? KhemraColors.navyDark
                                : Colors.white54,
                            size: 26,
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Interactive waveform bar
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (details) {
                        if (totalMs <= 0) return;
                        final fraction =
                            (details.localPosition.dx / constraints.maxWidth)
                                .clamp(0.0, 1.0);
                        _handleExternalSeek(
                          Duration(milliseconds: (fraction * totalMs).round()),
                          autoPlay: _isPlaying,
                        );
                      },
                      onHorizontalDragUpdate: (details) {
                        if (totalMs <= 0) return;
                        final fraction =
                            (details.localPosition.dx / constraints.maxWidth)
                                .clamp(0.0, 1.0);
                        _handleExternalSeek(
                          Duration(milliseconds: (fraction * totalMs).round()),
                          autoPlay: _isPlaying,
                        );
                      },
                      child: SizedBox(
                        height: 44,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            for (var i = 0; i < peaks.length; i++)
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 1,
                                  ),
                                  child: Align(
                                    alignment: Alignment.center,
                                    child: Container(
                                      height:
                                          (6 + (peaks[i].clamp(0, 100) / 100) * 34),
                                      decoration: BoxDecoration(
                                        color:
                                            (i / peaks.length) <= progress
                                                ? KhemraColors.goldAccent
                                                : Colors.white.withValues(
                                                    alpha: 0.28,
                                                  ),
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Time & playback controls row
          Row(
            children: [
              Text(
                MinuteAudioRules.formatTimestampMs(_position.inMilliseconds),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Text(
                ' / ',
                style: TextStyle(color: Colors.white54, fontSize: 11.5),
              ),
              Text(
                MinuteAudioRules.formatTimestampMs(totalMs),
                style: const TextStyle(
                  color: Color(0xFFB5C3E3),
                  fontSize: 11.5,
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: hasUrl ? () => _skipBy(-10) : null,
                tooltip: 'Back 10s',
                icon: const Icon(
                  Icons.replay_10_rounded,
                  size: 19,
                  color: Colors.white,
                ),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: EdgeInsets.zero,
              ),
              IconButton(
                onPressed: hasUrl ? () => _skipBy(10) : null,
                tooltip: 'Forward 10s',
                icon: const Icon(
                  Icons.forward_10_rounded,
                  size: 19,
                  color: Colors.white,
                ),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: EdgeInsets.zero,
              ),
              const SizedBox(width: 4),
              InkWell(
                onTap: hasUrl ? _cycleSpeed : null,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: KhemraColors.navySurface,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${_speed == _speed.roundToDouble() ? _speed.toInt() : _speed}x',
                    style: const TextStyle(
                      color: KhemraColors.goldAccent,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _errorText!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFFCA5A5),
                      fontSize: 11.5,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _isRefreshingUrl
                      ? null
                      : () => _recoverExpiredUrl(autoPlay: true),
                  style: TextButton.styleFrom(
                    foregroundColor: KhemraColors.goldAccent,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 28),
                  ),
                  child: const Text('Refresh URL'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
