import 'package:flutter/material.dart';

import 'screens/equalizer_screen.dart';
import 'screens/library_screen.dart';
import 'screens/playlists_screen.dart';
import 'screens/player_screen.dart';
import 'screens/settings_screen.dart';
import 'services/library_controller.dart';
import 'services/player_controller.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final library = LibraryController();
  await library.load();
  final player = PlayerController(library: library);
  await player.initialize();
  runApp(MelodyBoxApp(library: library, player: player));
}

class MelodyBoxApp extends StatelessWidget {
  final LibraryController library;
  final PlayerController player;

  const MelodyBoxApp({
    super.key,
    required this.library,
    required this.player,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Melody Box',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF5B6BF5),
      ),
      home: HomeShell(library: library, player: player),
    );
  }
}

class HomeShell extends StatefulWidget {
  final LibraryController library;
  final PlayerController player;

  const HomeShell({
    super.key,
    required this.library,
    required this.player,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  String _lastMessage = '';

  @override
  void initState() {
    super.initState();
    widget.library.addListener(() {
      final message = widget.library.message;
      if (mounted && message.isNotEmpty && message != _lastMessage) {
        _lastMessage = message;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
        );
      }
    });
  }

  void _openPlayer() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerScreen(library: widget.library, player: widget.player),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      LibraryScreen(library: widget.library, player: widget.player),
      PlaylistsScreen(library: widget.library, player: widget.player),
      EqualizerScreen(library: widget.library, player: widget.player),
      SettingsScreen(library: widget.library),
    ];
    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: widget.player,
            builder: (context, _) {
              final track = widget.player.currentTrack;
              if (track == null) return const SizedBox.shrink();
              return ListTile(
                leading: const CircleAvatar(child: Icon(Icons.music_note)),
                title: Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  track.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  icon: Icon(
                    widget.player.playing ? Icons.pause : Icons.play_arrow,
                  ),
                  onPressed: () => widget.player.togglePlay(),
                ),
                onTap: _openPlayer,
              );
            },
          ),
          BottomNavigationBar(
            currentIndex: _index > 3 ? 0 : _index,
            onTap: (index) => setState(() => _index = index),
            type: BottomNavigationBarType.fixed,
            items: const [
              BottomNavigationBarItem(
                icon: Icon(Icons.library_music),
                label: '音乐库',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.playlist_play),
                label: '歌单',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.equalizer),
                label: '音效',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.settings),
                label: '设置',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
