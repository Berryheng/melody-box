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
  });

  Duration get duration => Duration(milliseconds: durationMs);

  String get sourceLabel => sourceType == 'webdav' ? '网盘' : '本地';

  Track copyWith({
    String? title,
    String? artist,
    String? album,
    int? durationMs,
    String? lyricsPath,
    String? coverPath,
    String? coverUrl,
    Map<String, String>? headers,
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

  const SourceConfig({
    required this.id,
    required this.name,
    required this.type,
    this.url,
    this.username,
    this.password,
    this.rootPath,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type,
        'url': url,
        'username': username,
        'password': password,
        'rootPath': rootPath,
      };

  factory SourceConfig.fromJson(Map<String, dynamic> json) => SourceConfig(
        id: json['id'] as String,
        name: json['name'] as String? ?? '未命名来源',
        type: json['type'] as String? ?? 'webdav',
        url: json['url'] as String?,
        username: json['username'] as String?,
        password: json['password'] as String?,
        rootPath: json['rootPath'] as String?,
      );
}
