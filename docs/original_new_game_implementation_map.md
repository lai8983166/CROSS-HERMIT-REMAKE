# 原版开局与 Godot 实现对照

本表以提交 `80fb53d4b64749563c9047f73341c2f64db9647f` 为重制起点，记录第一阶段开始时可复用的依据和需要实测的问题。隔离客体的 guest-v5 从标题进入剧情，经过**首战前**的职务室和四月第 1 周学校，从该校出击进入冒险 1（T0001 / MAP01）。该次玩家选择退却，后继为标题。本轮已补齐三人新局正常完成首战、返校和存档的连续记录。下表的待测项对应取证前的状态。[本轮实测](original_new_game_baseline.md) · [原版交接说明](terminal_school_handoff.md) · [客体独立核验](../analysis/terminal-school-proof-guest-v5-r2-20261109.json)

## 从启动到第一场冒险

| 节点 | 已有原版依据 | Godot 可复用处与缺口 |
| --- | --- | --- |
| 启动、片头、标题 | 原启动线程自然运行到计数 16204 后退出，标题成为唯一注册任务。另有隔离客体观测标题待机触发片头，再回标题。原演出与标题循环有各自的时钟。空档、默认配置下首个可操作画面和实际跳过时机应按本次同条件记录。[启动观测](terminal_startup_handoff.md) · [片头客体对照](m6_original_media.md) | `project.godot` 的主场景是 `school_playground.tscn`。它先搭建试玩工具栏，在 `_ready()` 初始化四月第 4 周课程案例并尝试自动读档，延后调用 `_play_startup()`。演出自然结束或跳过时对话框隐藏，玩家得到学校面板。**首个已能定位的分歧是片头结束后的可操作画面**。原片头时间轴、原资产读取和音频可复用，播放结束的调用方需改为玩家标题流程。[默认配置](../prototype/project.godot) · [学校入口](../prototype/ui/school_playground.gd) · [电影播放器](../prototype/ui/school_cinema.gd) |
| 标题选择与读档 | 原菜单初始化 `0x45EBF0` 加载 `DATA/TACTICS/TITLE.BIN`。选择器以逻辑坐标和左键释放边沿确认，严格开区间。新游戏中心 (318,508)，读档 (318,540)。读档走事件 13，按 `*.sav` 枚举；第一个槽行中心 (500,196)，确认区 (320,626,141,31) 用按下边沿。空槽时的画面、按钮反馈、取消后焦点及演出跳过后的首次输入需原版实测。[原加载代码](../analysis/decomp_modules/titletask/45ebf0.c) · [菜单与读档的原指令合同](../devtools/terminal_menu_transition_contract.py) | 现有「原档出击」以文件选择器读取指定 `.sav` 或 `.chschool` 并尝试出击或展示返校记录。标题要有自己的槽位枚举、选择与取消流程。现有 1024 × 768 逻辑画幅和等比例缩放可沿用，命中与宽屏边缘仍需逐屏核对。[学校文件入口](../prototype/ui/school_playground.gd) · [v7 档头与字段校验](../prototype/sim/school_ybc_save.gd) |
| 新局创建、开场 ADV | `0x49E930` 初始化内部日期 4/0、教师 101、学生 3/4/9、总点数 0。新局生产者换周，加载调度脚本 CH001。guest-v5 的程序区匹配到 CH001、CHAPTER003/004/005，开场共实录 178 次确认，进入职务室。[原初始化](new_game_school_origin.md) · [程序匹配及输入记录](../analysis/terminal-school-proof-guest-v5-r2-20261109.json) | `school_cycle_origin.bin` 保存原初始化产生的学校字节与 45 份学生记录，可作为空白新局来源。章节播放器能执行剧情、选择和状态变化；现有周目会话在毕业档上执行继承变换后才进入 003，玩家新局须直接从初始数据进入首周。章节选择窗口和 `initialize_course_example()` 分别要求手选章节和指定四月第 4 周。[空白来源生成器](../devtools/export_m5_school_origin.py) · [YBC 播放器](../prototype/sim/school_ybc_player.gd) · [周目会话](../prototype/sim/school_cycle_session.gd) · [试玩日期来源](../prototype/sim/new_game_school_session.gd) |
| 职务室、初次入校、出发 | 原职务室退出 (917,741) 使用按下边沿。客体之后实录 141 次确认，程序区匹配 CH002、CHAPTER006；4/1 当前强制任务 1，班内为 101 及 3/4/9。学校出发 (374,57)、确认 (456,404) 后进入真实战场。三个位置均为原逻辑坐标。[客体交接及输入边沿](terminal_school_handoff.md) | 周目会话已有 `workroom → entry → school`、006 和首周任务登记；现有周目对话框只显示「前往学校」「出击」等简化按钮。可复用学校数据与出击准备，需按首次游戏的当前名册、原画面和命中位置接通。[学校会话](../prototype/sim/school_cycle_session.gd) · [现有周目界面](../prototype/ui/school_cycle_dialog.gd) |
| 冒险 1 开场及战斗 | 同一客体在 T0001 开场实录 25 次确认，再按通知、申请退却、确认退却，观测到战斗线程退出并出现标题。MAP80 是固定角色的独立教学；冒险 5 属于 4/5。两者的任务号与本条原版出击不同。[原版首战记录](../analysis/terminal-school-proof-guest-v5-r2-20261109.json) · [地形与任务编号](m3_battle_map_coverage.md) | `school_sortie_session` 接收当前场次的师生名单并分派 MAP01。已有 `school_one_battle`、T0001 对白、波次与终局逻辑。现有 MAP01 重放用四月全员外部存档，35 名在籍学生、20 人出击，执行 769 条指令，评级 2、经验 +16659。这个数字只适用于该档。当前三人开局需从正常出击操作完成战斗并比较实际结果。[MAP01 模型](../prototype/sim/school_one_battle.gd) · [原档战场回放](../devtools/replay_m3_adventure01.gd) · [该档成绩](../analysis/m3-native-april-return.json) |
| 战果、战后剧情及首次返校 | 另一份原机记录从上述全员档出击，得到 PERFECT、经验 +17960，经班级成长和返校剧情，在学校写档再读取，确认 4/2、任务 2、在籍 35 人。该次输入和重制的 769 条指令各自独立。一周目三人正常结算后的画面、名单与首次操作仍待连续对照。[全员档原机返校检查点](m3_adventure44.md#原版首战返校检查点) · [原例程同战果核验](m3_native_april_return.md) | 学校的 `NativeCampaign.finish()` 检查本次出击队伍及指令后调用 `Return.settle()`，生成返校数据。四月入口展示「返校记录」并允许下次出击。需要依原版真实战果确认、剧情、日期、名册与旗标接续到学校，记录执行具体操作前后的变化。保留真实战术指令作为结算输入。[当前战果与续档](../prototype/sim/school_native_campaign.gd) · [结算和换周](../prototype/sim/school_native_return.gd) |

## 首个存档位置与兼容入口

已有隔离客体在**第五周目**四月第 1 周、首战前学校成功写入新槽并读回。原记录的保存输入为 (132,17) → (293,257)，读取为 (39,17) → (370,195) → (388,639)。它提供优先核对的位置；一周目还需从空档观察更早的标题、ADV 与职务室是否开放保存，并在首个实际允许的位置验证新建、退出、从标题读取及下一步操作。[M5 客体输入与原档摘要](../analysis/m5-original-live.json)

| 现有存档 | 读取入口与边界 |
| --- | --- |
| `user://school_playground.json` 等旧重制档 | `school_playground.gd` 的 `load_week_state()` 按版本和来源规则重放命令。普通启动目前会自动尝试恢复此档。标题承接后要恢复该版本实际的时间线与阶段。[存档版本及读写实现](../prototype/sim/school_playground.gd) |
| 原版 v7 `.SAV` | `school_ybc_save.gd` 核对 198356 字节、版本、校验和及角色范围。现有周目入口可在 `school` / `final_school` 序列化；原档出击另检查日期、任务账本和编组。首次读取后的显示与可用操作须对应存档所在节点。[周目读写](../prototype/sim/school_cycle_session.gd) · [出击准入](../prototype/sim/school_native_departure.gd) |
| `user://original-school/*.chschool` | 指令续档绑定原档路径和 SHA-256，以该档重算每一场战果及返校摘要。现有回归可用于验证这类续档。空白新局尚需独立保存并恢复其自己的进度。[原档续玩说明](m3_native_april_return.md) |

## 来源身份

本次离线逐字节读取了以下已有资料。原报告、资产及游戏存档均沿用原文件。

| 资料 | 字节 | SHA-256 |
| --- | ---: | --- |
| [guest-v5 完整采样](../analysis/terminal-school-handoff-guest-v5-20261109.json.gz) | 8717855 | `64976ca051fa42ae2e1e97561cc998ec85bacd11526810c8ec9f01fc7ac08ce6` |
| [guest-v5 独立核验](../analysis/terminal-school-proof-guest-v5-r2-20261109.json) | 457686 | `4904292d2356ed05824b84463d2802d15e4310ecdab16c7b031d71c2cf221cf0` |
| `CROSS HERMIT/CROSS HERMIT/DATA/TACTICS/TITLE.BIN` | 4716524 | `8cfbb75e03ad765377eb91f1dcc4efd2caa53c70dc5742862095eba916f5a9ef` |
| [原初始化压缩数据](../prototype/data/school_cycle_origin.bin) | 3279 | `04f0cefdb9733decd5787b13d39524532e430f718d7e80861ef3527940c2d232` |
| 原初始化解压数据，含日期 4/0、3 名学生、1 名教师 | 198356 | `1d2398530da4c6f56c7bc3d017cc07d94a31ed817f5f5689631fd758b6f65175` |
| `CROSS HERMIT/CROSS HERMIT/SAVEDATA/ATWIKI_ALL_CHARACTERS.SAV`（M3 首周对照档） | 198356 | `d97cdbcb6e76ad8f285f8733c6a63561e0dab102ad5e3c2457a3750ccf0336e4` |
| `.venv-audit/native-worker/m3-new-baseline/week2.sav`（全员档原机首战返校） | 198356 | `fe596120b84afb3e3197198fb1aecc1289479c40b489f2b2dc5b03b320d83261` |
