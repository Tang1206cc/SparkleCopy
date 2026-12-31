# SparkleCopy

[English](README.md) · [下载最新版本](https://github.com/Tang1206cc/SparkleCopy/releases/latest) · [Apache License 2.0](LICENSE)

SparkleCopy 是 **SparkleAI** 为 macOS 15 及以上系统开发的原生剪贴板工具。刚刚被覆盖的一段话、反复使用的回复、稍后要粘贴的图片，都可以从菜单栏或快捷键呼出。资料库保存在当前 Mac。

![SparkleCopy 主窗口。左侧切换资料库，顶部筛选类型，右侧预览例会笔记](docs/images/library-zh.webp)

## 第一次使用

1. 打开 SparkleCopy，点 **开始记录**。新资料库默认暂停记录。macOS 15.4 及以上系统需要在系统设置中允许 SparkleCopy 始终读取剪贴板，才能连续记录。
2. 到其他应用拷贝一段文字、一个链接、一张图片或一个文件。按 **⇧⌘V**，也可以从菜单栏打开 SparkleCopy。输入关键词查找内容或来源，或按类型筛选。
3. 拷贝需要的条目，回到目标应用按 **⌘V** 粘贴。在富文本上打开右键菜单，还可以选择拷贝为纯文本、去除换行或去除空格。

**安装**　从 [GitHub Releases](https://github.com/Tang1206cc/SparkleCopy/releases/latest) 下载通用版 DMG，打开后将 SparkleCopy 拖入「应用程序」。正式版经 Developer ID 签名和 Apple 公证，支持 Apple 芯片与 Intel。原 Mac App Store 用户请先阅读[换版指南](docs/MIGRATION.md)。

## 资料整理与取用

| 想做什么 | 操作方式 |
| --- | --- |
| 找回之前拷贝的内容 | 在历史记录中组合多个关键词，预览文字和图片后再拷贝。文件条目保存原文件的引用。 |
| 留下常用回复或附件 | 建立快捷用语、编辑标题，再按用途分组。收藏和快捷用语各自保存分组和顺序。 |
| 批量整理 | 拖动调整用语或收藏的顺序，用 Shift 连选后批量移动或删除。删除分组时，其中的条目会回到“未分组”。 |
| 在小窗口中取用 | 选择纵向或横向悬浮面板，两种布局分别记住位置。按 Esc 收起，也可设为拷贝后自动收起。 |
| 把资料带到另一台 Mac | 在设置中导出 JSON，在另一台 Mac 上导入。合并会保留已有条目和偏好，并补充新条目、分组与顺序。系统要求文件授权时，重新选择原文件即可。 |

两种面板都能用 ↑ 和 ↓ 选择条目，横向卡片获得焦点后还可以用 ← 和 → 切换。按回车键拷贝所选条目。

![中文呼出面板。纵向浅色布局支持逐条预览，横向深色布局适合在紧凑空间中取用](docs/images/panels-zh.webp)

## 数据与权限

**记录方式**　从 1.4.0 起，开始或恢复记录后，SparkleCopy 会等待下一次拷贝。仍在使用 1.3.0 时，恢复前请先用普通文字替换剪贴板里的敏感内容。应用定期检查剪贴板，快速连续拷贝时可能只记录最后一条。如遇写入失败，请先核对记录状态。

**导入资料库**　导入前可查看新增、重复、冲突条目，以及下次清理的预计数量。遇到冲突，默认保留本机版本，也可以同时保留两份。导入后，请在新增历史前收藏希望保留的旧条目。从应用内拷贝不会延长保留期。

- **本机资料库。** 应用在沙盒内的 `Application Support/SparkleCopy/library.json` 保存资料。普通历史默认最多 200 条、保留 30 天。收藏和快捷用语独立保留。
- **敏感内容。** 带有保密、临时或自动生成标记的剪贴板条目会被跳过。来源应用可能没有标记敏感文字，拷贝这类内容前可以暂停记录。
- **文件与导出。** 文件引用通过安全作用域书签访问。导出的 JSON 可能包含可读文字、文件路径和图片数据，原始文件及其访问授权留在原处。请将导出文件保存在只有预期读者能访问的位置。
- **快捷键权限。** 普通组合键可直接使用。选用“双击 Command”或“双击 Option”时，应用需要“输入监控”权限才能在其他应用处于前台时识别修饰键连击。
- **网络与更新。** 记录、搜索和拷贝均可离线使用。「版本管理」默认启动时通过 Sparkle 向 GitHub 检查更新，可关闭或手动检查。下载与安装由你决定。更新请求不会发送剪贴板和资料库内容。隐私政策、服务条款和许可证可在主窗口底部离线阅读。

界面跟随系统明暗外观，支持包括简体中文、繁体中文、英语在内的 12 种语言。

## 技术架构

| 组件 | 职责 |
| --- | --- |
| [CopyCore](Sources/CopyCore) | 定义条目、用语与收藏的独立分组、搜索、保留规则及归档合并。资料库存储使用跨进程文件锁，写入前校验快照，再原子替换 JSON 文件。 |
| [SparkleCopy](Sources/SparkleCopy) | SwiftUI 绘制资料库和设置界面，AppKit 管理菜单栏、浮动窗口与系统剪贴板，应用模型协调捕获与串行存储。 |
| [Resources](Resources) | 应用标识与版本号、沙盒权限、隐私清单和应用图标。 |
| [CopyCoreTests](Tests/CopyCoreTests) | 覆盖持久化、旧资料兼容、分组操作、归档传输、面板位置及失败路径。 |

Swift Package Manager 用于构建可执行程序和运行单元测试，共享的 Xcode 工程负责打包沙盒应用。两者使用 Apple SDK 及 macOS 自带的 libxml2。[依赖与素材来源](docs/DEPENDENCIES.md)

## 从源码构建

安装完整 Xcode 并选为当前开发者目录。SwiftPM 首次运行会下载锁定的 Sparkle 依赖。测试不需要签名，开发应用包需要有效的 Apple Development 签名身份。若有多个身份，请设置 SPARKLECOPY_SIGN_IDENTITY 为选定证书的 SHA-1。

```sh
swift test
python3 -B scripts/build.py output/dev
output/dev/SparkleCopy.app/Contents/MacOS/SparkleCopy --self-test
open output/dev/SparkleCopy.app --args --preview
```

请选择未使用的输出目录。开发版和预览版不会连接正式更新源。参阅[贡献指南](CONTRIBUTING.md)和[发版流程](docs/RELEASING.md)。

## 许可证与支持

仓库内的原创源码、文档及美术素材采用 [Apache License 2.0](LICENSE)，署名见 [NOTICE](NOTICE)。SparkleAI、SparkleCopy 的名称和标识适用许可证中的商标条款。

可复现的问题和功能建议可提交到 [GitHub Issues](https://github.com/Tang1206cc/SparkleCopy/issues)。涉及安全问题时，请按[安全报告说明](SECURITY.md)私下提交。
