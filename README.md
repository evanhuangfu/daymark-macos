# Daymark · 今日进度

**每天先做好三件事，再看离阶段目标还有多远。** 两张可以独立拖动的 Mac 桌面卡片，直接勾选事项、更新数字。无需注册，也不连接云端。

<p align="center"><img src="docs/preview.png" width="344" alt="示例：今天已完成三件事中的一件，本季度已写 18 篇，目标 30 篇，完成 60%"></p>

## 安装

需要 macOS 14 或更高版本和 Xcode 命令行工具。已在 Apple 芯片的 Mac 上测试，界面语言为简体中文。没有第三方依赖。

首次使用开发工具，可以在终端执行 `xcode-select --install`。安装完成后运行以下命令。

```sh
git clone https://github.com/evanhuangfu/daymark-macos.git
cd daymark-macos
./build.sh
open ".build/今日进度.app"
```

也可以从 GitHub 下载源码 ZIP，解压后在项目目录执行最后两行命令。若要长期使用，退出应用后，将 `.build` 里的「今日进度.app」拖到「应用程序」再打开。用 `open .build` 可以在访达中找到它。

## 日常使用

| 想做什么 | 操作 |
| --- | --- |
| 设置每日清单 | 点铅笔，填写 1 至 6 件事，可调整顺序。默认显示三件。 |
| 勾选或撤销 | 点整行。当地时间零点清空勾选，保留名称、顺序和阶段进度。 |
| 设置阶段目标 | 填入名称、已完成量和目标值，单位可留空。目标值和每次增减量都要大于零。 |
| 更新进度 | 点 ＋ 或 −，也可以点数字直接输入。超过目标后，百分比继续增长，进度条保持满格。 |
| 自由组合 | 拖动标题栏移动卡片。右键可添加目标、隐藏卡片、切换排列和配色。 |
| 找回卡片 | 点菜单栏的清单图标，选择「显示卡片」或「重新排列」。 |
| 开机后自动显示 | 在菜单里勾选「登录时打开」。 |

应用运行在桌面层，从菜单栏管理。普通窗口和台前调度的缩略图可能挡住卡片。可将卡片拖离屏幕边缘，或从菜单栏选择「临时置顶 6 秒」。

## 数据与卸载

清单、目标和卡片位置都保存在本机的 `~/Library/Application Support/com.evvn.Daymark/`。当前数据为 `board.json`，上次保存的副本为 `previous.json`。应用读取桌面窗口的边界来避开系统组件，不录制屏幕。

备份时先退出应用，再复制整个目录。卸载时取消「登录时打开」、退出并移除应用。数据目录会保留。

## 开发与测试

Swift、AppKit 和 SwiftUI。运行 `./build.sh test` 会使用独立数据目录，检查日期切换、数字计算、卡片布局、编辑和重启恢复，随后构建应用。请在已登录的 Mac 图形桌面执行，测试过程中会短暂打开示例窗口。测试截图和数据位于 `.build/test.*`。

## English

Daymark puts a daily checklist and numeric goals on your Mac desktop. Check off tasks, drag each card by its header, and click a number to update progress. Checkmarks reset at local midnight. Goals carry over. All data stays on your Mac.

Requires macOS 14 or later and Xcode Command Line Tools. The interface is in Simplified Chinese. Run `./build.sh` from the repository root and open `.build/今日进度.app`. Use the checklist icon in the menu bar to manage the cards or quit.

## License

[MIT](LICENSE)
