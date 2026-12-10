import 'package:flutter/material.dart';

import '../services/library_controller.dart';

class SettingsScreen extends StatefulWidget {
  final LibraryController library;

  const SettingsScreen({super.key, required this.library});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _name = TextEditingController();
  final _url = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _root = TextEditingController();
  bool _webdavAsNas = false;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _username.dispose();
    _password.dispose();
    _root.dispose();
    super.dispose();
  }

  void _createPlaylist() {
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
              Navigator.pop(context);
            },
            child: const Text('创建'),
          ),
        ],
      ),
    );
  }

  Future<void> _addWebDav() async {
    final url = _url.text.trim();
    if (url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写 WebDAV 地址')),
      );
      return;
    }
    await widget.library.addWebDavSource(
      name: _name.text,
      url: url,
      username: _username.text,
      password: _password.text,
      rootPath: _root.text,
      kind: _webdavAsNas ? 'nas' : 'webdav',
    );
    _password.clear();
    if (mounted) FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.library,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('音乐来源', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => widget.library.addLocalFiles(),
                  icon: const Icon(Icons.audio_file),
                  label: const Text('添加本地歌曲'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => widget.library.addLocalDirectory(kind: 'local'),
                  icon: const Icon(Icons.folder_open),
                  label: const Text('扫描本地目录'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => widget.library.addLocalDirectory(kind: 'nas'),
                  icon: const Icon(Icons.dns_outlined),
                  label: const Text('扫描 NAS 目录'),
                ),
                OutlinedButton.icon(
                  onPressed: () => widget.library.refreshAllSources(),
                  icon: const Icon(Icons.refresh),
                  label: const Text('重新同步网盘'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'iOS 由于系统沙盒限制，不能像 Windows 一样直接扫描任意目录；'
              '请在文件选择器中手动选中歌曲或文件夹。Android 上扫描目录会退化为多选歌曲。',
              style: TextStyle(fontSize: 12),
            ),
            const Divider(height: 32),
            Text('WebDAV / OpenList 网盘', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Card(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  '中国移动云盘没有官方 WebDAV。请先在 NAS 或云服务器部署 OpenList，'
                  '添加“中国移动云盘 / 139Yun”存储，再把 OpenList 的 WebDAV 地址（通常是 http(s)://域名/dav）'
                  '和账号密码填在下面。这样 App 就能统一读取网盘与 NAS。',
                  style: TextStyle(fontSize: 13),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: '来源名称',
                hintText: '例如：移动云盘音乐',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _url,
              decoration: const InputDecoration(
                labelText: 'WebDAV 地址',
                hintText: 'https://your-domain/dav',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _username,
              decoration: const InputDecoration(
                labelText: '用户名（可留空）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: '密码 / 令牌',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _root,
              decoration: const InputDecoration(
                labelText: '音乐目录（可留空）',
                hintText: '例如：音乐/Music',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              title: const Text('归为 NAS 来源'),
              subtitle: const Text('开启后歌曲归属显示 N；群晖/威联通等 NAS 的 WebDAV 可开启'),
              value: _webdavAsNas,
              onChanged: (v) => setState(() => _webdavAsNas = v),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _addWebDav,
              icon: const Icon(Icons.add),
              label: const Text('添加并同步'),
            ),
            const Divider(height: 32),
            Text('已配置的来源', style: Theme.of(context).textTheme.titleLarge),
            if (widget.library.sources.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('暂无来源'),
              )
            else
              ...widget.library.sources.map(
                (source) => ListTile(
                  leading: Icon(source.resolvedKind == 'nas'
                      ? Icons.dns_outlined
                      : (source.type == 'webdav'
                          ? Icons.cloud_outlined
                          : Icons.folder_outlined)),
                  title: Text(source.name),
                  subtitle: Text(
                    source.resolvedKind == 'nas'
                        ? 'NAS'
                        : (source.type == 'webdav'
                            ? '${source.url}${source.rootPath == null || source.rootPath!.isEmpty ? '' : '/${source.rootPath}'}'
                            : '本地目录'),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => widget.library.removeSource(source.id),
                  ),
                ),
              ),
            const Divider(height: 32),
            Text('歌单管理', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: _createPlaylist,
                  icon: const Icon(Icons.playlist_add),
                  label: const Text('新建歌单'),
                ),
              ],
            ),
            if (widget.library.playlists.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('暂无歌单，可在播放页点「加入歌单」收藏歌曲'),
              )
            else
              ...widget.library.playlists.keys.map(
                (name) => ListTile(
                  leading: const Icon(Icons.playlist_play),
                  title: Text(name),
                  subtitle: Text('${widget.library.playlists[name]?.length ?? 0} 首歌曲'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => widget.library.deletePlaylist(name),
                  ),
                ),
              ),
            const Divider(height: 32),
            Text('音乐库', style: Theme.of(context).textTheme.titleLarge),
            ListTile(
              title: Text('共 ${widget.library.tracks.length} 首歌曲'),
              subtitle: const Text('清空会删除曲库、歌单和播放记忆，但不会删除原始文件'),
            ),
            OutlinedButton.icon(
              onPressed: () => showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('确认清空音乐库？'),
                  content: const Text('此操作不可撤销。'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('取消'),
                    ),
                    FilledButton(
                      onPressed: () async {
                        await widget.library.clearLibrary();
                        if (context.mounted) Navigator.pop(context);
                      },
                      child: const Text('清空'),
                    ),
                  ],
                ),
              ),
              icon: const Icon(Icons.delete_forever),
              label: const Text('清空音乐库'),
            ),
            const SizedBox(height: 24),
            const Text(
              'Melody Box v1.0\n'
              '密码以明文保存在本机应用数据中，请勿在公共设备上使用。',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        );
      },
    );
  }
}
