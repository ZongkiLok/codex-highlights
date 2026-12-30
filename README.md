<p align="center"><img src="docs/icon.png" width="100" alt="Codex 阅读中心"></p>

# Codex 阅读中心 · Codex Highlights

[Mac 1.0.6 · DMG](https://github.com/ZongkiLok/codex-highlights/releases/tag/v1.0.6) · [Android 1.0.5 · APK](https://github.com/ZongkiLok/codex-highlights/releases/tag/v1.0.5) · [English](README.en.md) · [开发与测试](DEVELOPMENT.md)

在 Mac 上读 Codex 长对话和微信公众号文章，在 Android 上接着读。选中一句话，点颜色，写下自己的看法。下次点笔记卡片，就能回到那段原文。两端都跟随系统切换深浅色。

**Mac 1.0.6** 修复长对话能搜到标题却提示「本地会话暂不可用」的问题。阅读窗会合并同一对话的普通、压缩和归档分段，按时间排序并去重。读取 .zst 文件需要 zstandard，可运行 DMG 中的 Install Dependencies.command 安装。

**Google 登录处于测试阶段。** 官方发布的 APK 仅允许已加入 OAuth 测试名单的账号授权。任何人都可以离线阅读、添加文章、划线和导出。Mac 安装包适用于 Apple Silicon，使用临时签名，尚未经过 Apple 公证。

![Mac 深色阅读窗中的高亮和批注](docs/dark.png)

<details>
<summary>查看浅色阅读窗和 Android 书架</summary>

![Mac 浅色阅读窗](docs/light.png)
<img src="docs/android.png" width="280" alt="Android 深色书架"> <img src="docs/android-notes.png" width="280" alt="Android 浅色批注">

截图来自 Mac 阅读窗及 Android 模拟器，使用练习材料。

</details>

## 开始阅读

**Mac**　下载 DMG，退出旧版后把应用复制到个人「应用程序」目录。需要 macOS 15 或更新版本。首次使用公众号或云盘功能，先用磁盘映像里的 Install Dependencies.command 安装 Python 依赖。系统阻止运行时，可审核源码后按[开发说明](DEVELOPMENT.md)在本机编译。无需关闭系统安全保护。

- 点菜单栏的荧光笔打开阅读窗。「选择对话」里也会列出已同步的手机文章。「微信公众号」可以收藏公开文章，受访问限制的文章可能无法获取。
- 希望直接在 Codex 窗口选字时，从菜单栏打开辅助功能权限，只授权实际运行 Codex 的应用。原窗口提供选区颜色条，持久高亮、批注和侧栏在独立阅读窗显示。无需授权也能使用阅读窗。
- 可先在菜单栏选择 Obsidian 知识库。公众号文章保存在其「读书/微信公众号」目录。未选择时保存在应用数据目录下的 Articles。切换目录前请自行备份原文章。
- 源码目录执行 `./login.sh` 可在登录时启动个人应用程序目录中的阅读中心，`./login.sh off` 取消。

**Android**　需要 Android 9 或更新版本和新版 Android System WebView。打开书架，点「新增」输入标题与 Markdown 正文，或在未登录时从设置导入阅读库 ZIP。长按文字后点底部颜色或批注，点右上角「笔记」回看。离线书库和各 Google 账号的书库分开保存，登录不会自动上传离线书库。

## Google Drive 同步

1. 手机上选择 Google 账号并授权。需要 Google Play 服务。应用使用 drive.file 权限，自动创建或查找「Codex 阅读中心同步」。升级时会将由旧版创建的配对文件移入此目录，保留文件 ID。不要手动新建、改名或共享该文件夹。
2. Mac 使用 Google Drive 桌面版登录同一账号。点菜单栏「连接 Google Drive」，选择「我的云端硬盘」根目录，核对账号和上传范围后确认。旧用户沿用原配置。
3. 两端交换数据的目录里，ZIP 保存文章、对话和笔记快照，JSON 保存手机文章、划线、批注及删除记录。Mac 在原有「Codex 阅读中心」目录另存可直接阅读的 Markdown、图片和离线 ZIP。请保持这两处目录私密。

手机保存后会立即安排上传，前台每分钟检查更新，返回应用也会检查。Android 后台由系统调度，休眠或离线时可能延迟。手机可在 Mac 关闭期间读写云端已有内容、添加文章和批注。Mac 首次上传本机资料、生成完整 Markdown 和接收手机修改需要阅读中心运行及云盘完成同步。两端没有常驻中转服务器。

按单台 Mac 和一台 Android 设备设计。不同划线按 ID 合并，同一条以更新时间为准。请保持设备时间准确，避免多部手机同时写入。同步期间发现重复库、已共享文件或身份不符时，请保留原文件并检查账号。手机日志上限 32 MiB，其中新增文章合计最多 24 MiB，阅读库 ZIP 上限 512 MiB。

## 隐私与备份

- Mac 云盘同步默认关闭。启用会把本地全部主对话（包括可读取的历史归档和后续新增对话）、公众号文章、默认笔记库内容写入 Google Drive。可能包含同一系统用户下不同 Codex 账号的数据。程序只取用户与助手消息，过滤工具与系统记录，并尝试遮盖疑似凭据。自动过滤无法保证识别全部敏感信息。
- 文件为明文。仅在信任设备和账号时开启。两端均可暂停同步，暂停或退出不会清除云端文件。Mac 从本地会话文件只读获取内容，不修改 Codex 数据库。辅助功能用于选区联动，不记录全局键盘。
- Mac 笔记位于 `~/Library/Application Support/Codex Highlights/`。迁移前退出应用，备份整个目录和云盘文件。普通 Markdown 导出支持当前对话、筛选、收藏和批注等范围。手动追加 Obsidian 内容请写在 `<!-- /CH-v1 -->` 下方。手机卸载前确认在线同步已完成，并另存需要的离线资料。
- 如果消息被替换或原文有多个候选位置，应用会保留摘录供重新关联。仅在云端的 Codex 会话、部分分支和依赖客户端私有格式的历史内容可能无法直接打开。

本项目独立开发，与 OpenAI、Google 和微信无官方关联。原创代码和图标采用 [MIT](LICENSE)。[Marked](UI/Marked-LICENSE.md) 与 [DOMPurify](UI/LICENSE) 保留原许可。反馈问题时请用虚构材料复现，避免公开真实会话、账号或笔记。
