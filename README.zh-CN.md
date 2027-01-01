<p align="center">
  <img src="docs/images/app-icon.png" width="88" height="88" alt="">
</p>
<h1 align="center">SparkleCopy</h1>
<p align="center">
  <strong>SparkleAI</strong> 开发的 Mac 原生剪贴板工具。<br>
  用键盘找回刚才拷贝的内容，随时取用常用回复。
</p>
<p align="center">
  <strong><a href="https://github.com/Tang1206cc/SparkleCopy/releases/latest">下载 macOS 版</a></strong> ·
  <a href="README.md">English</a> ·
  <a href="https://github.com/Tang1206cc/SparkleCopy/issues">问题与建议</a>
</p>

![SparkleCopy 主窗口，左侧切换资料库，顶部筛选类型，右侧预览例会笔记](docs/images/library-zh.webp)

## 安装与更新

**macOS 15 及以上 · 支持 Apple 芯片与 Intel**

正式版经 Developer ID 签名和 Apple 公证。

- **首次安装**　从[最新发布页](https://github.com/Tang1206cc/SparkleCopy/releases/latest)下载 **DMG**，打开后将 SparkleCopy 拖入「应用程序」。推出磁盘映像，再从「应用程序」启动。ZIP 供应用内更新使用。
- **已安装 GitHub 版**　打开「版本管理」→「检查更新」，由你决定何时下载和安装。
- **从 Mac App Store 版迁移**　替换旧版前，请先阅读[换版指南](docs/MIGRATION.md)。

## 第一次使用

1. 新资料库默认暂停记录。点击「开始记录」，再到其他应用拷贝一段文字。macOS 15.4 及以上系统需要在系统设置中允许 SparkleCopy 访问剪贴板，才能持续记录。
2. 按 **⇧⌘V** 或从菜单栏呼出快捷面板。可按内容、来源应用或分组搜索，也能组合关键词、按类型筛选。
3. 选中条目，按回车键拷贝，回到目标应用按 **⌘V** 粘贴。右键点按文字条目，还能选择拷贝为纯文本、去除换行或去除空格。

两种面板都能用 **↑ ↓** 选择条目。横向卡片获得焦点后，还可以用 **← →** 切换。按 **Esc** 收起面板。两种布局各自记住位置。

![浅色纵向面板显示剪贴板历史，深色横向面板显示快捷用语](docs/images/panels-zh.webp)

## 整理常用内容

- **收藏**　普通历史默认最多 200 条、保留 30 天。从应用内再次拷贝不会延长保留期。想长期保留的条目可以加入收藏。
- **快捷用语**　给常用回复、链接或文件引用起个方便查找的标题。快捷用语和收藏都支持独立分组与排序。
- **批量整理**　按住 Shift 连选条目，再批量移动或删除。拖动可调整快捷用语或收藏的顺序。删除分组后，其中的条目会回到「未分组」。

界面跟随系统明暗外观，支持简体中文、繁体中文、英语等 12 种语言。

## 隐私与数据

资料库保存在本机沙盒中，记录、搜索和拷贝均可离线使用。应用默认在启动时通过 Sparkle 向 GitHub 检查更新，可在「版本管理」关闭。更新请求不会发送剪贴板或资料库内容。主窗口底部可离线阅读隐私政策、服务条款与许可证。

<details>
<summary><strong>怎样避免记录敏感内容？</strong></summary>

从 1.4.0 起，开始或恢复记录后，应用会等待下一次拷贝。若仍在使用 1.3.0，恢复前请先用普通文字替换剪贴板里的敏感内容。应用会跳过带有保密、临时或自动生成标记的条目。部分应用不会标记敏感文字，建议在拷贝前暂停记录。

应用定期检查剪贴板，快速连续拷贝时可能只记录最后一条。如遇写入失败，请核对记录状态。

</details>

<details>
<summary><strong>什么时候需要「输入监控」权限？</strong></summary>

默认快捷键 **⇧⌘V** 无需输入监控权限。选用「双击 Command」或「双击 Option」时，应用需要该权限才能在其他应用处于前台时识别连击。如果只在 SparkleCopy 内有效，请检查系统设置中的输入监控授权，并确认打开的是「应用程序」里的副本。

</details>

<details>
<summary><strong>如何导出资料或换一台 Mac？</strong></summary>

在设置中导出 JSON 并妥善保管。导出文件可能包含可读文字、图片和文件路径。文件条目保存的是引用，原文件、访问授权与偏好设置不随 JSON 迁移。在另一台 Mac 上可能需要重新选择原文件。

导入前可查看新增、重复、冲突条目和预计清理数量。遇到冲突时，默认保留本机版本，也可以同时保留两份。下次记录时会执行保留规则，请先收藏想长期保留的旧条目。

</details>

## 从源码构建

安装完整 Xcode 并选为当前开发者目录，运行 `swift test`。SwiftPM 会下载锁定版本的 Sparkle 依赖。测试无需签名证书。无签名构建与原生回归检查见[贡献指南](CONTRIBUTING.md)。

<details>
<summary><strong>开发签名构建与项目结构</strong></summary>

请选择未使用的输出目录，并准备有效的 Apple Development 签名身份。若有多个身份，将 `SPARKLECOPY_SIGN_IDENTITY` 设为选定证书的 SHA-1。

```sh
python3 -B scripts/build.py output/dev
output/dev/SparkleCopy.app/Contents/MacOS/SparkleCopy --self-test
open -n output/dev/SparkleCopy.app --args --preview
```

预览使用内存中的示例资料库。开发版和预览版不会启动正式更新。

- [CopyCore](Sources/CopyCore) 负责搜索、历史保留、归档合并及带跨进程锁的原子写入。参阅[核心测试](Tests/CopyCoreTests)。
- [SparkleCopy](Sources/SparkleCopy) 通过 SwiftUI 绘制界面，AppKit 管理窗口、菜单栏与剪贴板。[Resources](Resources) 包含应用信息、沙盒权限、隐私清单和图标。
- [依赖与素材来源](docs/DEPENDENCIES.md) · [发版流程](docs/RELEASING.md)

</details>

## 支持与许可

在[公开提交问题或建议](https://github.com/Tang1206cc/SparkleCopy/issues/new/choose)时，请使用虚构的示例资料。安全或隐私问题请[私下报告](SECURITY.md)。

原创源码、文档和美术素材采用 [Apache License 2.0](LICENSE)，署名见 [NOTICE](NOTICE)。SparkleAI 与 SparkleCopy 的名称和标识适用许可证中的商标条款。
