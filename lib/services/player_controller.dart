import 'dart:async';
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../models/track.dart';
import 'library_controller.dart';

enum PlayMode { order, one, shuffle }

class PlayerController extends ChangeNotifier {
  final LibraryController library;
  late final AudioPlayer _player;
  AndroidEqualizer? _equalizer;
  AndroidEqualizerParameters? _eqParams;
  List<Track> _queue = [];
  int? _currentIndex;
  DateTime _lastPersist = DateTime.fromMillisecondsSinceEpoch(0);
  bool _eqEnabled = true;

  Timer? _sleepTimer;
  DateTime? _sleepEndAt;
  Duration _sleepLength = Duration.zero;

  PlayerController({required this.library}) {
    if (Platform.isAndroid) {
      _equalizer = AndroidEqualizer();
      _player = AudioPlayer(
        audioPipeline: AudioPipeline(androidAudioEffects: [_equalizer!]),
      );
    } else {
      _player = AudioPlayer();
    }
    _bind();
  }

  AudioPlayer get player => _player;

  List<Track> get queue => List.unmodifiable(_queue);

  Track? get currentTrack {
    final index = _currentIndex ?? _player.currentIndex;
    if (index == null || index < 0 || index >= _queue.length) return null;
    return _queue[index];
  }

  int? get currentIndex => _currentIndex ?? _player.currentIndex;

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  Stream<bool> get playingStream => _player.playingStream;

  bool get playing => _player.playing;
  double get volume => _player.volume;
  double get speed => _player.speed;
  LoopMode get loopMode => _player.loopMode;
  bool get shuffle => _player.shuffleModeEnabled;
  bool get eqSupported => _equalizer != null;
  bool get eqEnabled => _eqEnabled;
  List<AndroidEqualizerBand> get eqBands => _eqParams?.bands ?? [];

  bool get sleepActive => _sleepTimer != null && _sleepTimer!.isActive;
  DateTime? get sleepEndAt => _sleepEndAt;
  Duration get sleepLength => _sleepLength;

  PlayMode get playMode {
    if (_player.shuffleModeEnabled) return PlayMode.shuffle;
    if (_player.loopMode == LoopMode.one) return PlayMode.one;
    return PlayMode.order;
  }

  void _bind() {
    _player.currentIndexStream.listen((index) {
      _currentIndex = index;
      _persist();
      notifyListeners();
    });
    _player.playerStateStream.listen((_) => notifyListeners());
    _player.playingStream.listen((_) => notifyListeners());
    _player.sequenceStateStream.listen((_) => notifyListeners());
    _player.positionStream.listen((_) {
      if (DateTime.now().difference(_lastPersist) > const Duration(seconds: 10)) {
        _persist();
      }
    });
  }

  Future<void> initialize() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    await _player.setVolume(library.volume);
    await _player.setSpeed(library.speed);
    await _player.setLoopMode(_loopModeFromString(library.loopMode));
    await _player.setShuffleModeEnabled(library.shuffle);

    if (_equalizer != null) {
      try {
        _eqParams = await _equalizer!.parameters;
        if (library.eqGains.length == _eqParams!.bands.length) {
          for (var i = 0; i < _eqParams!.bands.length; i++) {
            await _eqParams!.bands[i].setGain(library.eqGains[i]);
          }
        }
      } catch (_) {
        _eqParams = null;
      }
    }

