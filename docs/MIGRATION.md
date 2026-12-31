# Moving from the Mac App Store · 从商店版迁移

## English

1. In your current app, choose **Settings → Export Data**. Save the JSON file somewhere private. It may contain text, images and file paths. It excludes preferences, file access permissions and original files. Keep a separate Mac backup for a full recovery.
2. Quit SparkleCopy from its menu bar icon. Keep the old application in your backup. Do not delete its data container or use an uninstall cleaner.
3. Download the universal DMG from [GitHub Releases](https://github.com/Tang1206cc/SparkleCopy/releases/latest). Open it, drag SparkleCopy into Applications and replace the old copy. Eject the disk image and open the installed app. The first move is manual. Avoid running two copies.
4. macOS may ask again for access because the distribution signature changed. Check your library, favorites, snippets, settings, login item and shortcuts before resuming recording. If permission was denied, quit and review System Settings. If the library is missing or unreadable, keep the original data intact and confirm you opened the right app. After resolving access, import the JSON only if needed. Imports merge data. Re-select files if needed.
5. To recover, quit the app and restore the previous app and matching data from the same backup. Back up any newer entries first. Do not overwrite a library while the app is running.

Future GitHub updates are available in **Updates**. If checking fails, download a fresh DMG from the same Releases page. Never disable Gatekeeper to install an update. Report sensitive problems [privately](../SECURITY.md).

## 简体中文

1. 在旧版的「软件设置」中导出数据。JSON 文件可能包含文字、图片和文件路径，请妥善保管。偏好、文件访问权限和原始文件不在导出范围内。要完整恢复，请另存 Mac 备份。
2. 从菜单栏彻底退出 SparkleCopy，备份旧应用。不要删除原数据容器或使用卸载清理工具。
3. 从 [GitHub Releases](https://github.com/Tang1206cc/SparkleCopy/releases/latest) 下载通用 DMG。打开后将 SparkleCopy 拖入「应用程序」替换旧版，推出磁盘映像，从「应用程序」打开新版。首次换版需要手动操作，避免运行多个副本。
4. 由于发行签名变化，macOS 可能重新询问权限。恢复记录前核对资料库、收藏、快捷用语、设置、登录项及快捷键。如拒绝了授权，请退出并查看系统设置。遇到空库或无法读取时，请保留原数据，先确认打开的是正确副本。排除访问问题后，仅在需要时合并导入 JSON，必要时重新选择文件授权。
5. 若需恢复，先备份换版后新增的内容，退出应用，再从同一份备份恢复旧应用与对应数据。请勿在应用运行时覆盖资料库。

此后可在「版本管理」中检查更新。网络不通时，可从同一发布页重新获取 DMG。请勿关闭系统安全检查。涉及隐私或安全的问题请[私下报告](../SECURITY.md)。
