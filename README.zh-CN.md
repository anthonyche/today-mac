<p align="center"><img src="docs/icon.png" width="84" alt=""></p>
<h1 align="center">Today</h1>
<p align="center"><strong>Clarity without distraction.</strong></p>
<p align="center"><a href="https://github.com/anthonyche/today-mac/releases/latest">下载 Mac 版</a> · <a href="README.md">English</a></p>

我想安排好今天要做的事，不想把每个小时都排满。

> 按下 <kbd>⌥ 空格</kbd><br>
> ☐ 给小乔打电话 · 14:00<br>
> ☐ 写完初稿

<p align="center"><img src="docs/demo.gif" width="640" alt="写下一件事，调整顺序，留下下次从哪里继续的备注，再把它带到明天。"></p>

## 明天从哪里接着做？

把想先做的事拖到最上面。初稿写到一半，该打电话了。选中任务，按 **⌘R** 给自己留一句话。

> **写完初稿**<br>
> ↳ 从北线的照片开始，前两段已经写完了。

按 **⌘Return** 保存，再按 **⌘→** 把任务移到明天。下次打开，备注就在任务标题下面。完成后打个勾，这件事就会出现在 **Last 7 days** 里。写周报时，可以直接复制或保存最近七天的完成清单。

上次没做完的事，可以带到今天、放到不定日期的 **Later**，也可以选 **Dismiss**，留在过去那天并标记为搁置。偏好设置里可以开启自动顺延。

## 安装

适用于 macOS 13 及以上的 Apple 芯片和 Intel Mac。解压[最新版本](https://github.com/anthonyche/today-mac/releases/latest)，把 **Today.app** 拖进「应用程序」，打开一次。菜单栏里会出现日出图标。应用界面为英文，可直接输入中文。

在任何窗口按 **⌥ 空格**，输入 `给小乔打电话 14:00`，回车。下一行输入 `写完初稿`，再按回车。按 **Esc** 回到原来的窗口。

发布包采用本地临时签名，尚未经过 Apple 公证，macOS 可能阻止首次打开。已安装 Apple Command Line Tools 和 Swift 5.9 或更高版本的用户，也可以在项目目录中运行 `make install`，本地编译并启动应用。

按 **⌘,** 打开偏好设置。开启 **Open at Login** 后，登录 Mac 时会自动启动 Today。若 macOS 要求确认，点 **Login Items…** 打开系统设置。开启 **Show in Dock** 后，程序坞和 ⌘Tab 切换列表里会显示 Today 图标。两项默认都关闭，菜单栏日出图标和全局快捷键始终可用。

升级时，先右键菜单栏日出图标，选择 **Quit Today**，再替换应用。清单保存在独立的文件夹里。

## 输入示例

| 输入 | 结果 |
| --- | --- |
| `读完第三章` | 加到正在看的那一天 |
| `去图书馆 明天 10:00` | 明天，附上 10:00 标签 |
| `Call Jo next Friday 3pm` | 下一个星期五，15:00 |
| `去海边 2027-05-01` | 指定日期 |
| `试试另一条路线 以后` | 收到 Later |
| `\读书 明天` | 原样保留「读书 明天」 |

提示词与标题之间留空格。支持今天、明天、后天、以后、英文日期提示和 24 小时制。时间仅作标记，不会发通知。

## 常用快捷键

| 按键 | 用途 |
| --- | --- |
| ⌥ 空格 | 全局唤出或隐藏。冲突时可在偏好设置里换键 |
| ⌘N、回车 | 输入、添加 |
| ↑ ↓、空格 | 选中、完成或重新打开 |
| ⌘↑ ↓ | 调整顺序 |
| ⌘E、⌘R、⌘Return | 编辑、写备注、保存 |
| ⌘→、⌘←、⌘L | 下一天、今天、稍后 |
| ⌘⌫、⌘Z | 删除、撤销列表操作 |
| ⌘F、⌘, | 搜索、偏好设置 |

双击可编辑，右键有更多操作。右键菜单栏图标可打开本地文件夹。

## 数据留在本机

每天的清单保存在 `~/Library/Application Support/Today/` 中，文件名为 `YYYY-MM-DD.md`。未定日期的任务在 `Later.md` 里。它们是普通的 UTF-8 文本，能读到文件的人也能看到内容。直接复制文件夹即可备份。

可以用文本编辑器按[清单格式](README.md#your-files)修改。切回应用时重新打开窗口或点 **Reload**。应用会检查外部修改，遇到不支持的格式会提示检查原文件。

`make test` 运行测试，`make app` 构建通用安装包，`make demo` 用独立示例数据重新生成演示动图。

[MIT 许可证](LICENSE)
