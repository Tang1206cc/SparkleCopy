# SparkleCopy

[English](README.md) · [官网与下载](https://sparkleai.top/zh-Hans/products/sparklecopy/) · [Apache License 2.0](LICENSE)

SparkleCopy 是 **SparkleAI** 为 macOS 15 及以上系统开发的原生剪贴板工具。刚刚被覆盖的一段话、反复使用的回复、稍后要粘贴的图片，都可以从菜单栏或快捷键呼出。资料库保存在当前 Mac。

![SparkleCopy 中文主窗口。左侧按类型筛选历史记录，右侧预览选中的文字](docs/images/library-zh.webp)

## 第一次使用

1. 打开 SparkleCopy，点 **开始记录**。新资料库默认暂停记录。macOS 15.4 及以上系统需要在系统设置中允许 SparkleCopy 始终读取剪贴板，才能连续记录。
2. 到其他应用拷贝一段文字、一个链接、一张图片或一个文件。按 **⇧⌘V**，也可以从菜单栏打开 SparkleCopy。输入关键词查找内容或来源，或按类型筛选。
3. 拷贝需要的条目，回到目标应用按 **⌘V** 粘贴。在富文本上打开右键菜单，还可以选择拷贝为纯文本、去除换行或去除空格。

[官方产品页](https://sparkleai.top/zh-Hans/products/sparklecopy/)提供 Mac App Store 下载入口。官方商店版在中国大陆以外地区发行，商店上架版本可能与此处的源码版本不同。仓库源码的版本号和构建号见 [Info.plist](Resources/Info.plist)。

## 资料整理与取用

| 想做什么 | 操作方式 |
| --- | --- |
| 找回之前拷贝的内容 | 在历史记录中组合多个关键词，预览文字和图片后再拷贝。文件条目保存原文件的引用。 |
| 留下常用回复或附件 | 建立快捷用语、编辑标题，再按用途分组。收藏和快捷用语各自保存分组和顺序。 |
| 批量整理 | 拖动调整用语或收藏的顺序，用 Shift 连选后批量移动或删除。删除分组时，其中的条目会回到“未分组”。 |
| 在小窗口中取用 | 选择纵向或横向悬浮面板，两种布局分别记住位置。按 Esc 收起，也可设为拷贝后自动收起。 |
| 把资料带到另一台 Mac | 在设置中导出 JSON，在另一台 Mac 上导入。合并会保留已有条目和偏好，并补充新条目、分组与顺序。系统要求文件授权时，重新选择原文件即可。 |

![中文呼出面板。纵向浅色布局支持逐条预览，横向深色布局适合在紧凑空间中取用](docs/images/panels-zh.webp)

## 数据与权限

- **本机资料库。** 应用在沙盒内的 `Application Support/SparkleCopy/library.json` 保存资料。普通历史默认最多 200 条、保留 30 天。收藏和快捷用语独立保留。
- **敏感内容。** 带有保密、临时或自动生成标记的剪贴板条目会被跳过。来源应用可能没有标记敏感文字，拷贝这类内容前可以暂停记录。
- **文件与导出。** 文件引用通过安全作用域书签访问。导出的 JSON 可能包含可读文字、文件路径和图片数据，原始文件及其访问授权留在原处。请将导出文件保存在只有预期读者能访问的位置。
- **快捷键权限。** 普通组合键可直接使用。选用“双击 Command”或“双击 Option”时，应用需要“输入监控”权限才能在其他应用处于前台时识别修饰键连击。
- **网络。** 记录、搜索、拷贝均可离线使用。主动开始反馈验证时才会联网取题，提交时会发送填写的内容、手动选择的附件及自选环境信息。[隐私政策与产品条款](https://sparkleai.top/zh-Hans/legal/sparklecopy/)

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

在 Mac 上安装并选中完整 Xcode，在仓库根目录运行单元测试。此步骤无需额外下载 Swift 软件包或配置签名身份。

```sh
swift test
```

构建已签名的通用应用包需要有效的 **Apple Development** 签名身份。钥匙串里只有一个有效身份时，脚本会自动选择；有多个时，可通过 `SPARKLECOPY_SIGN_IDENTITY` 指定。开发构建已在 Xcode 27.1 验证。

```sh
zsh scripts/build-app-store.sh
output/SparkleCopy.app/Contents/MacOS/SparkleCopy --self-test
open output/SparkleCopy.app
```

如需使用示例资料只读预览，可将最后一行替换为 `output/SparkleCopy.app/Contents/MacOS/SparkleCopy --preview`。未签名编译和原生回归检查的命令见[贡献指南](CONTRIBUTING.md)。

## 许可证与反馈

仓库内的原创源码、文档及美术素材采用 [Apache License 2.0](LICENSE)，署名见 [NOTICE](NOTICE)。SparkleAI、SparkleCopy 的名称和标识适用许可证中的商标条款。

可复现的问题和功能建议可提交到 [GitHub Issues](https://github.com/Tang1206cc/SparkleCopy/issues)。涉及安全问题时，请按[安全报告说明](SECURITY.md)私下提交。
