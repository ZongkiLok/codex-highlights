<p align="center"><img src="docs/icon.png" width="112" alt="Codex Highlights"></p>

# Codex Highlights · 划线与阅读笔记

[English](README.en.md) · [安装](#安装) · [数据与权限](#数据与权限) · [开发与测试](DEVELOPMENT.md)

读到一句想留下来的回答，在 Mac 的 Codex 对话里选中它，点一下颜色。打开阅读窗，你可以在原句旁写下自己的想法，几天后再从笔记跳回那一段。

Codex Highlights 是独立开发的 macOS 菜单栏应用。**Codex 原窗口负责选字和弹出五色条，持久高亮、批注和右侧笔记面板位于独立阅读窗。** 不需要额外的模型 API、云服务或订阅。项目与 OpenAI 无官方关联。

![阅读练习中选中文字后出现的工具栏、彩色划线和侧栏笔记](docs/reader.png)

## 从划线到笔记

- **阅读**　用五种颜色和下划线标记文字。颜色名称可以自己改，也可以开启选字即标记的快速模式。
- **批注**　原句和个人思考分开保存。支持 Markdown、标签、收藏，以及按项目、日期和颜色筛选。
- **回到上下文**　点击卡片定位原句。遇到重复文字时，结合消息标识、前后文和位置核对。找不到可靠匹配时会保留摘录，允许手动重新关联。
- **带到 Obsidian**　可以只导出几条勾选的笔记，也可以把所有划线按项目和对话整理成 Markdown，附带索引和原对话链接。

例如，读一篇理论解释时，可以用蓝色标记概念、紫色标记疑问。下次写作时，筛选紫色和「有批注」，就能从上次没想清楚的地方继续读。

<details>
<summary>深色模式 · 重启后恢复的练习笔记</summary>

![深色阅读窗中的原文高亮与个人批注](docs/dark.png)

</details>

## 安装

需要 macOS 15 或更高版本、Swift 编译器和 macOS SDK。首次构建可运行 `xcode-select --install` 安装 Apple 命令行工具。开发机为 Apple Silicon、macOS 27.3，尚未覆盖全部系统版本。

```sh
git clone https://github.com/ZongkiLok/codex-highlights.git
cd codex-highlights
./build.sh
open "$HOME/Applications/Codex Highlights.app"
```

从源码本机构建并临时签名，无需安装 Node.js。若目标路径已有应用，构建脚本会停止。更新前先备份笔记、退出应用，把旧版移到其他位置，再重新构建。

1. 先点「试用练习页」，拖选一句话，点颜色或铅笔。练习记录也会保存，试完可以删除。
2. 点「选择对话」打开已保存在本机的对话。在阅读窗点「定位」回到原句，点「打开 Codex」返回官方对话。
3. 要在 Codex 原窗口直接选字，点菜单栏荧光笔 →「辅助功能权限」。按系统提示授权，若系统允许指定目标，只选实际运行 Codex 的应用。部分版本在 Finder 中显示为 ChatGPT.app。
4. 需要登录时静默启动，可运行 `./login.sh`。运行 `./login.sh off` 取消。也可以把应用拖到程序坞。

## 导出与备份

「导出」菜单可选当前对话、所有对话、筛选结果、勾选记录、收藏、批注或项目。普通导出生成带内容摘要的 Markdown 快照。

选择「选择 Obsidian 知识库」时，请指定包含 `.obsidian` 的根目录。每次手动确认后，程序将当前笔记库的全部记录写入 `Codex划线笔记/` 或带库名的对应目录。**请把自己补写的内容放在 `<!-- /CH-v1 -->` 下方。** 程序检测到上方生成区被手动修改时会停止更新该文件。不同文件分别写入，旧导出不会自动清理。

| 本地目录 | 内容 |
| --- | --- |
| `~/Library/Application Support/Codex Highlights/` | 默认笔记库 `notes-v1.json`、设置 |
| `Exports/` 与 `Backups/` | Markdown 快照和手动备份 |
| `Libraries/` | 其他手动创建的笔记库 |

在「设置」中备份或恢复。迁移前退出应用，复制整个数据目录。卸载时取消登录启动、退出应用、撤销辅助功能权限，再移除应用。数据目录独立保留。

## 数据与权限

- 应用按需读取 `~/.codex/session_index.jsonl` 和 `~/.codex/sessions/` 中选定对话的本地记录，不改写 Codex 聊天历史。笔记库保存摘录、短上下文、定位信息、批注和设置。
- 辅助功能仅用于原窗口联动。应用在 Codex 前台响应鼠标松开，不记录全局键盘输入。可从菜单栏暂停联动。
- 笔记、导出和备份均为本地明文。将 Markdown 写入云盘目录后，云盘可能同步这些文件。应用不会自动上传笔记。
- 切换 Codex 账号时请手动切换笔记库。同一 macOS 用户的本地索引可能包含不同账号的标题。笔记库名称不能替代系统用户隔离。

## 已知限制

依赖本地会话文件格式与 macOS 辅助功能。仅存在于云端的会话、归档和某些分支可能无法读取。原窗口选择必须能唯一匹配，重复句或换行差异可在阅读窗重新选择。流式回答结束后点「刷新」。项目按工作目录推断。阅读窗会重新排版 Markdown，复杂表格、工具卡片和代码格式可能与官方窗口不同。

欢迎[提交问题](https://github.com/ZongkiLok/codex-highlights/issues)。请附系统版本、客户端版本和可复现的虚构例句，避免上传会话日志或私人笔记。

## 许可

原创代码和图标采用 [MIT](LICENSE)。随附的 [Marked](UI/Marked-LICENSE.md) 和 [DOMPurify](UI/LICENSE) 保留各自的许可，详见[开发说明](DEVELOPMENT.md)。
