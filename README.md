# Melody Box

一套 Flutter 代码构建的跨平台音乐播放器，目标平台：**Windows / Android / iOS**。

支持：
- 本地音乐文件与网盘/NAS 共享目录（Windows/macOS 可直接扫描目录；Android/iOS 通过系统文件选择器）
- WebDAV 网关（推荐用 OpenList 挂载中国移动云盘、阿里云盘、百度网盘或 NAS）
- 播放控制、队列、歌单、搜索
- 封面、同名 `.lrc` 歌词、播放记忆（退出后恢复上次队列与进度）
- 均衡器（Android 原生 5~10 段）与音量、变速等音效
- 后台音频会话配置（iOS/Android）

## 为什么网盘走 OpenList/WebDAV

中国移动云盘（139 云盘）**没有官方 WebDAV**，官方开放平台也只面向企业签约客户，不对个人开发者开放。
因此本项目不直连移动云盘接口，而是通过你自己部署的 **OpenList**：

1. 在 NAS / 云服务器 / 一台长期在线的小主机上部署 OpenList（≥ v4.2.4）。
2. 在 OpenList 中添加存储 `中国移动云盘 / 139Yun`，推荐 `personal_new` 类型，按 OpenList 文档填写账号、Cookie 或 Authorization。
3. App 的设置页填写 OpenList 的 WebDAV 地址（通常是 `http(s)://域名/dav`）和账号密码。
4. App 通过 WebDAV 列目录、读取音乐与同名歌词。

这同时解决了 NAS、移动云盘和其他网盘的统一接入，也避免在 App 里硬编码各网盘的私有接口。

> 风险提示：OpenList 的 139Yun 驱动属于逆向产物，项目方声明不主动维护；移动云盘对第三方挂载有风控记录。建议用小号或非主力账号，别把唯一副本放在这条链路上。

## 云端构建（不需要在你电脑安装开发环境）

仓库的 `.github/workflows/` 包含三个工作流，推送到 `main` 后自动运行：

| 工作流 | 运行器 | 产物 |
| --- | --- | --- |
| `build-android.yml` | ubuntu-latest | `melody-box-android.apk` |
| `build-windows.yml` | windows-latest | `melody-box-windows.zip` |
| `build-ios.yml` | macos-latest | `melody-box-ios-unsigned.zip`（未签名 `.app`） |

在 GitHub 仓库页面进入 **Actions**，选择对应工作流，完成后从 Artifacts 下载。

### iOS 签名说明

GitHub Actions 产出的是**未签名** `.app`，无法直接安装到 iPhone。要生成可安装的 IPA/TestFlight 包，需要：

- Apple Developer Program 账号（年费）
- 一台 macOS 构建机（GitHub Actions macOS runner、Codemagic、Xcode Cloud 均可）
- 对应的签名证书与描述文件

拿到签名环境后，把工作流中的 `flutter build ios --release --no-codesign` 换成：

```bash
flutter build ipa --release --export-options-plist=ExportOptions.plist
```

项目本身不包含签名材料，避免泄露你的账号凭据。

## 本地文件与 NAS

- **Windows**：设置页点“扫描本地/NAS目录”，可以选本地磁盘路径，也可以选已映射的 NAS 网络盘（如 `Z:\music`）。
- **Android**：系统限制，目录选择会退化为多选音频文件。
- **iOS**：通过文件选择器手动选中歌曲或文件夹；沙盒不允许像桌面系统那样递归扫描任意目录。

## 歌词与封面

- 歌词：优先读取音乐文件旁的 `同名.lrc`；WebDAV 来源会尝试读取同目录下的 `.lrc`。
- 封面：优先读取音频内嵌封面；WebDAV 来源会尝试读取同目录的 `cover.jpg`。
- 标签读取基于 `audiotags`（lofty），支持 mp3/m4a/flac/ogg/wav 等常见格式。

## 均衡器与音效

- **Android**：使用 `just_audio` 的 `AndroidEqualizer`，提供频段滑杆和“低音增强 / 人声 / 摇滚 / 电子 / 高音增强”预设。
- **iOS / Windows**：系统没有可用的同款原生 EQ 接口，界面会说明限制，并提供音量与播放速度调节。
- “跳过静音”等能力只在 Android 上由原生播放器实现。

## 隐私与安全

- WebDAV 账号密码保存在应用本地的 `SharedPreferences` 中，未加密。请勿在公共设备上保存敏感密码。
- 本项目不会把你的账号密码上传到任何第三方服务器；WebDAV 请求直接从你的设备发往你配置的网关。

## 开发结构

```
lib/
  main.dart
  models/track.dart
  services/library_controller.dart
  services/player_controller.dart
  services/webdav_service.dart
  screens/
  utils/lrc_parser.dart
```

工作流会先用 `flutter create` 生成各平台原生脚手架，再把上面的 `lib/` 与 `pubspec.yaml` 复制进去编译，因此仓库不需要提交庞大的原生工程目录。
