class Track {
  final String id;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final String uri;
  final String sourceType; // local | webdav
  final String? sourceId;
  final String? path;
  final String? lyricsPath;
  final String? coverPath;
  final String? coverUrl;
  final Map<String, String> headers;
  // 曲库归属：local | webdav | nas；为空时按 sourceType 推断（兼容旧数据）
  final String sourceKind;

  const Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    required this.uri,
    required this.sourceType,
    this.sourceId,
    this.path,
    this.lyricsPath,
    this.coverPath,
    this.coverUrl,
    this.headers = const {},
    this.sourceKind = '',
  });

  Duration get duration => Duration(milliseconds: durationMs);

  String get sourceLabel => sourceType == 'webdav' ? '网盘' : '本地';

  String get resolvedKind {
    if (sourceKind == 'nas' || sourceKind == 'webdav' || sourceKind == 'local') {
      return sourceKind;
    }
    return sourceType == 'webdav' ? 'webdav' : 'local';
  }

  // 归属徽章：本地=本，网盘=网，NAS=N
  String get originMark {
    switch (resolvedKind) {
      case 'nas':
        return 'N';
      case 'webdav':
        return '网';
      default:
        return '本';
    }
  }

  Track copyWith({
    String? title,
    String? artist,
    String? album,
    int? durationMs,
    String? lyricsPath,
    String? coverPath,
    String? coverUrl,
    Map<String, String>? headers,
    String? sourceKind,
  }) {
    return Track(
      id: id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      durationMs: durationMs ?? this.durationMs,
      uri: uri,
      sourceType: sourceType,
      sourceId: sourceId,
      path: path,
      lyricsPath: lyricsPath ?? this.lyricsPath,
      coverPath: coverPath ?? this.coverPath,
      coverUrl: coverUrl ?? this.coverUrl,
      headers: headers ?? this.headers,
      sourceKind: sourceKind ?? this.sourceKind,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'durationMs': durationMs,
        'uri': uri,
        'sourceType': sourceType,
        'sourceId': sourceId,
        'path': path,
        'lyricsPath': lyricsPath,
        'coverPath': coverPath,
        'coverUrl': coverUrl,
        'headers': headers,
        'sourceKind': sourceKind,
      };

  factory Track.fromJson(Map<String, dynamic> json) {
    final rawHeaders = json['headers'];
    final Map<String, String> headers = {};
    if (rawHeaders is Map) {
      rawHeaders.forEach((k, v) => headers[k.toString()] = v.toString());
    }
    return Track(
      id: json['id'] as String,
      title: json['title'] as String? ?? '未知标题',
      artist: json['artist'] as String? ?? '未知歌手',
      album: json['album'] as String? ?? '未知专辑',
      durationMs: json['durationMs'] as int? ?? 0,
      uri: json['uri'] as String,
      sourceType: json['sourceType'] as String? ?? 'local',
      sourceId: json['sourceId'] as String?,
      path: json['path'] as String?,
      lyricsPath: json['lyricsPath'] as String?,
      coverPath: json['coverPath'] as String?,
      coverUrl: json['coverUrl'] as String?,
      headers: headers,
      sourceKind: json['sourceKind'] as String? ?? '',
    );
  }
}

class SourceConfig {
  final String id;
  final String name;
  final String type; // local | webdav
  final String? url;
  final String? username;
  final String? password;
  final String? rootPath;
  // 归属类型：local | webdav | nas；为空时按 type 推断
  final String kind;

  const SourceConfig({
    required this.id,
    required this.name,
    required this.type,
    this.url,
    this.username,
    this.password,
    this.rootPath,
    this.kind = '',
  });

  String get resolvedKind {
    if (kind == 'nas' || kind == 'webdav' || kind == 'local') return kind;
    return type == 'webdav' ? 'webdav' : 'local';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type,
        'url': url,
        'username': username,
        'password': password,
        'rootPath': rootPath,
        'kind': kind,
      };

  factory SourceConfig.fromJson(Map<String, dynamic> json) => SourceConfig(
        id: json['id'] as String,
        name: json['name'] as String? ?? '未命名来源',
        type: json['type'] as String? ?? 'webdav',
        url: json['url'] as String?,
        username: json['username'] as String?,
        password: json['password'] as String?,
        rootPath: json['rootPath'] as String?,
        kind: json['kind'] as String? ?? '',
      );
}
