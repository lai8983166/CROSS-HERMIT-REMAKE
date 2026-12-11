# 全游戏机制清单 · 第一版

2026-12-12 · 繁中安装版 · 代码基线 `9828b55e` 加当前工作区 · [打开离线筛选页](game_mechanisms.html)

**决定是否重来，先看同一个新局能不能跨过四月第四周。** 默认入口能打完前三场。排课和后续校务另有试玩实现，起点直接设置成 4/4。两条路径没有在玩家自己的那份进度上接起来。即使把试玩的所有关卡都列为可玩，这个断点仍然存在。详见 A08–A14、B01、B09、D05。

## 先看缺口

| 观察 | 当前证据 | 对重建范围的影响 |
|---|---|---|
| 默认学校与试玩分离 | [默认学级](../prototype/ui/player_school.gd#L174)只能看名单、翻页、存读、确认既定行程及周目操作。[试玩准备](../prototype/sim/new_game_school_session.gd#L87)直接设周数 | 将原档读入、班级编辑、个人页、账本、任务提交、结算、换周连成同一份可续状态，分别核 4/4、12/2 和 13/3 |
| 同一任务有多重门槛 | [原表](../analysis/decomp_all/4a17b0.c#L24)有 30 个模板通过基础字段检查，23 号首场景为 0。其余 29 项中[默认原档适配](../prototype/sim/school_native_departure.gd#L25)只覆盖 1、2、3、31、44，且要再核日期、名单、账本 | 24 项缺默认原档出击路径。试玩和战斗实现另计。45 张地形均有重制体验记录，其中含 2 张自定义演练 |
| 同操作有结果差异 | [任务 44 既有对照](m3_battle_map_coverage.md#L135)击破 14 对 9，经验 320592 对 324144，返校 3000 字段中 19 项不同 | 后继成长、技能和物品可能继承上游偏差。应先定位首次状态分歧，保留同存档同操作验收 |
| 规则强证据仍有价值 | [153 章已有 186 条路径](m4_story_acceptance.md#L10)，[四到五周目整档吻合](m5_endings_and_cycles.md#L20)，另有当前寻路试点 | 可保留原始脚本、映射、回放输入和已核样本。当前不宜先删除这些证据，也不能据此为全部玩法背书 |

**阅读方法。** 130 条按规则或玩家动作拆分，有上下游交叉。8 条「默认缺失」指默认新局或原档链缺该能力，另处可能有实现。1 条「明确缺失」是多人连接。5 条「已见差异」包括历史实测与已发现的实现差异，逐条注明条件，未认定均为当前版本已复现的缺陷。81 条「局部接入」受场景、日期、名单或证据范围限制。12 条「样本吻合」只对所列观察成立。23 条「待核」列出具体未知项。这些计数不能换算成游戏完成率。

「实测」引用仓库既有原程序、隔离函数执行或对照记录，包含声明输入与受控分支。「静态」来自反编译、数据、分发表或当前源码。A14、I11、I12 等重制特有条目注明用途。本轮重新读取原始字节和当前源码，重算索引并复核入口，未重新跑原游戏、整局或模块差分。旧结果遇到工作区变化须重验。日期用内部月/周，13、14、15 月分别为次年一、二、三月。编号用十进制，原程序地址、脚本偏移和记录字段偏移用十六进制。

## 原始范围与未查明入口

| 范围 | 实际枚举 | 仍缺的证据 |
|---|---|---|
| 反编译 | [全量导出](../analysis/decomp_all)有 5927 个函数文件，1172 个在 30 个[已归类模块](../analysis/decomp_modules)中。300 个文件内含 506 处 switch、4226 个 case 标签 | 全部地址可筛。没有同名模块文件、没有直接来调、没有移植映射是三种不同情况。还存在间接调用、回调、编译器辅助和反编译警告 |
| 剧情与系统 | 安装目录 217 个独立 YBC，另有 175 份同名字节相同的 BIG5 副本。153 章全部 46374 行逐项匹配源摘要、偏移与编号。其他 ADV 4189 行、ALLRESULT 2643 行、YSTEXT 7664 行 | 64 份非章节文件逐一列出。CH001–003 有周历线索，KOJIN、HAN、BATTLE、MENU、说明及 MVP 等还需逐个查明加载和消费方式 |
| 战术脚本 | 45 个独立包及 45 份同名同字节副本。第一组 334 段、22377 条、57 种，第二组 61 段、2074 条、58 种 | 第二组的选取条件、31 个未见 END 的段与 9 个 END 后仍有记录的段单列。静态记录不保证可达 |
| VM | [4CE8F0](../analysis/decomp_all/4ce8f0.c#L37)的 5–172 共 168 个槽，163 个直接处理地址已同[原映射](../analysis/ybc32_opmap.json)及原镜像调用核对。19 先行特判，另列 30 个等待分支。附表另保留 0–4 表外编号 | 当前六类代码区合计出现 94 种编号。标签只作检索。直接处理地址不能证明行为、副作用或调用时点已查完 |
| 其他分派 | 两张单位行为表并列 0–29。汇总场景配置、目标分派、后继、学校与网络引用共 126 个场景号，关联 45 张地形 | 未见两表引用的场景仍可能有教学、专用或调试入口。优先查 93、94、150 以上场景及控制器状态 |
| 学校 | 逐字段核对 100 个冒险模板和 100 个课程模板。课程中 1 项类别或键为空、51 项无教师标记、48 项有教师，返校计划白名单覆盖其中 44 项 | 13–16 依赖教师 117，教师自然入校与开课日期是否重叠尚未证实。白名单是上界 |

**为何旧统计不同。** [旧脚本导出器](../tools/ybc32_disasm.py#L66)只接收四指针战术段并按首次 END 或文件边界停下。[肖像目录](../tools/school_retained_portrait_catalog.py#L14)只取第 0 组。这里按两组各自段头和代码结束偏移扫描，允许三指针段，逐文件比较指令起始地址。战术旧文本 24145 行，少录 324 个段内地址，另有 18 个地址不在本次边界内，故得到 24451。差异只涉及 T0080、T0082、T0090。YBC 旧文本 60879 行，其中 9 个 YSTEXT 地址在边界外，得到 60870。保留差额，未把尾部数据直接判作有效玩法。

**工作区快照。** 当前 `native/port_map.json` 是未提交的寻路试点，SHA-256 为 `fb4fed81995a7e004b94840d21047213729ef9a32e718453404eaf9e17a72f79`。本轮运行该目录的映射校验，覆盖 31 个寻路文件及 3 个依赖。读取已有 `analysis/findpath-difftest-report.json`，报告 2188 例通过。以下只记录状态以供索引复现，未把试点文件纳入本次交付。

| 试点标记 | 原地址 |
|---|---|
| 已验证 | 437C90 437E40 4380B0 438610 438860 4388E0 438AD0 438BA0 439380 4394A0 439520 439550 4396E0 439750 439790 439820 4398D0 439C60 43BFA0 43C0C0 |
| 已移植 | 4385A0 4387F0 438F70 |
| 平台替代 | 4390E0 4391C0 |
| 不需要 | 437C10 437C50 437D10 437D90 438D00 4392B0 4392E0 439350 439410 |

## 复算

在有原始目录的项目根目录，用安装了 Capstone 的 Python 3.10 或更高版本运行 `python -B devtools/game_mechanisms.py --check`。去掉 `--check` 只重新生成 [离线页](game_mechanisms.html)。规则正文和试点标记由人复核，程序重算地址与数量、检查证据链接和筛选页一致性。若实现改动，先重新核对入口、受限日期和结论再更新快照。

原镜像 `analysis/hermit_game.exe` 的 SHA-256 为 `588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005`。每个独立脚本的文件名与二进制摘要依扫描顺序串联后再取 SHA-256，结果为 `ab00d7af721e59a116cba9ff26992331846dc7041263b769d7198b3d82d8d5db`。文件路径和行号指向本次工作区。离线页包含索引，不包含原游戏资源、原档或剧情正文。

## A 起点、菜单与存读档

| 编号 | 机制 | 原版证据 | 重制判定 | 规则或待解入口 | 接入边界、差异与核对点 | 证据 |
|---|---|---|---|---|---|---|
| A01 | 片头和标题待机 | 实测 | 样本吻合 | 场景0由5063A0推进。标题空闲约61秒回到片头，跳过后回标题。 | 冷启动、跳过和待机回调有对照。演示片是另一场景。 | [original_player_flow:13](original_player_flow.md#L13) · [m6_original_media:18](m6_original_media.md#L18) |
| A02 | 标题按钮 | 实测 | 样本吻合 | 标题有新局、读档、退出、多人、选项五条路径。空列表仍能进，读入按钮禁用。 | 有按下、释放、取消的画面对照。仅覆盖已走过的菜单状态。 | [original_player_entry:3](original_player_entry.md#L3) · [original_player_entry:23](original_player_entry.md#L23) |
| A03 | 多人连接 | 实测 | 明确缺失 | 原版姓名页后有连接选择，另有网络任务和消息模块。 | 当前两项都停在未接入网络提示，本地练习无法建立多人会话。 | [original_player_entry:21](original_player_entry.md#L21) · [original_title_extras:227](../prototype/ui/original_title_extras.gd#L227) · [original_title_extras:261](../prototype/ui/original_title_extras.gd#L261) |
| A04 | 联机同步 | 静态 | 待核 | nettask、netmessage、unitctrlreplay目录分别保留任务、消息和回放线索。 | 尚未把连接、掉线、重连或观战各自的存在性与消息号对应。不能按文件名补规则。 | [battle_mechanics:7](battle_mechanics.md#L7) · [original_title_extras:261](../prototype/ui/original_title_extras.gd#L261) |
| A05 | 声音选项 | 静态 | 局部接入 | 原菜单有音量页，原档另有选项块。 | 当前设置写入独立配置，原档导出读固定选项块。切换音量后读写一致性未核。 | [original_player_entry:27](original_player_entry.md#L27) · [original_audio_options:15](../prototype/sim/original_audio_options.gd#L15) · [school_cycle_session:293](../prototype/sim/school_cycle_session.gd#L293) |
| A06 | 新局初始化 | 实测 | 样本吻合 | 49E930登记教师101和学生3、4、9，置于首班。起点4/0、难度1、总点数0。 | 默认新局进入4/1。已核初始化及首周，初始模板与运行态分开。 | [new_game_school_origin:5](new_game_school_origin.md#L5) · [original_player_entry:5](original_player_entry.md#L5) |
| A07 | 开学剧情与职务室 | 实测 | 样本吻合 | 七章448次确认后进入学校。职务室能开地图，取消回原处。 | 默认入口可走到首战前。首屏文字仍有像素偏差。 | [original_player_flow:14](original_player_flow.md#L14) · [original_player_entry:28](original_player_entry.md#L28) |
| A08 | 学校档识别 | 实测 | 局部接入 | 原档v7为198356字节。日期、校验和、名册供学校重建。 | 解码允许内部月4至15、周1至5。游戏读档未检查两次会话加载返回值就进入学校，显示成功不能保证可继续。 | [school_ybc_save:7](../prototype/sim/school_ybc_save.gd#L7) · [game_entry:208](../prototype/ui/game_entry.gd#L208) · [school_cycle_session:18](../prototype/sim/school_cycle_session.gd#L18) |
| A09 | 学校手动存档 | 实测 | 默认缺失 | 已有12/1、13/2、15/5等原学校档用例。 | 默认手动保存依赖学校阶段，循环会话仅接纳4/1、4/2、15/5。其他周缺通用保存路径。 | [m4_story_acceptance:7](m4_story_acceptance.md#L7) · [m3_battle_map_coverage:135](m3_battle_map_coverage.md#L135) · [school_cycle_session:18](../prototype/sim/school_cycle_session.gd#L18) · [game_entry:295](../prototype/ui/game_entry.gd#L295) |
| A10 | 首战返校 | 实测 | 局部接入 | 三人守备样例为零击破、零阵亡、16533分，成长后接到第二周。 | 首战能回写角色、关系、道具等，写回函数限定4/1到4/2。 | [original_player_flow:16](original_player_flow.md#L16) · [player_april_return:7](../prototype/sim/player_april_return.gd#L7) |
| A11 | 战后续存 | 静态 | 局部接入 | 原学校档自身带有角色和学校字段。 | 重制的.chschool依赖原档路径和摘要，靠重放重建。移动或丢失原档后不具备独立续存能力。 | [m5_endings_and_cycles:32](m5_endings_and_cycles.md#L32) · [school_native_campaign:143](../prototype/sim/school_native_campaign.gd#L143) · [school_native_campaign:179](../prototype/sim/school_native_campaign.gd#L179) |
| A12 | 三周后的衔接 | 实测 | 默认缺失 | 4/4已有教师101的课程，4/5可出必修5号。 | 默认前三战返校不能从同一进度接入4/4排课。试玩另设4/4教学起点。 | [school_course_planning:7](school_course_planning.md#L7) · [school_native_return:78](../prototype/sim/school_native_return.gd#L78) · [school_playground:130](../prototype/sim/school_playground.gd#L130) · [new_game_school_session:73](../prototype/sim/new_game_school_session.gd#L73) |
| A13 | 冬季返校续玩 | 实测 | 默认缺失 | 12/1任务31后进入12/2，13/2任务44后进入13/3，后续另有课程或任务。 | 战后清空循环会话，原档出击解码没有这两个后续周。 | [school_native_departure:25](../prototype/sim/school_native_departure.gd#L25) · [school_native_return:188](../prototype/sim/school_native_return.gd#L188) · [game_entry:422](../prototype/ui/game_entry.gd#L422) |
| A14 | 旧进度和试玩 | 静态 | 局部接入 | 这是重制特有的兼容层，原版没有对应的重制指令档。 | 旧存档和备份有读入口。单独打开试玩能看完整工具栏，学年试玩另用1421条命令搭建十月起点。 | [original_player_entry:15](original_player_entry.md#L15) · [school_playground:166](../prototype/ui/school_playground.gd#L166) · [school_year_trial:2](../prototype/ui/school_year_trial.gd#L2) |
| A15 | 原版回放文件 | 静态 | 待核 | 4967B0和4968B0引用ReplayData.rep。读入时复制场景与80份记录，再定位后续数据。 | 重制有自有指令重放，未见同名文件读写。原版何时启用记录或回放、是否有玩家菜单仍待核。 | [4967b0:28](../analysis/decomp_all/4967b0.c#L28) · [4968b0:21](../analysis/decomp_all/4968b0.c#L21) · [school_sortie_record:1](../prototype/sim/school_sortie_record.gd#L1) |

## B 编班与教学

| 编号 | 机制 | 原版证据 | 重制判定 | 规则或待解入口 | 接入边界、差异与核对点 | 证据 |
|---|---|---|---|---|---|---|
| B01 | 五班布局 | 实测 | 默认缺失 | 每班一名教师、四个学生槽，共五班，待命另列。 | 默认学级有点选和翻页。调整班级在试玩面板内，普通新局不能直接使用。 | [new_game_school_grouping:17](new_game_school_grouping.md#L17) · [player_school:174](../prototype/ui/player_school.gd#L174) · [school_postbattle_panel:152](../prototype/ui/school_postbattle_panel.gd#L152) |
| B02 | 学生移位 | 实测 | 局部接入 | 4A4680区分班内、待命、空槽、占用和无教师目标。 | 已有37组局部证据和编班交互。需覆盖同一存档跨周后的交换与取消。 | [school_student_movement:3](school_student_movement.md#L3) · [new_game_school_grouping:17](new_game_school_grouping.md#L17) |
| B03 | 教师与工作列表 | 实测 | 局部接入 | 4A4680教师分支经4A8BF0、4A8B50、4A2980更新班级和课程视图。 | 移动与整理已有独立对照。不同教师名单连续换班需追到提交。 | [school_teacher_movement:11](school_teacher_movement.md#L11) · [school_teacher_movement:1](../prototype/sim/school_teacher_movement.gd#L1) |
| B04 | 待命排序 | 实测 | 局部接入 | 待命名单能按等级、职业类别、属性等模式排序。 | 有纯排序及返回会话调用。默认学级只列名册，未见完整排序交互。 | [school_waitlist_sort:3](school_waitlist_sort.md#L3) · [player_school:174](../prototype/ui/player_school.gd#L174) |
| B05 | 关系与评级 | 实测 | 局部接入 | 4A95F0读取组内有向关系，算均值和七档评级。4D3960将关系限制在1到100。 | 评级用于编班及后续授课。旧笔记中仅影响显示的结论需要收窄。 | [battle_mechanics:233](battle_mechanics.md#L233) · [school_course_settlement:15](school_course_settlement.md#L15) · [school_teacher_group_replay:1](../prototype/sim/school_teacher_group_replay.gd#L1) |
| B06 | 日期解锁 | 实测 | 局部接入 | 课程按月×6加周比较，日期已到、未解锁、类别与键非零才解锁。空教师掩码也可置全局标记。 | 已有15组局部案例。教师在校条件与全局标记分别判断。 | [school_course_unlocking:11](school_course_unlocking.md#L11) · [school_course_unlocking:1](../prototype/sim/school_course_unlocking.gd#L1) |
| B07 | 课程插入 | 实测 | 局部接入 | 4A24A0按教师掩码头插，旧槽只搬前8字节，末2字节留在物理槽。 | 课程10至12在4/4显示为12、11、10。满表之后的原行为未验。 | [school_course_unlocking:15](school_course_unlocking.md#L15) · [school_course_planning:7](school_course_planning.md#L7) |
| B08 | 教师117路径 | 静态 | 待核 | 100个课程槽中48个有类别、键和教师。13至16只标教师117，章节012有入队前缀。 | 返校计划白名单并集44，未含这四门。需确认教师在校、可选、可提交是否能同时成立。 | [school_course_unlocking:21](school_course_unlocking.md#L21) · [school_return_courses:203](../prototype/sim/school_return_courses.gd#L203) · [school_sortie_continuation:61](school_sortie_continuation.md#L61) |
| B09 | 活动与选课 | 实测 | 默认缺失 | 4A3CA0按五班分别切换冒险或授课。有强制冒险时切回冒险，切换保留课程选择。 | 试玩有模式与选课操作，默认学校缺少本周计划编辑入口。 | [school_course_planning:9](school_course_planning.md#L9) · [school_course_planning:1](../prototype/sim/school_course_planning.gd#L1) · [player_school:174](../prototype/ui/player_school.gd#L174) |
| B10 | 选课提交 | 实测 | 局部接入 | 4A6A10按五班写入状态、关系均值及四个工作字段，待命者不拿本次课程点。 | 返校模块按月份和课号再次限流，选中后仍可能在提交被拒。 | [school_course_settlement:15](school_course_settlement.md#L15) · [school_return_courses:203](../prototype/sim/school_return_courses.gd#L203) |
| B11 | 授课系数 | 实测 | 样本吻合 | 4C0400使用关系均值。样例课程10基础6000、均值65，两次截断后每槽3450。 | 已覆盖课程10至12和换班、待命、封顶样本。属性均值在该原函数路径保持0。 | [school_course_settlement:9](school_course_settlement.md#L9) · [school_course_settlement:17](school_course_settlement.md#L17) |
| B12 | 成长预算 | 实测 | 局部接入 | 总预算850万需扣七池和已学技能点。难度0或1单属性上限100，其余135。溢出一半转入第八槽。 | 有封顶反事实输入。总量检查累计原始点包，需另核其他难度的自然存档。 | [school_course_settlement:19](school_course_settlement.md#L19) · [school_course_settlement:1](../prototype/sim/school_course_settlement.gd#L1) |
| B13 | 学习判定 | 实测 | 局部接入 | 先更成长池再用旧属性判学习，概率非100时取随机数模101且小于等于门槛。概率0仍可能通过。 | 成功置状态2。已学点另看3、5、6。不能把可学视为已经学会。 | [school_course_settlement:21](school_course_settlement.md#L21) · [school_course_settlement:1](../prototype/sim/school_course_settlement.gd#L1) |
| B14 | 授课随机源 | 实测 | 已见差异 | 原授课使用时钟种子，保留了种子1和4660两个案例。 | 返校界面调用未传种子，默认固定4660。可重放性已具备，正式授课的取种路径与原流程不同。 | [school_course_settlement:7](school_course_settlement.md#L7) · [school_postbattle_flow:335](../prototype/sim/school_postbattle_flow.gd#L335) · [school_return_courses:85](../prototype/sim/school_return_courses.gd#L85) |
| B15 | 职业周进度 | 实测 | 局部接入 | 4C1350对全校学生更新当前职业，待命也增加，100是保留值。 | 已核确认阶段的写入。不能与实际听课者的成长发放合并。 | [school_course_confirmation:15](school_course_confirmation.md#L15) · [school_battle_settlement:26](school_battle_settlement.md#L26) |
| B16 | 周履历 | 实测 | 局部接入 | 索引为(月−4)×5加周减1。授课写1与工作字段，出战写2，待命只写首字节3。 | 已有授课与战果样本，需跨学年核对未覆盖字节。 | [school_course_confirmation:17](school_course_confirmation.md#L17) · [school_battle_settlement:26](school_battle_settlement.md#L26) |
| B17 | 换周顺序 | 实测 | 局部接入 | 课后CH003结束后只结算一次，再走新周CH001和返校CH002。新生可能赶在本周资格刷新前加入。 | 有固定三人连续30次周函数对照，实际试玩另有跨月路线。默认入口缺全年连续串接。 | [school_year_loop:5](school_year_loop.md#L5) · [school_year_loop:23](school_year_loop.md#L23) · [school_year_loop:1](../prototype/sim/school_year_loop.gd#L1) |
| B18 | 菜单分派 | 静态 | 待核 | 4A3CA0先取当前班级和菜单选择，主分支有55个标签，另有6处分支各含4个标签。 | 切换授课和冒险已有对应。其他选择的前置状态、不可用提示和取消后的字段需逐组核定。 | [4a3ca0:55](../analysis/decomp_all/4a3ca0.c#L55) · [school_course_planning:9](school_course_planning.md#L9) |

## C 角色、职业与装备

| 编号 | 机制 | 原版证据 | 重制判定 | 规则或待解入口 | 接入边界、差异与核对点 | 证据 |
|---|---|---|---|---|---|---|
| C01 | 七属性与等级 | 静态 | 局部接入 | 力、敏、感、活、智、耐、精各有独立点池。显示值走6E4308，等级用七池与已学技能点走6252FC。 | 模板种子等级可能与训练后重算不同。现有角色投影需按时点比较。 | [character_growth:13](character_growth.md#L13) · [school_course_settlement:21](school_course_settlement.md#L21) |
| C02 | 转职资格 | 实测 | 局部接入 | 换周后4D3510调用4D3AA0，按日期、职业进度、单属性与合计追加解锁位，保留旧资格。 | 固定队伍的周历有核对，其他队伍和难度组合待核。 | [school_year_loop:17](school_year_loop.md#L17) · [school_job_eligibility:37](../prototype/sim/school_job_eligibility.gd#L37) |
| C03 | 职业菜单 | 实测 | 默认缺失 | 4B12A0将30职业分15对，模板选每对可见项，再看资格。确认时更新职业并处理装备与技能。 | 默认无个人页。试玩十月后有转职，学生3由职业10转2有重读样例。 | [school_year_loop:19](school_year_loop.md#L19) · [school_year_loop:57](school_year_loop.md#L57) · [school_postbattle_panel:152](../prototype/ui/school_postbattle_panel.gd#L152) |
| C04 | 购买技能 | 实测 | 默认缺失 | 技能能否购买取决于可学状态、余额及等级。支付同时增加个人消费。 | 试玩有购买和结局联动。默认学级无法使用个人购买页。 | [m5_endings_and_cycles:9](m5_endings_and_cycles.md#L9) · [school_personal_skills:96](../prototype/sim/school_personal_skills.gd#L96) · [player_school:174](../prototype/ui/player_school.gd#L174) |
| C05 | 装配技能 | 静态 | 局部接入 | 存档有84个技能状态和8个技能栏，职业限制有效槽数。 | 试玩可选只取11、20、31、57、59。13/5另加2、3、5、33、48、55、75。其余技能逐项可装性待核。 | [character_growth:27](character_growth.md#L27) · [school_personal_skills:7](../prototype/sim/school_personal_skills.gd#L7) · [school_personal_skills:57](../prototype/sim/school_personal_skills.gd#L57) |
| C06 | 换装 | 静态 | 局部接入 | 原档有8个装备槽，道具记录有类别和加成。装备合成与技能合成分别入缓冲。 | 当前玩家换装限13/5，只从30种标签按持有、职业等级和同类上限筛选。 | [character_growth:230](character_growth.md#L230) · [character_growth:257](character_growth.md#L257) · [school_january_gear:5](../prototype/sim/school_january_gear.gd#L5) |
| C07 | 战斗属性生成 | 静态 | 待核 | 4B93C0从角色、职业和装备技能修正构造战备结构。HP、MP等有多路修正。 | 需要从同一角色追到出击工作区，逐项核对转职、卸装与临时状态后的重算。 | [character_growth:72](character_growth.md#L72) · [character_growth:257](character_growth.md#L257) · [school_sortie_units:1](../prototype/sim/school_sortie_units.gd#L1) |
| C08 | 个人菜单脚本 | 静态 | 待核 | KOJINMAIN及六个编号脚本在ADV目录，独立于153个CHAPTER。 | 文件用途、载入点与原生个人菜单操作的对应关系未闭合。先查加载者和参数。 | [ybc32_opcodes:1](ybc32_opcodes.md#L1) · [school_ybc_player:87](../prototype/sim/school_ybc_player.gd#L87) |

## D 冒险账本与出击

| 编号 | 机制 | 原版证据 | 重制判定 | 规则或待解入口 | 接入边界、差异与核对点 | 证据 |
|---|---|---|---|---|---|---|
| D01 | 开放日期 | 实测 | 局部接入 | 4A17B0遍历100项，未开放、存在、类型和开关非零且月周精确匹配才入账。 | 30项满足表字段条件。还需实际日期、事件顺序、名单与班级资格。 | [school_return_adventures:9](school_return_adventures.md#L9) · [4a17b0:24](../analysis/decomp_all/4a17b0.c#L24) · [school_return_adventures:168](../prototype/sim/school_return_adventures.gd#L168) |
| D02 | 账本排序 | 实测 | 样本吻合 | 4A9D90把任务放入80槽表头，期限99转无限。必修、无限期和有限期分三类。 | 由4/4至5/1的例子保留17，5被消耗，8在17前。 | [school_return_adventures:10](school_return_adventures.md#L10) · [school_return_adventures:14](school_return_adventures.md#L14) |
| D03 | 期限和冷却 | 实测 | 局部接入 | 4A1920提交时先移除或置忙，再推进其余项计时。冷却到期解忙，期限到期移除，已开标志保留。 | 试玩含授课周老化和重复使用规则。任意原档历史需核剩余次数和账龄。 | [school_return_adventures:11](school_return_adventures.md#L11) · [school_return_adventures:242](../prototype/sim/school_return_adventures.gd#L242) |
| D04 | 出击资格 | 实测 | 局部接入 | 4A7D30在自由周允许0、2、4，强制冒险只允许0、2，均须有2。4A6A10按真实槽收集参战者。 | 有混合授课和出击分支，额外日期与名单限制独立存在。 | [4a7d30:41](../analysis/decomp_all/4a7d30.c#L41) · [4a7d30:81](../analysis/decomp_all/4a7d30.c#L81) · [school_return_courses:221](../prototype/sim/school_return_courses.gd#L221) · [school_return_adventures:280](../prototype/sim/school_return_adventures.gd#L280) |
| D05 | 出击入口 | 静态 | 默认缺失 | 可开且首场景非零的模板有29项。必须区分任务编号、首场景和地形。 | 默认原档仅适配4/1至4/3对应1至3、12/1对应31、13/2对应44。另24项缺同一入口，不能据此判战场本身缺失。 | [school_native_departure:3](../prototype/sim/school_native_departure.gd#L3) · [school_native_departure:25](../prototype/sim/school_native_departure.gd#L25) · [m3_battle_map_coverage:72](m3_battle_map_coverage.md#L72) |
| D06 | 非必修周限制 | 静态 | 局部接入 | 账本可保存跨周的旧任务。原任务可选还受当周条件制约。 | 试玩在十月非首周、8/1、9/1、9/2和十一月多周直接略过出击按钮。差额需按原周分派核实。 | [school_return_adventures:242](../prototype/sim/school_return_adventures.gd#L242) · [school_postbattle_panel:329](../prototype/ui/school_postbattle_panel.gd#L329) |
| D07 | 特定学生限制 | 静态 | 局部接入 | 参战名单由有资格的实际槽构成。 | 8/4对学生13还有训练动画资源限制。需确认原版同名单是否允许该次训练。 | [school_return_adventures:12](school_return_adventures.md#L12) · [school_return_adventures:293](../prototype/sim/school_return_adventures.gd#L293) |
| D08 | 第23号任务 | 静态 | 待核 | 模板日期15/5、轮次场景0。场景0的4326D0仅返回0，地形MAP23来自场景93。 | 需查结业周是否先消费该模板、转入特殊任务或直接跳过。禁止按同号绑定。 | [m3_battle_map_coverage:95](m3_battle_map_coverage.md#L95) · [4326d0:2](../analysis/decomp_all/4326d0.c#L2) · [m3_battle_map_coverage:119](m3_battle_map_coverage.md#L119) |
| D09 | 关闭的任务 | 静态 | 待核 | 12、19、42、43有轮次记录但不通过常规开放字段条件。 | 42、43另有网络表引用。其余需查特殊入口，不能用未开放模板计算缺失关数。 | [m3_battle_map_coverage:84](m3_battle_map_coverage.md#L84) · [m3_battle_map_coverage:114](m3_battle_map_coverage.md#L114) |
| D10 | 战术交接 | 实测 | 局部接入 | 学校提交冻结本周计划，移交队伍、成长与场景，交接本身不发奖励。 | 准备与实际场景之间仍按任务分支，需查中断重读是否重复老化账本。 | [school_return_adventures:20](school_return_adventures.md#L20) · [school_adventure_preparation:3](school_adventure_preparation.md#L3) |
| D11 | 部署与出场 | 实测 | 局部接入 | 场景5在场景构造后经468910、49A480执行学校布阵。 | 已有该场部署、单位构造及后续开场记录。其他阵型和不同人数不能套用此样本。 | [school_formation_placement:3](school_formation_placement.md#L3) · [school_deployment_tail:3](school_deployment_tail.md#L3) · [school_sortie_units:1](../prototype/sim/school_sortie_units.gd#L1) |
| D12 | 原版教学与本地练习 | 实测 | 局部接入 | MAP80有教学逻辑。场景71、42、43出现在网络选图表里。 | 试玩提供教学和本地练习。原版教学菜单如何自然启动、联机参数如何同步，另需核对。 | [m3_battle_map_coverage:5](m3_battle_map_coverage.md#L5) · [school_playground:203](../prototype/ui/school_playground.gd#L203) · [network_battle_session:1](../prototype/sim/network_battle_session.gd#L1) |
| D13 | 自定义地形练习 | 静态 | 待核 | 场景93和94有资源指针，432100走默认断言，学校与网络两表未见引用。 | MAP23和30的本地胜负由重制定义。两张图保留为来源待核，不能算原版关卡完成。 | [m3_battle_map_coverage:39](m3_battle_map_coverage.md#L39) · [verify_m3_unused_map_routes:18](../devtools/verify_m3_unused_map_routes.py#L18) |

## E 剧情、脚本与媒体

| 编号 | 机制 | 原版证据 | 重制判定 | 规则或待解入口 | 接入边界、差异与核对点 | 证据 |
|---|---|---|---|---|---|---|
| E01 | 解释器分派 | 静态 | 局部接入 | 4CE8F0先处理19，再按操作码减5查表。163项有直接处理器，10、53、54、62走共用默认。 | 章节解释器覆盖目录使用的46种编号。战术与系统脚本需单独核对，不能沿用章节覆盖率。 | [4ce8f0:37](../analysis/decomp_all/4ce8f0.c#L37) · [school_ybc_player:177](../prototype/sim/school_ybc_player.gd#L177) |
| E02 | 跨章和选项 | 实测 | 样本吻合 | 8作条件跳转，11跳转，15及172可替换章节，61产生选项，19结束当前段。 | 153章186条路径，含29条受控输入。16918条台词、9次选项、249条有序状态事件有既有对照。 | [m4_story_acceptance:7](m4_story_acceptance.md#L7) · [school_ybc_player:242](../prototype/sim/school_ybc_player.gd#L242) |
| E03 | 多框对话 | 实测 | 局部接入 | 43切换写入目标，44清当前框，51控制确认，同一页可有多名发言者。 | 按原确认点分页只在开启对应模式且章号003至009时生效。其他章节可按阅读步拆分。 | [school_ybc_player:172](../prototype/sim/school_ybc_player.gd#L172) · [school_ybc_player:224](../prototype/sim/school_ybc_player.gd#L224) · [original_player_flow:14](original_player_flow.md#L14) |
| E04 | 时序与表现 | 静态 | 局部接入 | 章节含等待、文字、角色、淡变等控制记录。 | 12、13、20、36、45、46、48、50、56、67、69、74在章节解释器中直接跳过，共9161行。独立演出补偿尚未逐项对照。 | [school_ybc_player:267](../prototype/sim/school_ybc_player.gd#L267) · [school_dialogue_wait:3](school_dialogue_wait.md#L3) |
| E05 | 加入及离开 | 实测 | 样本吻合 | 144与145维护名册和可用位。082离队同步清班组，重复入队不应重复占位。 | 既有名单的受测分支吻合，仍应分别追踪剧情退出和下周结算。 | [m4_story_acceptance:14](m4_story_acceptance.md#L14) · [school_ybc_player:120](../prototype/sim/school_ybc_player.gd#L120) |
| E06 | 十二月入队 | 实测 | 局部接入 | 309两个选择在所测34人档中都保持名册大小，退出两旗标为9和0，返校后为11和1。 | 原档战后要求19、20、21都已经在校，缺员入队路径没有覆盖。 | [m4_story_acceptance:15](m4_story_acceptance.md#L15) · [school_native_campaign:109](../prototype/sim/school_native_campaign.gd#L109) · [school_native_return:179](../prototype/sim/school_native_return.gd#L179) |
| E07 | 事件旗标 | 静态 | 局部接入 | 151实际进入4C4750，写7A55F6并依第二参数设置7E11A0。4D12D0对应156。 | 纠正旧脚本表的地址混用。重制151直接写两个值，第二参数非0或1时的归一化及音效副作用待核。 | [4c4750:25](../analysis/decomp_all/4c4750.c#L25) · [4ce8f0:474](../analysis/decomp_all/4ce8f0.c#L474) · [school_ybc_player:132](../prototype/sim/school_ybc_player.gd#L132) |
| E08 | 通用槽读取 | 静态 | 局部接入 | 153在此章节目录中只遇到特定参数组合。 | 解释器仅接纳1、6、0。其他输入和可写单元语义未建立通用对照。 | [school_ybc_player:135](../prototype/sim/school_ybc_player.gd#L135) · [4ce8f0:480](../analysis/decomp_all/4ce8f0.c#L480) |
| E09 | 周历与评级 | 实测 | 局部接入 | CH001管新周，CH002管回学校，CH003管课后或战后。169读取任务评级，章节分支随之变化。 | 评级路径有受控例子。独立开章通过仍需核对从真实周历自然进入的前置写入。 | [school_year_loop:7](school_year_loop.md#L7) · [m4_story_acceptance:13](m4_story_acceptance.md#L13) · [school_ybc_player:250](../prototype/sim/school_ybc_player.gd#L250) |
| E10 | 非章节脚本 | 静态 | 待核 | 另有40个ADV脚本、15个ALLRESULT脚本及9个YSTEXT文件，含班组、菜单、战斗、MVP和说明数据。 | 按文件列出。需区分脚本执行、文本池读取与闲置记录。9个YSTEXT首区均未见19。 | [ybc32_opcodes:1](ybc32_opcodes.md#L1) · [ybc32_disasm:165](../tools/ybc32_disasm.py#L165) |
| E11 | 战术包第二组 | 静态 | 待核 | 45个包均有两组。组1有61个非空段，6、97、98、99、115、125、126、160只在第二组出现于这批战术包。 | 需追到组号选择条件和加载者。不能把组1自动归为废弃、联机或可运行。 | [school_retained_portrait_catalog:14](../tools/school_retained_portrait_catalog.py#L14) · [ybc32_disasm:58](../tools/ybc32_disasm.py#L58) |
| E12 | 异常段边界 | 静态 | 待核 | T0080、T0082、T0090共有31段未见19，另9段的首个19之后还有记录。T0090使用三指针头。 | 逐段标注。需核对旧格式、跳入位置和结束规则，尾部记录不计作已执行。 | [ybc32_disasm:66](../tools/ybc32_disasm.py#L66) · [school_script_preflight_catalog:32](../tools/school_script_preflight_catalog.py#L32) |
| E13 | 肖像短参数 | 静态 | 待核 | 第一组326条30号记录中6条长度12，4C61C0会取到偏移12和16。 | T0080子段10及T0090子段2、3需核是否会按当前处理器进入，不能按相邻记录自动拼参。 | [school_retained_portrait:7](school_retained_portrait.md#L7) · [4c61c0:1](../analysis/decomp_all/4c61c0.c#L1) |
| E14 | 战术工作等待 | 实测 | 局部接入 | 118经42D9F0到497980进入工作等待，需要世界侧解除。130经42E340到4988D0求值并发命令。 | 已有场景5等局部链。需将每处命令和实际完成回调对齐，编译器标签不足以确认行为。 | [battle_scripts:48](battle_scripts.md#L48) · [battle_return_audit:281](battle_return_audit.md#L281) |
| E15 | 战术脚本退出 | 实测 | 局部接入 | 112在T0005子段20后仍有等待、动画与END。其消费者发单位命令。 | 退出要追到任务选择、战果及学校。独立收尾与评分模块已存在。 | [battle_return_audit:9](battle_return_audit.md#L9) · [tactics_exit_handshake:1](../prototype/sim/tactics_exit_handshake.gd#L1) |
| E16 | 短记录148 | 静态 | 待核 | T0080含长度4的148，4D0FB0却读取后续单元。 | 原处理器、记录长度和旧名表不一致，无法据名称认定为写战果。 | [battle_return_audit:13](battle_return_audit.md#L13) · [4d0fb0:1](../analysis/decomp_all/4d0fb0.c#L1) |
| E17 | 音乐及配音 | 实测 | 局部接入 | 63选曲、64停止、65用低16位选表和高16位选语音。 | 章节分支生成媒体提示，确认指令顺序不代表声画时点或每个设备输出都已对照。 | [m6_original_media:7](m6_original_media.md#L7) · [school_ybc_player:266](../prototype/sim/school_ybc_player.gd#L266) |
| E18 | 演示与片尾 | 实测 | 已见差异 | 场景23演示循环，场景18片尾原程序转场9。 | 重制可重看演示，结业片尾后返回学年结束页。转场去向与原程序不同。 | [m6_original_media:18](m6_original_media.md#L18) · [school_playground:630](../prototype/ui/school_playground.gd#L630) |
| E19 | 等待与恢复 | 静态 | 局部接入 | 4CE8F0的状态1按30个编号续查。30要等面板与人物，51查按键，151和64共用停乐路径。状态4另等工作标志归零。 | 附表列出候选等待函数。只对比指令首次调用会漏掉后续帧的状态变化。 | [4ce8f0:546](../analysis/decomp_all/4ce8f0.c#L546) · [4ce8f0:628](../analysis/decomp_all/4ce8f0.c#L628) · [4ce8f0:656](../analysis/decomp_all/4ce8f0.c#L656) |

## F 实时战场、单位与移动

| 编号 | 机制 | 原版证据 | 重制判定 | 规则或待解入口 | 接入边界、差异与核对点 | 证据 |
|---|---|---|---|---|---|---|
| F01 | 世界更新 | 实测 | 局部接入 | 4539B0调用46B470。开启时更新地图、视口、列表，再分发旧命令并扫250槽。关闭时不扫槽、不交换可见区。 | 现有出击和独立战斗会话各有循环。跨场景的门控与更新次序尚无统一对照。 | [battle_world_update:9](battle_world_update.md#L9) · [shared_battle_controls:11](shared_battle_controls.md#L11) · [school_sortie_session:1](../prototype/sim/school_sortie_session.gd#L1) |
| F02 | 时钟与暂停 | 实测 | 已见差异 | 467B60按时间步进累计经过值并把剩余值夹到0。 | 首战既有样例终场时钟原26994、重制25802。该记录证明观察值不同，输入采样也不同，原因未定。 | [battle_live_terminal:5](battle_live_terminal.md#L5) · [original_player_flow:33](original_player_flow.md#L33) |
| F03 | 雾与可见性 | 实测 | 待核 | 地图交换两块可见区，清新当前区，保留旧区与历史已见最大值。 | 逻辑层和雾纹理有原版证据。需核对重制在视野变化时的可见、能选中和AI感知三类结果。 | [battle_world_update:13](battle_world_update.md#L13) · [school_retained_fog:7](school_retained_fog.md#L7) |
| F04 | 视口与列表 | 实测 | 待核 | 原版按定点Y重建视口表。五组状态列表清计数后重填，区域统计按帧重算。 | 需查重叠点选、同Y次序、离屏单位和旧槽复用，不能只比较屏幕上的人数。 | [battle_world_update:17](battle_world_update.md#L17) · [school_sortie_session:1](../prototype/sim/school_sortie_session.gd#L1) |
| F05 | 鼠标坐标 | 实测 | 样本吻合 | 原内容区为4比3，点击判定需落在实际像素边界内。 | 已有1024、1360、1280、1536四种客户区回归，覆盖黑边、缩小和放大。 | [original_player_flow:22](original_player_flow.md#L22) · [original_player_flow:29](original_player_flow.md#L29) |
| F06 | 框选与多单位命令 | 实测 | 局部接入 | 46EFA0到46FD70用定点脚点、镜头和命中框做相交。46F440每帧建请求，各单位独立检查。 | 有三人框选和移动样本。多人重叠、选择失效和同帧切换需另核。 | [shared_battle_controls:12](shared_battle_controls.md#L12) · [shared_battle_controls:13](shared_battle_controls.md#L13) |
| F07 | 双缓冲命令 | 实测 | 局部接入 | 本地非回放路径帧尾48CE60移交16字节命令，下次世界启用时48CD90分发。 | 重制有指令记录。未证明本地、回放与网络模式在暂停恢复时同序。 | [shared_battle_controls:14](shared_battle_controls.md#L14) · [school_sortie_record:1](../prototype/sim/school_sortie_record.gd#L1) |
| F08 | 四种策略 | 实测 | 样本吻合 | 攻势、守势、定点、待命按被选中的角色更新，重复选择当前策略不重复记令。 | MAP01六次切换和两种画幅有记录。这里只核对策略字节及切换行为。 | [original_player_flow:31](original_player_flow.md#L31) · [shared_battle_controls:11](shared_battle_controls.md#L11) |
| F09 | 单位行为双表 | 静态 | 待核 | 475700先读4697F0的结果，再按单位偏移290分派。编号16、24、26在两表去向不同。 | 逐号列出两侧处理地址。前置条件实际语义和各编号在重制中的对应入口需逐一查明。 | [475700:20](../analysis/decomp_all/475700.c#L20) · [475700:129](../analysis/decomp_all/475700.c#L129) · [4697f0:1](../analysis/decomp_all/4697f0.c#L1) |
| F10 | 单位更新顺序 | 实测 | 局部接入 | 先处理AI门、附着效果和命令，再更新状态、主附动画及事件队列。部分完成位下一次命令才消费。 | 原机器码有连续帧样本。现有不同会话的帧序不能由最终战果推出。 | [battle_combat_aftermath:7](battle_combat_aftermath.md#L7) · [school_sortie_session:1](../prototype/sim/school_sortie_session.gd#L1) |
| F11 | 粗区域选路 | 实测 | 局部接入 | VPT前四段为分模式区域和边，后四段为格到区域索引。44EA80同区返回2。 | MAP05有局部实测，MAP44另有区域图接入记录。需核其他场景何时切换到细格搜索。 | [battle_region_routing:7](battle_region_routing.md#L7) · [m3_adventure44:300](m3_adventure44.md#L300) |
| F12 | 细格搜索 | 实测 | 局部接入 | 437E40搜索、节点池和地图查询决定路径包，路径点还要由上层消费。 | 工作区寻路试点有34项映射和局部差分报告，含20项标为已验证。该状态不外推到整条移动链。 | [battle_pathfinding:3](battle_pathfinding.md#L3) · [pathfinding:1](../prototype/sim/pathfinding.gd#L1) |
| F13 | 主路径与局部避让 | 实测 | 局部接入 | 单位偏移2F4保存主路径、3E0保存局部路径。阶段3领点，阶段4重评局部路径。 | 现有常规和地下城导航有不同入口。需按同地图、相同占用核对路径切换。 | [battle_route_admission:7](battle_route_admission.md#L7) · [school_sortie_session:504](../prototype/sim/school_sortie_session.gd#L504) |
| F14 | 受阻改道 | 实测 | 局部接入 | 下一格和目标都被占时，470840释放本次预约，43D660按移动类型等选替代格。 | 已有声明布局下的改道证据，未覆盖多单位同帧争用。 | [battle_nearest_free:3](battle_nearest_free.md#L3) · [shared_battle_controls:15](shared_battle_controls.md#L15) |
| F15 | 移动步进 | 实测 | 局部接入 | 476680阶段7领路径段，8选下一格，9检查到位，地形影响速度。 | 需要对照逐帧坐标、占用和到位发布时点。重制已有按场景选择移动路径的分支。 | [battle_unit_movement:9](battle_unit_movement.md#L9) · [school_sortie_session:539](../prototype/sim/school_sortie_session.gd#L539) |
| F16 | 巡逻与增援 | 实测 | 局部接入 | T0041按十个计时器触发两组增援，人物出场须承接实际阵营和位置。 | MAP41有十人样例。增援批次、巡逻与动态选组仍需跨图对照。 | [school_november_forty_one:7](school_november_forty_one.md#L7) · [school_sortie_session:938](../prototype/sim/school_sortie_session.gd#L938) |
| F17 | 开场脚本预检 | 实测 | 局部接入 | T0005首次检查后由4549D0重新绑定同一子段，程序计数归零，清预检查标志。 | 有独立原版执行和开场投影。其他场景是否都遵循同一预检路径待核。 | [school_script_preflight:5](school_script_preflight.md#L5) · [school_script_opening:5](school_script_opening.md#L5) |
| F18 | 对话计时 | 实测 | 局部接入 | 4CCB90先保存计数加一，再用旧值比较，限值30在第31次解除等待。 | 原版有边界记录。章节解释器直接跳过12，战术对话需另查等待与世界暂停之间的联动。 | [school_vm_panel:7](school_vm_panel.md#L7) · [school_ybc_player:270](../prototype/sim/school_ybc_player.gd#L270) |
| F19 | 友方光墙 | 实测 | 局部接入 | 首战三段光墙角色号均为411。友方能穿行，目标被占用时另分配落脚格。 | 已有透明度和通行记录。其他阵营的可穿行性、破坏后占用变化尚待核。 | [sortie_light_wall:3](sortie_light_wall.md#L3) · [sortie_light_wall:7](sortie_light_wall.md#L7) |

## G 数值、技能与事件

| 编号 | 机制 | 原版证据 | 重制判定 | 规则或待解入口 | 接入边界、差异与核对点 | 证据 |
|---|---|---|---|---|---|---|
| G01 | 战术随机数 | 实测 | 局部接入 | 467E00先取旧状态高16位并掩至32767，再以48D159E1乘加1按32位回绕。 | 重制有相同生成器。取数者、取数次数与先后仍会改变结果，另分授课和掉落随机源。 | [battle_hit_damage:13](battle_hit_damage.md#L13) · [school_native_battle_rng:1](../prototype/sim/school_native_battle_rng.gd#L1) |
| G02 | 物理命中 | 实测 | 局部接入 | 命中余量扣地形修正的回避和掷值。有回避时低于5走暴击路径，至少95或余量为负会落空。 | 原版基础样本已跑。需按同一输入核普通、强制分支及边界，旧早期笔记只作线索。 | [battle_hit_damage:13](battle_hit_damage.md#L13) · [battle_mechanics:119](battle_mechanics.md#L119) |
| G03 | 伤害打包 | 实测 | 局部接入 | 物理威力含浮动，扣地形修正装甲。48AC90将低16位取负写入有符号短值，后续再消费。 | 打包、命中分类和生命变化分三处核。大数溢出在常规战果中不易暴露。 | [battle_hit_damage:15](battle_hit_damage.md#L15) · [battle_hit_damage:18](battle_hit_damage.md#L18) |
| G04 | 魔法与固定效果 | 静态 | 待核 | 4826F0考虑魔抗、修正与减项并保底1，482810直接取威力和浮动。 | 需核实际调用所选分支、浮动为零和不同目标类型的处理。 | [battle_mechanics:137](battle_mechanics.md#L137) · [school_sortie_session:1278](../prototype/sim/school_sortie_session.gd#L1278) |
| G05 | 属性与技能修正 | 静态 | 待核 | 48A380和48A730分别按模式计算威力和命中，4DEAF0另有等级修正。 | 模式表与重制场景提供的技能子集尚未逐号、逐等级配对。 | [battle_mechanics:151](battle_mechanics.md#L151) · [battle_mechanics:173](battle_mechanics.md#L173) |
| G06 | 恢复与资源 | 静态 | 局部接入 | 492C20恢复量由基础值和属性比例组成，恢复和MP各有事件入口。 | 48号技能在一月分支有20次恢复记录。自然恢复、倒下和满值溢出的交互待核。 | [battle_mechanics:179](battle_mechanics.md#L179) · [sortie_skill_visual_coverage:30](sortie_skill_visual_coverage.md#L30) · [school_sortie_session:1100](../prototype/sim/school_sortie_session.gd#L1100) |
| G07 | 附加状态 | 静态 | 待核 | 492320与492680按攻击者等级五档选概率，命中后经4902E0施加并显示消息。 | 未逐状态核叠加、覆盖、消退和跨层清除。需查状态更新与显示的先后。 | [battle_mechanics:191](battle_mechanics.md#L191) · [battle_combat_aftermath:7](battle_combat_aftermath.md#L7) |
| G08 | 事件队列 | 实测 | 局部接入 | 512槽事件池通过链表排队，物理、MP、恢复分别入队，493450统一消费。 | 受击8和9号请求还要在后续单位更新处理。需核并发事件顺序及池满时行为。 | [battle_mechanics:185](battle_mechanics.md#L185) · [battle_combat_aftermath:15](battle_combat_aftermath.md#L15) |
| G09 | 技能命令 | 静态 | 局部接入 | 装备状态、MP、角色状态、目标类别和动作资源共同限制施放。 | 当前通用个人指令为11、20、29、31、57、59，2、48、55、75另走一月分支。装配名单与可发令名单不完全相同。 | [school_sortie_session:116](../prototype/sim/school_sortie_session.gd#L116) · [school_sortie_session:1143](../prototype/sim/school_sortie_session.gd#L1143) · [sortie_skill_visual_coverage:36](sortie_skill_visual_coverage.md#L36) |
| G10 | 施法与效果 | 静态 | 局部接入 | 611538的612行中73行显式引用效果。施法、释放、目标同步和命中分别取值。 | 无显式引用仍可能有动作或通用命中光。空图层仍可能发布事件，需对照时点。 | [sortie_skill_visual_coverage:3](sortie_skill_visual_coverage.md#L3) · [sortie_skill_visual_coverage:27](sortie_skill_visual_coverage.md#L27) |
| G11 | 倒下和移除 | 实测 | 局部接入 | 4799C0登记死亡，46BA10移除，475370切换后续状态。击破、贡献、倒下分别累计。 | 连续原版样本已验证。倒下占用、清队列与同帧胜负的先后还需同输入核对。 | [battle_lethal_combat:7](battle_lethal_combat.md#L7) · [school_battle_settlement:10](school_battle_settlement.md#L10) |
| G12 | 死亡与战绩 | 实测 | 局部接入 | 击破、贡献、倒下按有符号范围累计，溢出时保留旧值。 | 场景5按已知敌人给贡献设上界，尚未覆盖分母越界情形。 | [school_battle_settlement:10](school_battle_settlement.md#L10) · [school_battle_settlement:15](school_battle_settlement.md#L15) |

## H 关卡、终局与地下城

| 编号 | 机制 | 原版证据 | 重制判定 | 规则或待解入口 | 接入边界、差异与核对点 | 证据 |
|---|---|---|---|---|---|---|
| H01 | 目标分派 | 静态 | 局部接入 | 432100检查脚本忙和网络门，先做单位统计，再用场景号选择目标函数。 | 多个场景可共享函数，同一地形也有不同场景。附表并列常规、共用出口和默认断言。 | [432100:19](../analysis/decomp_all/432100.c#L19) · [432100:224](../analysis/decomp_all/432100.c#L224) · [battle_terminal_selection:5](battle_terminal_selection.md#L5) |
| H02 | 场景4优先级 | 实测 | 局部接入 | 433720先看敌方存活，再查经过时间和伤亡。工作模式经167、8、166、11和19处理。 | 早期用声明时间，后有真实世界计时样本。需核与脚本同时触发时的优先级。 | [battle_terminal_selection:5](battle_terminal_selection.md#L5) · [battle_live_terminal:5](battle_live_terminal.md#L5) |
| H03 | 场景5事件位 | 实测 | 局部接入 | 4337F0中3号归己且未置位先发事件20，后续才按11号状态、据点、时间和清场顺序判结束。 | 有条件投影和实战结果。事件请求、剧情完成与结束标志应分开比较。 | [school_scene5_conditions:8](school_scene5_conditions.md#L8) · [school_scene5_progression:1](../prototype/sim/school_scene5_progression.gd#L1) |
| H04 | 护送与祈祷 | 实测 | 局部接入 | MAP10沿六个停靠区触发对话与增援。MAP13由434300处理三块石板祈祷和阵营限制。 | 试玩有护送和三石板完成样例，反向顺序与中断路线尚未穷举。 | [school_sortie_continuation:82](school_sortie_continuation.md#L82) · [m3_battle_map_coverage:30](m3_battle_map_coverage.md#L30) |
| H05 | 要塞和撤离 | 实测 | 局部接入 | MAP14检查破门和撤离。MAP15在36000内撤离按伤亡分1或2，超时为3。 | 连续转层样例可用。破门、区域事件、队伍生存和换层需共同成立。 | [school_dungeon_chain:13](school_dungeon_chain.md#L13) · [m3_battle_map_coverage:30](m3_battle_map_coverage.md#L30) |
| H06 | 四塔六泉 | 实测 | 待核 | MAP16先检查四塔，再看六泉和本层伤亡。缺泉时评级3。 | 既有三层实战末层全灭，四塔胜利路径尚缺完整回放。 | [school_dungeon_chain:15](school_dungeon_chain.md#L15) · [m3_battle_map_coverage:33](m3_battle_map_coverage.md#L33) |
| H07 | 城堡与参战选择 | 实测 | 局部接入 | 任务18可参战或不参战，两路均能到7/3，场内另有城堡和增援次序。 | 试玩已有战败、胜利和不参战记录。默认新局无法连续进入该月。 | [m3_battle_map_coverage:35](m3_battle_map_coverage.md#L35) · [school_native_departure:25](../prototype/sim/school_native_departure.gd#L25) |
| H08 | 救援与治疗 | 实测 | 局部接入 | MAP21涉及治疗与胜负边界，MAP24有救援和双首领退场，战后另有三次入队。 | 各有路线和局部条件核对，尚缺全套结果与人物副作用交叉比对。 | [m3_battle_map_coverage:37](m3_battle_map_coverage.md#L37) · [m3_battle_map_coverage:40](m3_battle_map_coverage.md#L40) |
| H09 | 冒险44同操作 | 实测 | 已见差异 | 既有19人原档对照，原版击破14、经验320592。 | 重制击破9、经验324144，返校3000字段中19项不同。上次结果需在当前寻路试点上复验。 | [m3_battle_map_coverage:135](m3_battle_map_coverage.md#L135) · [m3_adventure44:269](m3_adventure44.md#L269) |
| H10 | 连续场景 | 实测 | 局部接入 | 6AD1D0每场景42字节，后继为正时经4536C0检查继续条件，负一时453890合并。 | 14至16、37至40、48至68三条链有记录。层间累计贡献、倒下与生还名单分开传递。 | [school_dungeon_chain:11](school_dungeon_chain.md#L11) · [school_dungeon_chain:17](school_dungeon_chain.md#L17) · [m3_battle_map_coverage:125](m3_battle_map_coverage.md#L125) |
| H11 | 四层迷宫 | 实测 | 局部接入 | 任务37在13/5进入场景37至40，对应地形72至75。前三层共用T0037，末层转T0040。 | 已有学校接续和末层撤离样本。每层脚本、地形、场景号须分别追踪。 | [m3_adventure37:5](m3_adventure37.md#L5) · [m3_battle_map_coverage:131](m3_battle_map_coverage.md#L131) |
| H12 | 二十一层迷宫 | 实测 | 局部接入 | 任务48也在13/5开放。前20层共用T0048，依场景号选目标、增援坐标和间隔。 | 试玩20人出发、2人生还，逐层交接并返校。一次路线不覆盖全部随机位置。 | [m3_january_abyss:3](m3_january_abyss.md#L3) · [m3_january_abyss:11](m3_january_abyss.md#L11) |
| H13 | 非学校场景 | 静态 | 待核 | 432100对150单列，对151至154及199另分派，384等高号有共用出口。 | 网络选图表只说明存在指针。尚需查实际可选菜单、隐藏条件和是否只作测试。 | [432100:25](../analysis/decomp_all/432100.c#L25) · [432100:224](../analysis/decomp_all/432100.c#L224) · [m3_map_routes:44](../devtools/m3_map_routes.py#L44) |
| H14 | 主动撤退 | 实测 | 局部接入 | 原版首战通过通知、申请和确认撤退后回标题，与战败进入战果是两条出口。 | 默认首战仅在活动阶段允许申请。通用窗口另允许开场、通知和事件阶段。各关确认后的去向需分开核。 | [original_new_game_implementation_map:13](original_new_game_implementation_map.md#L13) · [original_player_april:27](original_player_april.md#L27) · [player_first_battle:74](../prototype/ui/player_first_battle.gd#L74) · [player_sortie_battle:612](../prototype/ui/player_sortie_battle.gd#L612) |

## I 战果、成长与周目

| 编号 | 机制 | 原版证据 | 重制判定 | 规则或待解入口 | 接入边界、差异与核对点 | 证据 |
|---|---|---|---|---|---|---|
| I01 | 评分与时间 | 实测 | 局部接入 | 场景5取108000减剩余，耗时不超过18000、36000和更长分三档。 | 未激活敌人、召唤物、参与者计数另有条件，不能把本场阈值用于全部任务。 | [school_battle_settlement:11](school_battle_settlement.md#L11) · [school_battle_settlement:1](../prototype/sim/school_battle_settlement.gd#L1) |
| I02 | 点数包 | 实测 | 局部接入 | 4BBD40按参与数、班级关系均值等计算点数，人数1到3取相同加成索引。 | 有单场和多人核对。高贡献、不同班级排列及异常边界另核。 | [school_battle_settlement:12](school_battle_settlement.md#L12) · [m3_battle_map_coverage:35](m3_battle_map_coverage.md#L35) |
| I03 | 战利品 | 实测 | 已见差异 | 事件位选掉落组，4BCA40按权重抽取。原档记录物品状态。 | 首战返校档曾分别差6和10字节，集中于随机掉落和技能状态。两局随机输入不同，尚不能归因于抽取算法。 | [character_growth:246](character_growth.md#L246) · [original_player_flow:33](original_player_flow.md#L33) |
| I04 | 分阶段确认 | 实测 | 局部接入 | 4BBCC0先等级道具再点包，本轮确认后4C00C0应用成长，总战果确认且MVP就绪后发布履历等。 | 现有阶段化结算可查。重读、中断和重复确认需保证每阶段只写一次。 | [school_battle_settlement:14](school_battle_settlement.md#L14) · [school_battle_confirmation:1](../prototype/sim/school_battle_confirmation.gd#L1) |
| I05 | 有向关系 | 实测 | 局部接入 | 4BF9E0分待命、同班、师生及场次评级按序更新。待命对参战者减1，反向不对称。 | 既有授课和战后确认对照。关系又会影响下次班级均值。 | [school_course_confirmation:19](school_course_confirmation.md#L19) · [school_battle_settlement:27](school_battle_settlement.md#L27) |
| I06 | MVP | 实测 | 局部接入 | 4C00C0按班和槽只用严格更大的正值替换候选，同分取先。4C1AA0将普通次数限制在0到5。 | 无正候选与特殊分支待核。MVP对白脚本的存在不证明每个候选均能触发。 | [school_battle_settlement:28](school_battle_settlement.md#L28) · [school_battle_confirmation:1](../prototype/sim/school_battle_confirmation.gd#L1) |
| I07 | 归队与资格 | 实测 | 局部接入 | 任务41后072把离队角色按个人记录重新加入，再处理资格、技能和装备。 | 试玩有归队记录。新生、已离队者、重复添加三条路径需分别比较。 | [school_november_forty_one:15](school_november_forty_one.md#L15) · [school_postbattle_return:7](school_postbattle_return.md#L7) |
| I08 | 结局选择 | 实测 | 样本吻合 | 4D1560只比较成员1到11的有符号个人消费，严格大于才替换，平局保留先者。 | 受控输入可选097A至K。另有真实购买改变结果的样例，不能把成员12纳入比较。 | [m5_endings_and_cycles:9](m5_endings_and_cycles.md#L9) · [school_ybc_player:285](../prototype/sim/school_ybc_player.gd#L285) |
| I09 | 章节097L | 静态 | 待核 | 097L文件可独立解读，已核的消费选择器仅返回1到11。 | 自然进入条件或是否未用尚不清楚。目录中有该章不能证明存在第十二条可选结局。 | [m4_story_acceptance:17](m4_story_acceptance.md#L17) · [4d1560:1](../analysis/decomp_all/4d1560.c#L1) |
| I10 | 新周目继承 | 实测 | 样本吻合 | 角色1至44的七能力向下取整减半，反查成长池再算等级。清个人消费，300项评级置5，360项物品按位保留。 | 四至五周目样例在4/1重读，198356字节整档相符。其他周目与异常名单未穷举。 | [m5_endings_and_cycles:20](m5_endings_and_cycles.md#L20) · [m5_endings_and_cycles:28](m5_endings_and_cycles.md#L28) |
| I11 | 旧学年档导出 | 实测 | 局部接入 | 原档带角色记录。旧重制学年档另靠操作序列重建毕业状态。 | v40有1700步冷重放记录，未保存的原始字段需区分初始化来源。 | [m5_endings_and_cycles:32](m5_endings_and_cycles.md#L32) · [m5_endings_and_cycles:34](m5_endings_and_cycles.md#L34) |
| I12 | 模组与存档隔离 | 静态 | 局部接入 | 重制扩展功能，单列以免计入原版机制缺口。 | 试玩可替换技能名和部分行走规则，按包摘要分槽。默认学校没有对应工具栏。 | [m6_mods:7](m6_mods.md#L7) · [m6_mods:11](m6_mods.md#L11) · [school_playground:166](../prototype/ui/school_playground.gd#L166) |
