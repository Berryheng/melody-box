import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../models/track.dart';
import '../services/library_controller.dart';
import '../services/player_controller.dart';
import '../utils/lrc_parser.dart';
import 'equalizer_screen.dart';

class PlayerScreen extends StatelessWidget {
  final LibraryController library;
  final PlayerController player;

  const PlayerScreen({
    super.key,
    required this.library,
    required this.player,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: player,
      builder: (context, _) {
        final track = player.currentTrack;
        return Scaffold(
          appBar: AppBar(
            title: const Text('正在播放'),
            actions: [
              IconButton(
                tooltip: '播放队列',
                icon: const Icon(Icons.queue_music),
                onPressed: () => _showQueue(context),
              ),
              IconButton(
                tooltip: '均衡器与音效',
                icon: const Icon(Icons.equalizer),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => EqualizerScreen(library: library, player: player),
                  ),
                ),
              ),
            ],
          ),
          body: track == null
              ? const Center(child: Text('还没有播放任何歌曲'))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      _Cover(track: track, library: library),
                      const SizedBox(height: 20),
                      Text(
                        track.title,
                        style: Theme.of(context).textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${track.artist} · ${track.album}',
                        style: Theme.of(context).textTheme.bodyMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      _Progress(player: player),
                      const SizedBox(height: 8),
                      _Controls(player: player),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 220,
                        child: LyricsView(
                          key: ValueKey(track.id),
                          library: library,
                          player: player,
                          track: track,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => _showEffects(context),
                        icon: const Icon(Icons.tune),
                        label: const Text('音量、变速与音效'),
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }

  void _showQueue(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (context) => AnimatedBuilder(
        animation: player,
        builder: (context, _) {
          final queue = player.queue;
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: const Text('播放队列'),
                  trailing: TextButton(
                    onPressed: () => player.clearQueue(),
                    child: const Text('清空'),
                  ),
                ),
                Flexible(
                  child: queue.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(24),
                          child: Text('队列为空'),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          itemCount: queue.length,
                          itemBuilder: (context, index) {
                            final item = queue[index];
                            return ListTile(
                              title: Text(item.title),
                              subtitle: Text(item.artist),
                              selected: index == player.currentIndex,
                              onTap: () => player.playQueue(queue, index),
                              trailing: IconButton(
                                icon: const Icon(Icons.close),
                                onPressed: () => player.removeFromQueue(index),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showEffects(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (context) => AnimatedBuilder(
        animation: player,
        builder: (context, _) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('音量'),
              Slider(
                value: player.volume,
                onChanged: (v) => player.setVolume(v),
              ),
              const Text('播放速度'),
              Slider(
                value: player.speed,
                min: 0.5,
                max: 3.0,
                divisions: 25,
                label: '${player.speed.toStringAsFixed(2)}x',
                onChanged: (v) => player.setSpeed(v),
              ),
              SwitchListTile(
                title: const Text('跳过静音（仅 Android）'),
                value: false,
                onChanged: (_) {},
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  final Track track;
  final LibraryController library;

  const _Cover({required this.track, required this.library});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      key: ValueKey(track.id),
      future: library.fetchCoverBytes(track),
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        return ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            width: 220,
            height: 220,
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: bytes != null
                ? Image.memory(bytes, fit: BoxFit.cover)
                : const Icon(Icons.music_note, size: 80),
          ),
        );
      },
    );
  }
}

class _Progress extends StatelessWidget {
  final PlayerController player;

  const _Progress({required this.player});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Duration>(
      stream: player.positionStream,
      builder: (context, positionSnapshot) {
        return StreamBuilder<Duration?>(
          stream: player.durationStream,
          builder: (context, durationSnapshot) {
            final position = positionSnapshot.data ?? Duration.zero;
            final duration = durationSnapshot.data ?? Duration.zero;
            final maxMs = duration.inMilliseconds < 1 ? 1 : duration.inMilliseconds;
            final value = position.inMilliseconds.clamp(0, maxMs).toDouble();
            return Column(
              children: [
                Slider(
                  value: value,
                  max: maxMs.toDouble(),
                  onChanged: (v) => player.seek(Duration(milliseconds: v.toInt())),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(formatDuration(position)),
                      Text(formatDuration(duration)),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _Controls extends StatelessWidget {
  final PlayerController player;

  const _Controls({required this.player});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        IconButton(
          icon: Icon(
            Icons.shuffle,
            color: player.shuffle ? Theme.of(context).colorScheme.primary : null,
          ),
          onPressed: () => player.toggleShuffle(),
        ),
        IconButton(
          icon: const Icon(Icons.skip_previous, size: 36),
          onPressed: () => player.previous(),
        ),
        CircleAvatar(
          radius: 30,
          child: IconButton(
            icon: Icon(player.playing ? Icons.pause : Icons.play_arrow),
            onPressed: () => player.togglePlay(),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.skip_next, size: 36),
          onPressed: () => player.next(),
        ),
        IconButton(
          icon: Icon(
            player.loopMode == LoopMode.off
                ? Icons.repeat_off
                : (player.loopMode == LoopMode.one ? Icons.repeat_one : Icons.repeat),
            color: player.loopMode == LoopMode.off
                ? null
                : Theme.of(context).colorScheme.primary,
          ),
          onPressed: () {
            final next = player.loopMode == LoopMode.off
                ? LoopMode.all
                : (player.loopMode == LoopMode.all ? LoopMode.one : LoopMode.off);
            player.setLoopMode(next);
          },
        ),
      ],
    );
  }
}

class LyricsView extends StatefulWidget {
  final LibraryController library;
  final PlayerController player;
  final Track track;

  const LyricsView({
    super.key,
    required this.library,
    required this.player,
    required this.track,
  });

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  List<LyricLine> _lines = [];
  int _index = -1;
  final ScrollController _scroll = ScrollController();
  StreamSubscription<Duration>? _sub;

  @override
  void initState() {
    super.initState();
    widget.library.loadLyrics(widget.track).then((text) {
      if (!mounted || text == null) return;
      setState(() => _lines = parseLrc(text));
    });
    _sub = widget.player.positionStream.listen((position) {
      final index = lyricIndexAt(_lines, position);
      if (index != _index && index >= 0) {
        setState(() => _index = index);
        if (_scroll.hasClients) {
          _scroll.animateTo(
            (index * 36.0).clamp(0.0, _scroll.position.maxScrollExtent).toDouble(),
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        }
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_lines.isEmpty) {
      return Center(
        child: Text(
          '暂无歌词\n可在音乐文件旁放置同名 .lrc 文件',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      itemCount: _lines.length,
      itemExtent: 36,
      alignment: Alignment.center,
      itemBuilder: (context, index) => Center(
        child: Text(
          _lines[index].text,
          style: TextStyle(
            fontSize: index == _index ? 18 : 14,
            fontWeight: index == _index ? FontWeight.bold : FontWeight.normal,
            color: index == _index
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).textTheme.bodyMedium?.color,
          ),
        ),
      ),
    );
  }
}
