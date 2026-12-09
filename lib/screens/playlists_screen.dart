import 'package:flutter/material.dart';

import '../services/library_controller.dart';
import '../services/player_controller.dart';

class PlaylistsScreen extends StatefulWidget {
  final LibraryController library;
  final PlayerController player;

  const PlaylistsScreen({
    super.key,
    required this.library,
    required this.player,
  });

  @override
  State<PlaylistsScreen> createState() => _PlaylistsScreenState();
}

class _PlaylistsScreenState extends State<PlaylistsScreen> {
  final TextEditingController _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _createPlaylist() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('新建歌单'),
        content: TextField(
          controller: _name,
          decoration: const InputDecoration(hintText: '歌单名称'),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () async {
              await widget.library.createPlaylist(_name.text);
              _name.clear();
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('创建'),
          ),
        ],
      ),
    );
  }

  void _openPlaylist(String name) {
    final ids = widget.library.playlists[name] ?? [];
    final tracks = ids
        .map((id) => widget.library.getTrackById(id))
        .where((t) => t != null)
        .toList();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(name),
              subtitle: Text('${tracks.length} 首歌曲'),
              trailing: FilledButton(
                onPressed: tracks.isEmpty
                    ? null
                    : () {
                        Navigator.pop(context);
                        widget.player.playQueue(tracks.cast(), 0);
                      },
                child: const Text('播放全部'),
              ),
            ),
            Flexible(
              child: tracks.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('歌单为空，可在音乐库里长按歌曲选择“加入歌单”'),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: tracks.length,
                      itemBuilder: (context, index) {
                        final track = tracks[index]!;
                        return ListTile(
                          title: Text(track.title),
                          subtitle: Text(track.artist),
                          onTap: () {
                            Navigator.pop(context);
                            widget.player.playTrack(track, queue: tracks.cast());
                          },
                          trailing: IconButton(
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: () =>
                                widget.library.removeFromPlaylist(name, track.id),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.library,
      builder: (context, _) {
        final names = widget.library.playlists.keys.toList();
        return Scaffold(
          floatingActionButton: FloatingActionButton(
            onPressed: _createPlaylist,
            child: const Icon(Icons.add),
          ),
          body: names.isEmpty
              ? const Center(child: Text('还没有歌单，点击右下角创建。'))
              : ListView.builder(
                  itemCount: names.length,
                  itemBuilder: (context, index) {
                    final name = names[index];
                    final count = widget.library.playlists[name]?.length ?? 0;
                    return ListTile(
                      leading: const Icon(Icons.playlist_play),
                      title: Text(name),
                      subtitle: Text('$count 首歌曲'),
                      onTap: () => _openPlaylist(name),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => widget.library.deletePlaylist(name),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}
