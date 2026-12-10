import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/track.dart';
import '../services/library_controller.dart';
import '../services/player_controller.dart';
import '../utils/lrc_parser.dart';
import 'equalizer_screen.dart';

class PlayerScreen extends StatefulWidget {
  final LibraryController library;
  final PlayerController player;

  const PlayerScreen({
    super.key,
    required this.library,
    required this.player,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late final PageController _page;
  int? _lastPlayerIndex;
  bool _lyricsVisible = false;

  @override
  void initState() {
    super.initState();
    _lastPlayerIndex = widget.player.currentIndex ?? 0;
    _page = PageController(initialPage: _lastPlayerIndex!);
    widget.player.addListener(_onPlayerChanged);
  }

  void _onPlayerChanged() {
    final idx = widget.player.currentIndex;
    if (idx == null || idx == _lastPlayerIndex) return;
    _lastPlayerIndex = idx;
    if (_page.hasClients && _page.page?.round() != idx) {
      _page.animateToPage(
        idx,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    }
  }

  void _onPageChanged(int index) {
    _lastPlayerIndex = index;
    if (widget.player.currentIndex != index) {
      widget.player.playIndex(index);
    }
  }

  @override
  void dispose() {
    widget.player.removeListener(_onPlayerChanged);
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.player,
      builder: (context, _) {
        final queue = widget.player.queue;
        if (queue.isEmpty) {
          return Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(title: const Text('正在播放')),
            body: const Center(
              child: Text('还没有播放任何歌曲', style: TextStyle(color: Colors.white70)),
            ),
          );
        }
        final current = (widget.player.currentIndex ?? 0).clamp(0, queue.length - 1).toInt();
        final track = widget.player.currentTrack;
        return Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                controller: _page,
                scrollDirection: Axis.vertical,
                itemCount: queue.length,
                onPageChanged: _onPageChanged,
                itemBuilder: (context, index) => _TrackPage(track: queue[index], library: widget.library),
              ),
              if (_lyricsVisible && track != null)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 90,
                  bottom: 210,
                  child: LyricsView(
                    key: ValueKey('lyric_${track.id}'),
                    library: widget.library,
                    player: widget.player,
                    track: track,
                  ),
                ),
              _TopBar(player: widget.player, screen: this, lyricsVisible: _lyricsVisible),
              _BottomPanel(
                player: widget.player,
                screen: this,
                count: queue.length,
                current: current,
              ),
            ],
          ),
        );
      },
    );
  }

  void toggleLyrics() => setState(() => _lyricsVisible = !_lyricsVisible);
  void openQueue() => _showQueue(context);
  void openTimer() => _showSleepTimer(context);
  void openPlayMode() => _showPlayMode(context);
  void openAddToPlaylist() => _showAddToPlaylist(context);
  void openEqualizer() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EqualizerScreen(library: widget.library, player: widget.player),
      ),
    );
  }

  Future<void> addCurrentToPlaylist(String name) async {
    final track = widget.player.currentTrack;
    if (track == null) return;
    await widget.library.addToPlaylist(name, track.id);
  }

  void _showQueue(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (context) => AnimatedBuilder(
        animation: widget.player,
        builder: (context, _) {
          final queue = widget.player.queue;
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: const Text('播放队列'),
                  trailing: TextButton(
                    onPressed: () => widget.player.clearQueue(),
                    child: const Text('清空'),
                  ),
                ),
                Flexible(
                  child: queue.isEmpty
                      ? const Padding(padding: EdgeInsets.all(24), child: Text('队列为空'))
                      : ListView.builder(
                          shrinkWrap: true,
                          itemCount: queue.length,
                          itemBuilder: (context, index) {
                            final item = queue[index];
                            return ListTile(
                              title: Text(item.title),
                              subtitle: Text(item.artist),
                              selected: index == widget.player.currentIndex,
                              onTap: () {
                                widget.player.playIndex(index);
                                widget.player.play();
                                Navigator.pop(context);
                              },
                              trailing: IconButton(
                                icon: const Icon(Icons.close),
                                onPressed: () => widget.player.removeFromQueue(index),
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

  void _showSleepTimer(BuildContext context) {
    final options = <int?>[null, 5, 10, 15, 30, 45, 60];
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (context) => AnimatedBuilder(
        animation: widget.player,
        builder: (context, _) {
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Text('定时关闭', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                ),
                if (widget.player.sleepActive && widget.player.sleepEndAt != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                    child: Text(
                      '将在 ${_formatClock(widget.player.sleepEndAt!)} 停止播放',
                      style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.primary),
                    ),
                  ),
                ...options.map(
                  (minutes) => ListTile(
                    title: Text(minutes == null ? '关闭定时' : '$minutes 分钟后'),
                    trailing: _timerSelected(minutes)
                        ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
                        : null,
                    onTap: () {
                      if (minutes == null) {
                        widget.player.cancelSleepTimer();
                      } else {
                        widget.player.startSleepTimer(Duration(minutes: minutes));
                      }
                      Navigator.pop(context);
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

  bool _timerSelected(int? minutes) {
    if (minutes == null) return !widget.player.sleepActive;
    return widget.player.sleepActive && widget.player.sleepLength.inMinutes == minutes;
  }

  String _formatClock(DateTime end) {
    var diff = end.difference(DateTime.now());
    if (diff.isNegative) diff = Duration.zero;
    final h = diff.inHours;
    final m = diff.inMinutes % 60;
    if (h > 0) return '$h 小时 $m 分后';
    return '$m 分钟后';
  }

  void _showPlayMode(BuildContext context) {
    final modes = <PlayMode>[PlayMode.order, PlayMode.one, PlayMode.shuffle];
    final labels = {
      PlayMode.order: '顺序播放',
      PlayMode.one: '单曲循环',
      PlayMode.shuffle: '随机播放',
    };
    final icons = {
      PlayMode.order: Icons.repeat,
      PlayMode.one: Icons.repeat_one,
      PlayMode.shuffle: Icons.shuffle,
    };
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (context) => AnimatedBuilder(
        animation: widget.player,
        builder: (context, _) {
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Text('循环模式', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                ),
                ...modes.map(
                  (mode) => ListTile(
                    leading: Icon(icons[mode]),
                    title: Text(labels[mode]!),
                    trailing: widget.player.playMode == mode
                        ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
                        : null,
                    onTap: () {
                      widget.player.setPlayMode(mode);
                      Navigator.pop(context);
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

  void _showAddToPlaylist(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      isScrollControlled: true,
      builder: (context) => AnimatedBuilder(
        animation: widget.library,
        builder: (context, _) {
          final names = widget.library.playlists.keys.toList();
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Text('加入歌单', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                ),
                if (names.isEmpty)
                  const Padding(padding: EdgeInsets.all(16), child: Text('还没有歌单，可在下方新建')),
                ...names.map(
                  (name) => ListTile(
                    leading: const Icon(Icons.playlist_play),
                    title: Text(name),
                    onTap: () {
                      addCurrentToPlaylist(name);
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('已加入「$name」')),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      _showNewPlaylistDialog(context);
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('新建歌单并加入'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showNewPlaylistDialog(BuildContext context) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('新建歌单'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: '歌单名称'),
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isEmpty) return;
              widget.library.createPlaylist(name);
              addCurrentToPlaylist(name);
              Navigator.pop(context);
            },
            child: const Text('创建'),
          ),
        ],
      ),
    );
  }
}

class _TrackPage extends StatelessWidget {
  final Track track;
  final LibraryController library;

  const _TrackPage({required this.track, required this.library});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      key: ValueKey(track.id),
      future: library.fetchCoverBytes(track),
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        return Stack(
          fit: StackFit.expand,
          children: [
            // 模糊放大的封面作为背景，颜色随专辑图变化
            if (bytes != null)
              Positioned.fill(
                child: ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: 60, sigmaY: 60),
                  child: Transform.scale(
                    scale: 1.3,
                    child: Image.memory(
                      bytes,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: double.infinity,
                    ),
                  ),
                ),
              )
            else
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Theme.of(context).colorScheme.primaryContainer,
                      Theme.of(context).colorScheme.secondaryContainer,
                      Colors.black,
                    ],
                  ),
                ),
              ),
            // 压暗遮罩，让文字与按钮清晰
            Container(
              color: Colors.black.withOpacity(bytes != null ? 0.35 : 0.45),
            ),
            // iOS 风格圆角封面卡片
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 44, vertical: 150),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: bytes != null
                        ? Image.memory(bytes, fit: BoxFit.cover, width: double.infinity, height: double.infinity)
                        : Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Theme.of(context).colorScheme.primaryContainer,
                                  Theme.of(context).colorScheme.secondaryContainer,
                                ],
                              ),
                            ),
                            child: Center(
                              child: Icon(Icons.music_note, size: 80, color: Colors.white.withOpacity(0.35)),
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SourceBadge extends StatelessWidget {
  final Track? track;

  const _SourceBadge({required this.track});

  @override
  Widget build(BuildContext context) {
    final mark = track?.originMark ?? '本';
    final kind = track?.resolvedKind ?? 'local';
    final color = kind == 'nas'
        ? Colors.orangeAccent
        : (kind == 'webdav' ? Colors.lightBlueAccent : Colors.greenAccent);
    final label = kind == 'nas' ? 'NAS' : (kind == 'webdav' ? '网盘' : '本地');
    return Tooltip(
      message: '曲库归属：$label',
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: color.withOpacity(0.18),
          shape: BoxShape.circle,
          border: Border.all(color: color, width: 1),
        ),
        alignment: Alignment.center,
        child: Text(
          mark,
          style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final PlayerController player;
  final _PlayerScreenState screen;
  final bool lyricsVisible;

  const _TopBar({required this.player, required this.screen, required this.lyricsVisible});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              _GlassIconButton(
                icon: Icons.keyboard_arrow_down,
                size: 28,
                onPressed: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: 8),
              Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white.withOpacity(0.18), width: 0.6),
                ),
                child: TextButton(
                  onPressed: screen.toggleLyrics,
                  child: Text(
                    lyricsVisible ? '隐藏歌词' : '显示歌词',
                    style: TextStyle(color: lyricsVisible ? Colors.amberAccent : Colors.white, fontSize: 13),
                  ),
                ),
              ),
              const Spacer(),
              _GlassIconButton(
                tooltip: '播放队列',
                icon: Icons.queue_music,
                onPressed: screen.openQueue,
              ),
              const SizedBox(width: 8),
              _GlassIconButton(
                tooltip: '定时关闭',
                icon: Icons.timer,
                onPressed: screen.openTimer,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlassIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;
  final double size;
  final bool solid;

  const _GlassIconButton({
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 24,
    this.solid = false,
  });

  @override
  Widget build(BuildContext context) {
    final button = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(solid ? 0.16 : 0.10),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withOpacity(0.18), width: 0.6),
      ),
      child: IconButton(
        icon: Icon(icon, color: Colors.white, size: size),
        onPressed: onPressed,
        padding: EdgeInsets.zero,
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

class _BottomPanel extends StatelessWidget {
  final PlayerController player;
  final _PlayerScreenState screen;
  final int count;
  final int current;

  const _BottomPanel({
    required this.player,
    required this.screen,
    required this.count,
    required this.current,
  });

  @override
  Widget build(BuildContext context) {
    final track = player.currentTrack;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.10),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Colors.white.withOpacity(0.14), width: 0.6),
            ),
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          track?.title ?? '未知标题',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 6),
                      _SourceBadge(track: track),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: '加入歌单',
                        icon: const Icon(Icons.playlist_add, color: Colors.white, size: 22),
                        onPressed: screen.openAddToPlaylist,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          track == null ? '' : '${track.artist} · ${track.album}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 14),
                        ),
                      ),
                      Text('${current + 1}/$count', style: const TextStyle(color: Colors.white60, fontSize: 12)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _Progress(player: player),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _GlassIconButton(
                    tooltip: '循环模式',
                    icon: _modeIcon(player.playMode),
                    onPressed: screen.openPlayMode,
                  ),
                  _GlassIconButton(
                    icon: Icons.chevron_left,
                    size: 34,
                    onPressed: () => player.previous(),
                    solid: true,
                  ),
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.95),
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 12, offset: const Offset(0, 4))],
                    ),
                    child: IconButton(
                      icon: Icon(
                        player.playing ? Icons.pause : Icons.play_arrow,
                        color: Colors.black,
                        size: 30,
                      ),
                      onPressed: () => player.togglePlay(),
                    ),
                  ),
                  _GlassIconButton(
                    icon: Icons.chevron_right,
                    size: 34,
                    onPressed: () => player.next(),
                    solid: true,
                  ),
                  _GlassIconButton(
                    tooltip: '均衡器',
                    icon: Icons.equalizer,
                    onPressed: screen.openEqualizer,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  IconData _modeIcon(PlayMode mode) {
    switch (mode) {
      case PlayMode.one:
        return Icons.repeat_one;
      case PlayMode.shuffle:
        return Icons.shuffle;
      case PlayMode.order:
        return Icons.repeat;
    }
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
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 4,
                    activeTrackColor: Colors.white,
                    inactiveTrackColor: Colors.white.withOpacity(0.28),
                    thumbColor: Colors.white,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                    overlayColor: Colors.white.withOpacity(0.18),
                  ),
                  child: Slider(
                    value: value,
                    max: maxMs.toDouble(),
                    onChanged: (v) => player.seek(Duration(milliseconds: v.toInt())),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(formatDuration(position), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      Text(formatDuration(duration), style: const TextStyle(color: Colors.white70, fontSize: 12)),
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
          style: TextStyle(color: Colors.white70, fontSize: 14),
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      itemCount: _lines.length,
      itemExtent: 36,
      itemBuilder: (context, index) => Center(
        child: Text(
          _lines[index].text,
          style: TextStyle(
            fontSize: index == _index ? 18 : 14,
            fontWeight: index == _index ? FontWeight.bold : FontWeight.normal,
            color: index == _index ? Colors.amberAccent : Colors.white70,
          ),
        ),
      ),
    );
  }
}
