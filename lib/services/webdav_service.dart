import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

class WebDavEntry {
  final String name;
  final String path;
  final bool isDirectory;
  final int size;
  final DateTime? modified;

  const WebDavEntry({
    required this.name,
    required this.path,
    required this.isDirectory,
    required this.size,
    this.modified,
  });
}

T? _firstOrNull<T>(Iterable<T> items) => items.isEmpty ? null : items.first;

class WebDavService {
  final String baseUrl;
  final String? username;
  final String? password;

  WebDavService({
    required this.baseUrl,
    this.username,
    this.password,
  });

  Map<String, String> get authHeaders {
    if (username == null || username!.isEmpty) return {};
    final token = base64Encode(utf8.encode('$username:${password ?? ''}'));
    return {'Authorization': 'Basic $token'};
  }

  Uri buildUri(String path) {
    final base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    final clean = path.replaceAll(RegExp(r'^/+'), '');
    final encoded = clean.isEmpty
        ? ''
        : clean.split('/').map(Uri.encodeComponent).join('/');
    return Uri.parse(base + encoded);
  }

  String fileUrl(String path) => buildUri(path).toString();

  Future<List<WebDavEntry>> list(String path) async {
    final request = http.Request('PROPFIND', buildUri(path));
    request.headers.addAll({
      'Depth': '1',
      'Content-Type': 'application/xml; charset=utf-8',
      ...authHeaders,
    });
    final response = await request.send();
    final body = await response.stream.bytesToString();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('WebDAV 列表失败 ${response.statusCode}: ${body.substring(0, body.length > 160 ? 160 : body.length)}');
    }
    final document = XmlDocument.parse(body);
    final entries = <WebDavEntry>[];
    for (final node in document.findAllElements('response')) {
      final hrefRaw = _firstOrNull(node.findAllElements('href'))?.text ?? '';
      if (hrefRaw.isEmpty) continue;
      var decoded = Uri.decodeFull(hrefRaw);
      final hrefUri = Uri.tryParse(decoded);
      if (hrefUri != null && hrefUri.hasScheme) {
        decoded = hrefUri.path;
      }
      // 去掉 baseUrl 的路径前缀，得到网关内相对路径
      final basePath = Uri.parse(baseUrl).path.replaceAll(RegExp(r'/$'), '');
      if (basePath.isNotEmpty && decoded.startsWith(basePath)) {
        decoded = decoded.substring(basePath.length);
      }
      decoded = decoded.replaceAll(RegExp(r'^/+'), '');
      if (decoded.isEmpty) continue;
      final isDir = node.findAllElements('collection').isNotEmpty;
      final size = int.tryParse(
            _firstOrNull(node.findAllElements('getcontentlength'))?.text ?? '',
          ) ??
          0;
      final modifiedRaw = _firstOrNull(node.findAllElements('getlastmodified'))?.text;
      final modified = modifiedRaw == null ? null : DateTime.tryParse(modifiedRaw);
      final name = decoded.split('/').where((e) => e.isNotEmpty).last;
      if (!isDir && path != '' && decoded.endsWith('/')) continue;
      entries.add(
        WebDavEntry(
          name: name,
          path: decoded,
          isDirectory: isDir,
          size: size,
          modified: modified,
        ),
      );
    }
    return entries;
  }

  Future<List<WebDavEntry>> listRecursive(
    String rootPath, {
    int maxDepth = 6,
    int maxEntries = 5000,
  }) async {
    final result = <WebDavEntry>[];

    Future<void> walk(String dir, int depth) async {
      if (depth > maxDepth || result.length >= maxEntries) return;
      final entries = await list(dir);
      for (final entry in entries) {
        if (result.length >= maxEntries) break;
        result.add(entry);
        if (entry.isDirectory) {
          await walk(entry.path, depth + 1);
        }
      }
    }

    await walk(rootPath, 0);
    return result;
  }

  Future<String?> readText(String path) async {
    final response = await http.get(buildUri(path), headers: authHeaders);
    if (response.statusCode != 200) return null;
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }
}