    final restored = <Track>[];
    for (final id in library.lastQueueIds) {
      final track = library.getTrackById(id);
      if (track != null) restored.add(track);
    }
    if (restored.isNotEmpty) {
      await _setQueue(
        restored,
        initialIndex: 0,
        initialPosition: Duration(milliseconds: library.lastPositionMs),
      );
    }
    notifyListeners();
  }

  LoopMode _loopModeFromString(String value) {
    switch (value) {
      case 'all':
        return LoopMode.all;
      case 'one':
        return LoopMode.one;
      default:
        return LoopMode.off;
    }
  }

  String _loopModeToString(LoopMode mode) {
    switch (mode) {
      case LoopMode.all:
        return 'all';
      case LoopMode.one:
        return 'one';
      default:
        return 'off';
    }
  }

  AudioSource _source(Track track) {
    return AudioSource.uri(
      Uri.parse(track.uri),
      headers: track.headers.isEmpty ? null : track.headers,
      tag: track.id,
    );
  }

  Future<void> _setQueue(
    List<Track> tracks, {
    int initialIndex = 0,
    Duration initialPosition = Duration.zero,
  }) async {
    _queue = List.of(tracks);
    var index = initialIndex;
    if (index < 0 || index >= _queue.length) index = 0;
    _currentIndex = _queue.isEmpty ? null : index;
    if (_queue.isEmpty) {
      await _player.clearAudioSources();
    } else {
      await _player.setAudioSources(
        _queue.map(_source).toList(),
        initialIndex: index,
        initialPosition: initialPosition,
        preload: true,
      );
    }
    _persist();
    notifyListeners();
  }

  Future<void> playTrack(Track track, {List<Track>? queue}) async {
    final list = queue ?? [track];
    final index = list.indexWhere((t) => t.id == track.id);
    await _setQueue(list, initialIndex: index < 0 ? 0 : index);
    await _player.play();
  }

  Future<void> playQueue(List<Track> tracks, int index) async {
    await _setQueue(tracks, initialIndex: index);
    await _player.play();
  }

  Future<void> addToQueue(Track track) async {
    if (_queue.any((t) => t.id == track.id)) return;
    _queue.add(track);
    await _player.addAudioSource(_source(track));
    _persist();
    notifyListeners();
  }

  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _queue.removeAt(index);
    await _player.removeAudioSourceAt(index);
    _persist();
    notifyListeners();
  }

  Future<void> clearQueue() async {
    _queue = [];
    _currentIndex = null;
    await _player.clearAudioSources();
    _persist();
    notifyListeners();
  }

  Future<void> play() async => _player.play();
  Future<void> pause() async => _player.pause();
  Future<void> togglePlay() async {
    if (_player.playing) {
      await _player.pause();
    } else {
      await _player.play();
    }
  }

  Future<void> seek(Duration position) => _player.seek(position);

  Future<void> next() async {
    await _player.seekToNext();
    await _player.play();
  }

  Future<void> previous() async {
    if (_player.position > const Duration(seconds: 3)) {
      await _player.seek(Duration.zero);
      return;
    }
    await _player.seekToPrevious();
    await _player.play();
  }

  Future<void> setVolume(double value) async {
    await _player.setVolume(value.clamp(0.0, 1.0).toDouble());
    _persist();
    notifyListeners();
  }

  Future<void> setSpeed(double value) async {
    final v = value.clamp(0.5, 3.0).toDouble();
    await _player.setSpeed(v);
    _persist();
    notifyListeners();
  }

  Future<void> setLoopMode(LoopMode mode) async {
    await _player.setLoopMode(mode);
    _persist();
    notifyListeners();
  }

  Future<void> toggleShuffle() async {
    await _player.setShuffleModeEnabled(!_player.shuffleModeEnabled);
    _persist();
    notifyListeners();
  }

  Future<void> setPlayMode(PlayMode mode) async {
    switch (mode) {
      case PlayMode.order:
        await _player.setShuffleModeEnabled(false);
        await _player.setLoopMode(LoopMode.all);
        break;
      case PlayMode.one:
        await _player.setShuffleModeEnabled(false);
        await _player.setLoopMode(LoopMode.one);
        break;
      case PlayMode.shuffle:
        await _player.setLoopMode(LoopMode.all);
        await _player.setShuffleModeEnabled(true);
        break;
    }
    _persist();
    notifyListeners();
  }

  Future<void> cyclePlayMode() {
    PlayMode next = PlayMode.order;
    switch (playMode) {
      case PlayMode.order:
        next = PlayMode.one;
        break;
      case PlayMode.one:
        next = PlayMode.shuffle;
        break;
      case PlayMode.shuffle:
        next = PlayMode.order;
        break;
    }
    return setPlayMode(next);
  }

  void startSleepTimer(Duration length) {
    cancelSleepTimer(notify: false);
    _sleepLength = length;
    _sleepEndAt = DateTime.now().add(length);
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final end = _sleepEndAt;
      if (end == null || !DateTime.now().isBefore(end)) {
        _player.pause();
        cancelSleepTimer();
      } else {
        notifyListeners();
      }
    });
    notifyListeners();
  }

  void cancelSleepTimer({bool notify = true}) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepEndAt = null;
    _sleepLength = Duration.zero;
    if (notify) notifyListeners();
  }

  Future<void> playIndex(int index) async {
    if (index < 0 || index >= _queue.length) return;
    await _player.seek(Duration.zero, index: index);
    _currentIndex = index;
    notifyListeners();
  }

  Future<void> refreshEqParams() async {
    if (_equalizer == null) return;
    try {
      _eqParams = await _equalizer!.parameters;
      notifyListeners();
    } catch (_) {
      _eqParams = null;
    }
  }

  Future<void> setEqEnabled(bool enabled) async {
    if (_equalizer == null) return;
    _eqEnabled = enabled;
    await _equalizer!.setEnabled(enabled);
    _persist();
    notifyListeners();
  }

  Future<void> setEqGain(int index, double gain) async {
    if (_eqParams == null || index < 0 || index >= _eqParams!.bands.length) {
      return;
    }
    await _eqParams!.bands[index].setGain(gain.clamp(-15.0, 15.0).toDouble());
    await _persistEq();
    notifyListeners();
  }

  Future<void> applyEqPreset(String name) async {
    if (_eqParams == null) return;
    final count = _eqParams!.bands.length;
    if (count == 0) return;
    final template = _presetTemplate(name);
    for (var i = 0; i < count; i++) {
      final pos = count == 1 ? 0.0 : i / (count - 1) * (template.length - 1);
      final low = pos.floor().clamp(0, template.length - 1);
      final high = (low + 1).clamp(0, template.length - 1);
      final t = pos - low;
      final gain = template[low] * (1 - t) + template[high] * t;
      await _eqParams!.bands[i].setGain(gain);
    }
    await _persistEq();
    notifyListeners();
  }

  List<double> _presetTemplate(String name) {
    switch (name) {
      case '低音增强':
        return [8, 6, 3, 0, -1, -1, -2];
      case '人声':
        return [-2, 0, 4, 6, 4, 1, 0];
      case '摇滚':
        return [6, 4, 0, -2, 1, 4, 6];
      case '电子':
        return [7, 5, 1, -1, 2, 5, 7];
      case '高音增强':
        return [-1, -1, 0, 2, 5, 7, 8];
      default:
        return [0, 0, 0, 0, 0, 0, 0];
    }
  }

  Future<void> _persistEq() async {
    if (_eqParams != null) {
      library.eqGains =
          _eqParams!.bands.map((b) => b.gain).toList();
    }
    _persist();
  }

  void _persist() {
    _lastPersist = DateTime.now();
    library
        .savePlaybackState(
          queueIds: _queue.map((t) => t.id).toList(),
          trackId: currentTrack?.id,
          positionMs: _player.position.inMilliseconds,
          volume: _player.volume,
          speed: _player.speed,
          loopMode: _loopModeToString(_player.loopMode),
          shuffle: _player.shuffleModeEnabled,
          eqGains: library.eqGains,
        )
        .catchError((_) {});
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _player.dispose();
    super.dispose();
  }
}
