# 从原版标题开始游戏

用 Godot 4 打开 `prototype/project.godot`，按 **F5** 运行项目。冷启动播放原版片头。点击跳过或等播放完毕，都会出现 **New Game、Load Game、Exit、Multi、Option**。片头使用本机繁中安装的 DATA，默认位置是项目的 `CROSS HERMIT/CROSS HERMIT/DATA`。安装在其他位置时可用 `CROSS_HERMIT_DATA` 指定 DATA 目录。

**New Game** 从「4月 第1週／歸來」开始。学校初始数据为四月第 0 周、教师 101、学生 3／4／9、总积分 0。第一周的章节分派使用这份新局状态。章标题后，第一段旁白为「就在這被稱為愛爾梅納斯的大地一角，」。鼠标左键、空格或 Enter 可推进对白。标题待机约 61 秒后再次播放片头，Exit 有原版确认框。Option 可调节和保存音乐、音效与语音音量。Multi 可输入名称、选择连接方式和返回，联网对战尚未接通。

首战前会先到职务室。点右下「回學級畫面」，接着翻页进入第一周学校。可以先点左上 **SAVE** 建立存档，再点「進行預定行程」并确认出击。战场上先选左侧头像，用右下小地图定位，再在战场上右击下达移动指令。战果页点「繼續」，看完班级成长后点右下「進行預定行程」。首次返校经职务室回到第二周学校，此时可在 SAVE 页另建一档。宽屏会在两侧留出黑边。[完整开局路线及画幅对照](original_player_flow.md)

**Load Game** 在空列表也能进入，此时 LOAD 置灰。选中已有记录再点 LOAD，或点「取消」回标题。列表按文件时间倒序排列，显示文件名、游戏日期与本地保存时间。重制版会查找以下位置。

| 存档 | 位置与读取方式 |
| --- | --- |
| 原版 v7 学校档 | 可复制到 `user://saves`。也可用环境变量 `CROSS_HERMIT_SAVEDATA` 指向自己的 SAVEDATA 目录，直接读取原档。读档会验证长度、版本、校验和与名单。 |
| 重制战后续档 | `user://original-school/*.chschool`。保留原档原路径，读取时核对原档摘要并重放战斗记录。 |
| 旧重制学级、学年进度 | 保留 `user://school_playground.json`、`user://school_year_trial.json` 及相应模组分槽。选择后进入这份进度已有的学校操作界面。仅有有效的 `.bak` 备份时也可恢复。 |

Windows 上 `user://` 通常对应 `%APPDATA%\Godot\app_userdata\Cross Hermit Remake`。开发试玩仍可在编辑器打开 `prototype/school_playground.tscn` 后按 F6 单独启动。

## 第二阶段验收

在 2 核、4 GiB 的隔离 Windows 客体运行 Godot 4.7.2，用默认主场景接收鼠标事件。原版采用第一阶段同一繁中安装的连续记录，另实机采集了 Option、Multi 名称页与连接选择页。从 Godot 的全屏 1024×768 帧缓冲读取 RGB，逐像素比较。每帧共 786,432 个像素。

| 画面 | 与原版不同的像素 |
| --- | ---: |
| 标题、空档取消后回标题、四月第一周章标题 | 各 0 |
| Multi 名称页、连接选择页 | 各 0 |
| 空档 LOAD、Option | 各 1，均为左上角，最大通道差 8 |
| CHAPTER003 首屏旁白 | 5,596，位于正文和翻页标记范围内 |

确认了原图点击区域、按下与释放、标题音乐和转场、满时重播与跳过返回。自动回归将标题时钟推进到待机边界，将片头推进到实际结束回调。原版实时等待已有第一阶段记录。资料库、学年试玩及演示用按钮可从独立开发场景进入。

从标题选择与第一阶段相同的首战后学校档，实际读取四月第二周、学生 3／4／9、总积分 16,533。点击学生后选中的是该档的学生 3，从学校进入 LOAD 后取消仍在第二周。另核对旧重制进度的恢复状态、备份和一份三场战斗的返校续档。Godot 图形客体 59 项、无窗口 45 项检查通过，既有 M5 结局与继承、M6 片头和声音回归通过。原版存档目录的 56 个文件与 OPTION.BIN 经摘要复核。客体测试目录已清理，虚拟机已关闭。

后续第三阶段负责连续剧情的分镜、人物、首战交接与返校学校操作。全程同输入以及宽屏右缘和底缘的最终验收安排在第四阶段。

## 复核

在仓库根目录运行 `python -m devtools.verify_original_player_frames`，可用原始帧和无损像素差异重建本轮各张重制画面并验证摘要。新证据位于 F 盘 `.venv-audit/native-worker/player-entry-20261202`，既有开局画面按第一阶段清单引用。相同画面直接引用原图，同内容差异只存一份。[图像与本地证据清单](../analysis/original-player-entry.json) · [原版基线](original_new_game_baseline.md)

复跑玩家操作时，先把 `APPDATA`（Linux 用 `XDG_DATA_HOME`）及 `CROSS_HERMIT_TEST_PROFILE` 设为同一空测试目录，再从仓库根目录执行以下命令。可选的 `CROSS_HERMIT_TEST_CHSCHOOL` 指向一份能找到其原档的战后续档。

```sh
godot --headless --path prototype --script ../devtools/verify_original_player_entry.gd -- <含-prebattle.sav-和-returned.sav-的绝对目录>
```
