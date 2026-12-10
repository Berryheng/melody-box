import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audiotags/audiotags.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';
import '../utils/lrc_parser.dart';
import 'webdav_service.dart';

const audioExtensions = [
  'mp3', 'm4a', 'aac', 'flac', 'wav', 'ogg', 'opus', 'wma', 'aiff', 'ape',
];

class LibraryController extends ChangeNotifier {
  List<Track> tracks = [];
  List<SourceConfig> sources = [];
  Map<String, List<String>> playlists = {};
  String message = '';
  bool isScanning = false;

  List<String> lastQueueIds = [];
  String? lastTrackId;
  int lastPositionMs = 0;
  double volume = 1.0;
  double speed = 1.0;
  String loopMode = 'off';
  bool shuffle = false;
  List<double> eqGains = [];

  SharedPreferences? _prefs;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    tracks = _decodeList(_prefs!.getString('tracks_v1'), Track.fromJson);
    sources = _decodeList(_prefs!.getString('sources_v1'), SourceConfig.fromJson);
    final rawPlaylists = _prefs!.getString('playlists_v1');
    if (rawPlaylists != null && rawPlaylists.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawPlaylists) as Map<String, dynamic>;
        playlists = decoded.map(
          (k, v) => MapEntry(k, (v as List).map((e) => e.toString()).toList()),
        );
      } catch (_) {}
    }
    lastQueueIds = _prefs!.getStringList('last_queue_v1') ?? [];
    lastTrackId = _prefs!.getString('last_track_v1');
    lastPositionMs = _prefs!.getInt('last_position_v1') ?? 0;
    volume = _prefs!.getDouble('volume_v1') ?? 1.0;
    speed = _prefs!.getDouble('speed_v1') ?? 1.0;
    loopMode = _prefs!.getString('loop_v1') ?? 'off';
    shuffle = _prefs!.getBool('shuffle_v1') ?? false;
    eqGains = (_prefs!.getStringList('eq_gains_v1') ?? [])
        .map((e) => double.tryParse(e) ?? 0.0)
        .toList();
    notifyListeners();
  }

  List<T> _decodeList<T>(String? raw, T Function(Map<String, dynamic>) mapper) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(mapper)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> persist() async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    _prefs = prefs;
    await prefs.setString(
      'tracks_v1',
      jsonEncode(tracks.map((t) => t.toJson()).toList()),
    );
    await prefs.setString(
      'sources_v1',
      jsonEncode(sources.map((s) => s.toJson()).toList()),
    );
    await prefs.setString('playlists_v1', jsonEncode(playlists));
    await prefs.setStringList('last_queue_v1', lastQueueIds);
    if (lastTrackId != null) {
      await prefs.setString('last_track_v1', lastTrackId!);
    }
    await prefs.setInt('last_position_v1', lastPositionMs);
    await prefs.setDouble('volume_v1', volume);
    await prefs.setDouble('speed_v1', speed);
    await prefs.setString('loop_v1', loopMode);
    await prefs.setBool('shuffle_v1', shuffle);
    await prefs.setStringList(
      'eq_gains_v1',
      eqGains.map((e) => e.toStringAsFixed(2)).toList(),
    );
  }

  void _setMessage(String text) {
    message = text;
    notifyListeners();
  }

  Track? getTrackById(String id) {
    for (final t in tracks) {
      if (t.id == id) return t;
    }
    return null;
  }

  List<Track> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return tracks;
    return tracks.where((t) {
      return t.title.toLowerCase().contains(q) ||
          t.artist.toLowerCase().contains(q) ||
          t.album.toLowerCase().contains(q);
    }).toList();
  }

  String _audioUri(String path) {
    if (path.startsWith('http://') ||
        path.startsWith('https://') ||
        path.startsWith('content://') ||
        path.startsWith('file://')) {
      return path;
    }
    return Uri.file(path).toString();
  }

  Future<Track> _trackFromLocalPath(String path, {String? sourceId, String sourceKind = 'local'}) async {
    final baseName = fileNameWithoutExtension(path);
    var title = baseName;
    var artist = '未知歌手';
    var album = '未知专辑';
    var coverPath = '';
    try {
      final tag = await AudioTags.read(path);
      if (tag != null) {
        title = tag.title?.isNotEmpty == true ? tag.title! : baseName;
        artist = tag.trackArtist?.isNotEmpty == true
            ? tag.trackArtist!
            : (tag.albumArtist ?? '未知歌手');
        album = tag.album?.isNotEmpty == true ? tag.album! : '未知专辑';
        final pictures = tag.pictures;
        if (pictures != null && pictures.isNotEmpty) {
          final dir = await getApplicationCacheDirectory();
          final file = File('${dir.path}/cover_${baseName.hashCode}.jpg');
          await file.writeAsBytes(pictures.first.bytes);
          coverPath = file.path;
        }
      }
    } catch (_) {
      // Android 的 content:// 路径无法 direct 读取标签，保留文件名即可。
    }
    final dir = parentPath(path);
    var lyricsPath = '';
    if (dir.isNotEmpty && !path.startsWith('content://')) {
      final candidate = File(joinPath(dir, '$baseName.lrc'));
      if (candidate.existsSync()) lyricsPath = candidate.path;
    }
    return Track(
      id: 'local:$path',
      title: title,
      artist: artist,
      album: album,
      durationMs: 0,
      uri: _audioUri(path),
      sourceType: 'local',
      sourceId: sourceId,
      path: path,
      lyricsPath: lyricsPath.isEmpty ? null : lyricsPath,
      coverPath: coverPath.isEmpty ? null : coverPath,
      sourceKind: sourceKind,
    );
  }

  Future<void> addLocalFiles() async {
    try {
      final files = await FilePicker.pickFiles(type: FileType.audio);
      if (files.isEmpty) return;
      isScanning = true;
      notifyListeners();
      final added = <Track>[];
      for (final file in files) {
        final path = file.path;
        if (path == null) continue;
        added.add(await _trackFromLocalPath(path));
      }
      await _mergeTracks(added);
      _setMessage('已添加 ${added.length} 首本地歌曲');
    } catch (e) {
      _setMessage('添加本地歌曲失败：$e');
    } finally {
      isScanning = false;
      notifyListeners();
    }
  }

  Future<void> addLocalDirectory({String kind = 'local'}) async {
    try {
      if (Platform.isAndroid) {
        await addLocalFiles();
        return;
      }
      final uri = await FilePicker.pickDirectory();
      if (uri == null) return;
      if (uri.scheme != 'file') {
        _setMessage('当前系统不支持直接扫描该目录，请改用“添加本地歌曲”。');
        return;
      }
      final dirPath = uri.toFilePath();
      isScanning = true;
      notifyListeners();
      final source = SourceConfig(
        id: 'local-dir-${dirPath.hashCode}',
        name: dirPath.split(RegExp(r'[\\/]')).where((e) => e.isNotEmpty).last,
        type: 'local',
        kind: kind,
      );
      if (!sources.any((s) => s.id == source.id)) sources.add(source);
      final added = <Track>[];
      final stream = Directory(dirPath).list(recursive: true, followLinks: false);
      await for (final entity in stream) {
        if (entity is! File) continue;
        final ext = entity.path.split('.').last.toLowerCase();
        if (!audioExtensions.contains(ext)) continue;
        added.add(await _trackFromLocalPath(entity.path, sourceId: source.id, sourceKind: source.resolvedKind));
        if (added.length >= 5000) break;
      }
      await _mergeTracks(added);
      _setMessage('已扫描 ${added.length} 首歌曲');
    } catch (e) {
      _setMessage('扫描目录失败：$e');
    } finally {
      isScanning = false;
      notifyListeners();
    }
  }

  WebDavService serviceFor(SourceConfig source) => WebDavService(
        baseUrl: source.url ?? '',
        username: source.username,
        password: source.password,
      );

  Future<void> addWebDavSource({
    required String name,
    required String url,
    String? username,
    String? password,
    String rootPath = '',
    String kind = 'webdav',
  }) async {
    final source = SourceConfig(
      id: 'webdav-${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim().isEmpty ? 'WebDAV 网盘' : name.trim(),
      type: 'webdav',
      url: url.trim().replaceAll(RegExp(r'/$'), ''),
      username: username?.trim().isEmpty == true ? null : username?.trim(),
      password: password,
      rootPath: rootPath.trim().replaceAll(RegExp(r'^/+'), ''),
      kind: kind,
    );
    sources.add(source);
    await refreshWebDavSource(source);
  }

  Future<void> refreshWebDavSource(SourceConfig source) async {
    if (source.url == null || source.url!.isEmpty) return;
    isScanning = true;
    notifyListeners();
    try {
      final service = serviceFor(source);
      final entries = await service.listRecursive(source.rootPath ?? '');
      tracks.removeWhere((t) => t.sourceId == source.id);
      final added = <Track>[];
      for (final entry in entries) {
        if (entry.isDirectory) continue;
        final ext = entry.name.split('.').last.toLowerCase();
        if (!audioExtensions.contains(ext)) continue;
        final dir = parentPath(entry.path);
        final base = fileNameWithoutExtension(entry.path);
        added.add(
          Track(
            id: '${source.id}:${entry.path}',
            title: base,
            artist: source.name,
            album: dir.isEmpty ? source.name : dir,
            durationMs: 0,
            uri: service.fileUrl(entry.path),
            sourceType: 'webdav',
            sourceId: source.id,
            sourceKind: source.resolvedKind,
            path: entry.path,
            coverUrl: service.fileUrl(joinPath(dir, 'cover.jpg')),
            headers: service.authHeaders,
          ),
        );
      }
      await _mergeTracks(added);
      _setMessage('${source.name} 已同步 ${added.length} 首歌曲');
    } catch (e) {
      _setMessage('同步 ${source.name} 失败：$e');
    } finally {
      isScanning = false;
      notifyListeners();
    }
  }

  Future<void> refreshAllSources() async {
    for (final source in sources) {
      if (source.type == 'webdav') {
        await refreshWebDavSource(source);
      }
    }
  }

  Future<void> _mergeTracks(List<Track> incoming) async {
    final byId = {for (final t in tracks) t.id: t};
    for (final t in incoming) {
      byId[t.id] = t;
    }
    tracks = byId.values.toList();
    await persist();
    notifyListeners();
  }

  Future<void> removeSource(String id) async {
    sources.removeWhere((s) => s.id == id);
    tracks.removeWhere((t) => t.sourceId == id);
    await persist();
    notifyListeners();
  }

  Future<void> clearLibrary() async {
    tracks = [];
    sources = [];
    playlists = {};
    lastQueueIds = [];
    lastTrackId = null;
    lastPositionMs = 0;
    await persist();
    _setMessage('音乐库已清空');
  }

  Future<String?> loadLyrics(Track track) async {
    if (track.lyricsPath != null && track.lyricsPath!.isNotEmpty) {
      try {
        return await File(track.lyricsPath!).readAsString();
      } catch (_) {
        return null;
      }
    }
    if (track.sourceType == 'webdav' && track.path != null) {
      final source = sources.firstWhere(
        (s) => s.id == track.sourceId,
        orElse: () => const SourceConfig(id: '', name: '', type: ''),
      );
      if (source.id.isEmpty) return null;
      final service = serviceFor(source);
      final dir = parentPath(track.path!);
      final name = '${fileNameWithoutExtension(track.path!)}.lrc';
      return service.readText(joinPath(dir, name));
    }
    return null;
  }

  Future<void> savePlaybackState({
    required List<String> queueIds,
    required String? trackId,
    required int positionMs,
    required double volume,
    required double speed,
    required String loopMode,
    required bool shuffle,
    required List<double> eqGains,
  }) async {
    lastQueueIds = queueIds;
    lastTrackId = trackId;
    lastPositionMs = positionMs;
    this.volume = volume;
    this.speed = speed;
    this.loopMode = loopMode;
    this.shuffle = shuffle;
    this.eqGains = eqGains;
    await persist();
  }

  Future<void> createPlaylist(String name) async {
    final key = name.trim();
    if (key.isEmpty || playlists.containsKey(key)) return;
    playlists[key] = [];
    await persist();
    notifyListeners();
  }

  Future<void> deletePlaylist(String name) async {
    playlists.remove(name);
    await persist();
    notifyListeners();
  }

  Future<void> addToPlaylist(String name, String trackId) async {
    final list = playlists.putIfAbsent(name, () => []);
    if (!list.contains(trackId)) list.add(trackId);
    await persist();
    notifyListeners();
  }

  Future<void> removeFromPlaylist(String name, String trackId) async {
    playlists[name]?.remove(trackId);
    await persist();
    notifyListeners();
  }

  Future<Uint8List?> fetchCoverBytes(Track track) async {
    if (track.coverPath != null && track.coverPath!.isNotEmpty) {
      try {
        return await File(track.coverPath!).readAsBytes();
      } catch (_) {
        return null;
      }
    }
    if (track.coverUrl != null && track.coverUrl!.isNotEmpty) {
      try {
        final response = await http.get(
          Uri.parse(track.coverUrl!),
          headers: track.headers,
        );
        if (response.statusCode == 200) return response.bodyBytes;
      } catch (_) {}
    }
    return null;
  }
}
