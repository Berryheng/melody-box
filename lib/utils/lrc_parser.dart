class LyricLine {
  final Duration time;
  final String text;

  const LyricLine({required this.time, required this.text});
}

List<LyricLine> parseLrc(String content) {
  final lines = <LyricLine>[];
  final reg = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\](.*)$');
  for (final raw in content.split(RegExp(r'\r?\n'))) {
    final m = reg.firstMatch(raw.trim());
    if (m == null) continue;
    final minute = int.tryParse(m.group(1)!) ?? 0;
    final second = int.tryParse(m.group(2)!) ?? 0;
    var millis = 0;
    final frac = m.group(3);
    if (frac != null && frac.isNotEmpty) {
      final v = int.tryParse(frac) ?? 0;
      millis = frac.length == 1 ? v * 100 : (frac.length == 2 ? v * 10 : v);
    }
    final text = m.group(4)?.trim() ?? '';
    lines.add(
      LyricLine(
        time: Duration(minutes: minute, seconds: second, milliseconds: millis),
        text: text,
      ),
    );
  }
  lines.sort((a, b) => a.time.compareTo(b.time));
  return lines;
}

int lyricIndexAt(List<LyricLine> lines, Duration position) {
  if (lines.isEmpty) return -1;
  var left = 0;
  var right = lines.length - 1;
  var result = -1;
  while (left <= right) {
    final mid = (left + right) ~/ 2;
    if (lines[mid].time <= position) {
      result = mid;
      left = mid + 1;
    } else {
      right = mid - 1;
    }
  }
  return result;
}

String formatDuration(Duration d) {
  final total = d.inSeconds;
  final m = total ~/ 60;
  final s = total % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

String fileNameWithoutExtension(String path) {
  final name = path.split(RegExp(r'[\\/]')).last;
  final dot = name.lastIndexOf('.');
  return dot > 0 ? name.substring(0, dot) : name;
}

String parentPath(String path) {
  final parts = path.split(RegExp(r'[\\/]'));
  if (parts.length <= 1) return '';
  return parts.take(parts.length - 1).join('/');
}

String joinPath(String a, String b) {
  if (a.isEmpty) return b;
  if (b.isEmpty) return a;
  return '${a.replaceAll(RegExp(r'/$'), '')}/$b';
}
