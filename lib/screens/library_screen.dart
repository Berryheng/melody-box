import 'package:flutter/material.dart';

import '../models/track.dart';
import '../services/library_controller.dart';
import '../services/player_controller.dart';
import '../widgets/track_tile.dart';

class LibraryScreen extends StatefulWidget {
  final LibraryController library;
  final PlayerController player;

  const LibraryScreen({
    super.key,
    required this.library,
    required this.player,
  });

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final TextEditingController _search = TextEditingController();
  int _filter = 0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Track> _visibleTracks() {
    var list = widget.library.search(_search.text);
    if (_filter == 1) {
      list = list.where((t) => t.sourceType == 'local').toList();
    } else if (_filter == 2) {
      list = list.where((t) => t.sourceType == 'webdav').toList();
    }
    return list;
  }

  void _showActions(Track track) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.play_arrow),
              title: Text('播放 ${track.title}'),
              onTap: () {
                Navigator.pop(context);
                widget.player.playTrack(track);
              },
            ),
            ListTile(
              leading: const Icon(Icons.queue_music),
              title: const Text('加入播放队列'),
              onTap: () async {
                await widget.player.addToQueue(track);
                if (context.mounted) Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_add),
              title: const Text('加入歌单'),
              onTap: () {
                Navigator.pop(context);
                _choosePlaylist(track);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _choosePlaylist(Track track) {
    final names = widget.library.playlists.keys.toList();
    if (names.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先在“歌单”页创建一个歌单')),
      );
      return;
    }
    showDialog(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('选择歌单'),
        children: names
            .map(
              (name) => SimpleDialogOption(
                child: Text(name),
                onPressed: () async {
                  await widget.library.addToPlaylist(name, track.id);
                  if (context.mounted) Navigator.pop(context);
                },
              ),
            )
            .toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.library,
      builder: (context, _) {
        final tracks = _visibleTracks();
        final currentId = widget.player.currentTrack?.id;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _search,
                decoration: InputDecoration(
                  hintText: '搜索歌曲、歌手、专辑',
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  isDense: true,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('全部'),
                    selected: _filter == 0,
                    onSelected: (_) => setState(() => _filter = 0),
                  ),
                  ChoiceChip(
                    label: const Text('本地/NAS'),
                    selected: _filter == 1,
                    onSelected: (_) => setState(() => _filter = 1),
                  ),
                  ChoiceChip(
                    label: const Text('网盘/WebDAV'),
                    selected: _filter == 2,
                    onSelected: (_) => setState(() => _filter = 2),
                  ),
                ],
              ),
            ),
            if (widget.library.isScanning)
              const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: tracks.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          widget.library.tracks.isEmpty
                              ? '音乐库还是空的。去“设置”添加本地文件、NAS 目录或 WebDAV 网盘吧。'
                              : '没有匹配的歌曲',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: tracks.length,
                      itemBuilder: (context, index) {
                        final track = tracks[index];
                        return TrackTile(
                          track: track,
                          isCurrent: track.id == currentId,
                          onTap: () => widget.player.playTrack(
                            track,
                            queue: tracks,
                          ),
                          onMore: () => _showActions(track),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
