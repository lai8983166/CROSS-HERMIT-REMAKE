# 全游戏机制清单 · 第四版

2026-12-12 · 繁中安装版 · 代码基线 `a033bd4a` 加当前工作区 · [打开离线筛选页](game_mechanisms.html)

**本版回答原版会不会走到这些位置。** 在这份繁中安装版里，E12、E13、E16 共用的 40 段均未从所查常规路径触发。7 个候选本体都没有找到自然调用。两项寻路规则在细格分支有可执行的对应实现，应计入 F12、F16。459 个地址里找到 1 个原生启动入口和 13 个被启动内存指向的函数，没有据此新增独立玩法。130 项保留原编号，最新判断以逐项表和离线页为准。

[三项复核](game_mechanisms.html) · [七项对照](game_mechanisms.html#activation) · [459 逐函数证据](game_mechanisms.html#residual) · [装载调用](game_mechanisms.html#loaders) · [400 条场景记录](game_mechanisms.html#reload) · [40 段的两路分支](game_mechanisms.html#paths)

## 第四版 · 三项异常记录如何触发

| 项目 | 在这版原程序中的判定 | 能改变判定的证据 |
|---|---|---|
| E12 异常段边界 | T0080 和 T0082 中 7 段不在对应场景目标的选择集合，15 段没有匹配的地图事件。T0090 的 18 段在更早的常规选包环节就断开。合计 40 段 | 出现新的场景来源、事件重映射，或能给出首次选包、组、段及脚本地址的原版记录 |
| E13 短 30 | 9 段各有两条。即使从段首强制进入，条件跳转经 55 到 19 清理。顺序执行先到参数不足的 100，按声明长度假想续读也会经 11 跳到末条，绕过全部 18 条 | 中段入口、另一版本解释器或运行时改派证据。未执行越界读取 |
| E16 短 148 | 9 条独占段在强制装入后确实能到处理器入口。剩余一条在 T0080 的 0/10 末尾。跳转分支在 +3C 清理，顺序分支在 +20 先遇短 100，+2C 的 11 才能跳到 +10C | 有效参数的真实来源或能直接指定该段和 PC 的上游。当前不足以认定正常战果写入或 END |

**先区分索引、回读号和包名。** [4DA8E0](../analysis/decomp_all/4da8e0.c#L15)按 `6AD1D0 + 42 × 索引` 读取场景号和后继。[454FA0](../analysis/decomp_all/454fa0.c#L19)用回读号查 `60BC78`。对 400 个索引分别运行原版装载函数，回读后命中三包的次数为 3、6、29，恰与原包表同数，命中的索引却不同。例如 183 回读 80，180 回读 0。只有 80、82/83，以及 81、90–97、99 共 13 项同时保留原号并选中相应包。其余别名也纳入来源检查。

| 来源 | 查到的路径和门槛 |
|---|---|
| 学校、联机及后继 | [学校出击填表](../analysis/decomp_all/4a6a10.c#L65)经 `7A5308` 交给[出击](../analysis/decomp_all/4b8ff0.c#L22)。100 模板含 66 个零轮、34 个单轮。把关闭的 12、19、42、43 和场景为 0 的 23 也算进去，再合并 20 个初始联机槽，得到 50 个起始索引。沿[正数后继](../analysis/decomp_all/4536c0.c#L55)展开至 75 个，命中三包 0 个。400 条记录没有正后继指向其余可选中三包的索引。联机 108 使用 MAP80 地形，选包却是 T0008 |
| 联机槽 73 | **更正第三版。** [44BD70](../analysis/decomp_all/44bd70.c#L17)复制表，[44BE10](../analysis/decomp_all/44be10.c#L22)会合入全部 128 槽。将两张表清空后逐个只置一个标志，128 次都只开对应槽。[默认解锁](../analysis/decomp_all/4e1ca0.c)只开 0–10，表本身还开 64–72。262 份脚本边界内未见 156/157。人为调用 [4E3170](../analysis/decomp_all/4e3170.c#L16) 置位 73 后实测槽可开，取出 199，装载读回 96。若走[联机编号检查](../analysis/decomp_all/448a30.c#L53)，`448BA8` 不等进入 `448BCC`。把全部关闭槽放开也只多这一个索引。未据此认定 199 或 T0090 可玩 |
| 体验版菜单 | 任务 2 经 `49E315`、[460040](../analysis/decomp_all/460040.c#L31)、[460130](../analysis/decomp_all/460130.c#L25)、`59B0E4` 和 [460300](../analysis/decomp_all/460300.c#L16) 到[选项 1](../analysis/decomp_all/460410.c#L23)，确有装载 80、请求任务 16 的代码。64 处常量请求中唯一请求 2 的是 `451841`，须在[战后](../analysis/decomp_all/451670.c#L51)满足 +31 不为 1、场景为 82 且 [5FF720 为 −1](../analysis/decomp_all/451670.c#L108)。另一个变量请求的 8 个已知加载来源不产生新值 2。通常标题走[任务 1](../analysis/decomp_all/45ecc0.c)，未找到首次进入这条教学路径的来源 |
| 另两套体验版和回放 | `461B39` 写 80 后 `461B42` 立刻改为 9，[实际载入 9](../analysis/decomp_all/461a70.c#L41)。另一份[选项 4](../analysis/decomp_all/463250.c#L39)确实加载 80。未见 461690、462E70 的直接来调。回放模式另有[整块读回](../analysis/decomp_all/4968b0.c)，见 A15。没有把自制回放、任意改档、外部脚本、旧版本或未观测的动态回调归入常规入口 |

**再查组和子段。** [432100](../analysis/decomp_all/432100.c#L208)分派到 [436500](../analysis/decomp_all/436500.c#L35) 或 [4327E0](../analysis/decomp_all/4327e0.c)。用原指令从该分派起跑，80 到共享旗标读取，82、83 到相同目标函数。上述 10 个 T0090 同号场景均到 `43243C` 默认分支，停在断言前。若强行加载 T0090，[开场预检](../analysis/decomp_all/499da0.c#L104)仍可能先选异常的 0/1。目标断言、缺少地形配套文件都不能证明预检从未发生。

- 两包的通常入口为 0/1。80 的目标另选组 0 的 2–5。82、83 另选组 0 的 2–6、10。两者没有调用[通用终局分派](terminal_routes.md)的 454AB0、454AF0、454BB0。
- [跨格选择](../analysis/decomp_all/430400.c#L32)用组 1。MAP80 的 x=17–19、y=7–9 九格为事件 1，其余为 0。MAP82 全为 0。两包 16 个以 19 收尾的段中，34 个 8/11 目标均落在本段指令边界，无 9、14、15、172。四个 136 的子号都是 34。唯一 125 注册 0/3，且位于需要先选到的 1/2。未见从这些段把事件改到异常段的写入。
- 三包与 BIG5 副本一致。两个分派位置 `454A34 / 455276` 都调用 4CE460，`454D8B / 4552A5` 都调用 4CE8F0。没有看到按包切换旧编号。第三版的 35 次缺参前停和 5 次清理只描述那组受控输入。
- 第四版另跑 20 次。按原段头加载 10 个多条段，每段两次，只在 [4C23F0](../analysis/decomp_all/4c23f0.c#L24) 的 `4C2495` 控制首次比较返回 0 或 1。返回 0 时 10 次先到短 100，返回 1 时 9 次进 19 清理、1 次到短 129。未改 PC 或脚本字节。两边都没有执行短 30，探针在缺参处理器读取前停止。

## 七项候选 · 地址与规则分开判断

下表的七个原地址都只能确认隔离执行，未查到由常规游戏进入本体的路径。相关分支有各自的证据。[逐项筛选](game_mechanisms.html#activation)可以跳到旧版反编译导出，以及这次复核的每个地址。

| 候选 | 原版在用路径或相邻行为 | 清单处理 |
|---|---|---|
| 436850 | [436500](../analysis/decomp_all/436500.c#L41) 在场景 80 直接检查共享区 `8093C0` 的 bit 30。固定前一个条件，切换此位，从 432100 到 4365FA 两次得到 0、1，与单独调用该包装时一致 | D12 保留教学关内条件，未证实包装由游戏调用或教学能从普通标题启动 |
| 44F870 | [47D210](../analysis/decomp_all/47d210.c) 的 `47D335` 调用 [438AD0](../analysis/decomp_all/438ad0.c)。[区域路线](../analysis/battle-region-routing-source-v1-20261024.json.gz) 5/5、[路线准入](../analysis/battle-route-admission-source-v1-20261024.json.gz) 16/22 确认进入细格直达。必须整段可通才写终点 | F12 已确认另址规则。粗格查询本身仍在用，5 条路线中有 4 条经过 44F1E0 和 44F680 |
| 44F940 | 原版 475700 的两张表均可由行为 23 进入[自由巡逻](../analysis/decomp_all/4771d0.c#L63)。`47733D` 调用 [438BA0](../analysis/decomp_all/438ba0.c)，走到边界或阻挡前的最后一格。另见[行为分支](../analysis/decomp_all/47e680.c#L132)的 `47EA87` | F16 已确认另址规则。两张表各三种转向，从行为分派起跑的 6 次全部经过细格函数，均未进入粗格候选。另有[第二战巡逻记录](map02_patrol.md) |
| 44F460 | 短链长度为 1、2 时，候选都写 2 点，[438610](../analysis/decomp_all/438610.c) 分别写 0、1 点 | 不套用候选计数或 101 点边界 |
| 4A2700 | [课程解锁](../analysis/school-course-unlock-v1-20261006.json) 15 例共 31 步均执行 [4A2BA0](../analysis/decomp_all/4a2ba0.c#L49)，15 步经 [4A24A0](../analysis/decomp_all/4a24a0.c#L16) 头插。计数字段的 9 个 REA 引用没有补出反向移除路径 | B07 保留插入。隔离移除在空表令计数变 −1，未见常规触发 |
| 4A28D0 | [4A8B50](../analysis/decomp_all/4a8b50.c#L19)按教师 ID 减 101 取组，[4A2980](../analysis/decomp_all/4a2980.c#L34)扫描全部 100 行。[教师移动](../analysis/school-teacher-movement-v1-20261006.json) 52 个案例的移动和整理阶段分别有 30、46 个案例经过两者。合成输入中教师 102 的组计数置 0，第 100 行有效时仍列出，屏蔽或停用均跳过 | B07 的列表按有效标志筛选。候选反复读同一行，不能替代这段逻辑 |
| 4E3290 | [办公室返回](../analysis/workroom-return-v1-20261002.json) 4 例均到 [49F6C0](../analysis/decomp_all/49f6c0.c#L54)，新闻计数均为 24。新闻算月×5+周−1，开课算月×6+周。候选的月×5+周有 60 个比较点，未见外部写回 | E09 保留两套周序，无依据添加 60 个事件 |

**两项寻路为何可以认定同规则。** 逐条比对直达、按方向搜索、通行检查和辅助寻址四对函数，分别为 69、112、158、40 条指令。除配对调用、字段位置 `+0C/+40/+44/+A8 → +14/+48/+4C/+B0` 和方向表地址外，要求指令一致。两份方向表逐字节相同。在 7×7 合成地图上，分别组合 8 个方向、无阻挡或第 1–3 格受阻、地形或占用、是否避让，各做 128 对。每对均比较返回值及全部 236 字节路径包，并检查成功时的终点。这是原版两套函数之间的比较，未检验重制实现。

## 459 个函数的漏项检查

**先核对反例。** [启动原始记录](../analysis/school-crt-init-probe-v2-20261022.json.gz)有两轮，每轮四个截面来自独立进程。八份代码区都与本次镜像一致。两次 EIP 在 [5713C0](../analysis/decomp_all/5713c0.c) 首指令前，函数内 `5714E1` 调用 49DD70，另两个截面在该主函数入口。将第三版的「异常筛选」更正为 CRT 启动入口。静态引用为空本身不足以判死代码。

| 互斥分类 | 数量 | 复核结果 |
|---|---:|---|
| 原生入口 | 1 | 5713C0 由启动截面确认 |
| 冷启动表槽 | 13 | 12 个函数在八份数据中均被 `75E450–75E4F0` 范围的相应槽指向，本体调 541E46 后经相应槽转移。另有 5858E0 在六份数据中被 `761B98–761BAC` 六槽指向，到主函数截面已经替换。表中有地址不证明函数执行过 |
| 另址同规则、其他候选 | 2 + 5 | 见七项对照 |
| 重复目标 | 1 | 437280 与 4373A0 逐条相符，直接调用也一致。199 的选择和回读另受 H13 限制 |
| 其他游戏辅助与诊断 | 21 | 14 个辅助、7 个诊断。六个另有同形函数，逐个核验发现常量、字段或调用目标不同。例如 48F150 传 414h，48F100 传 412h。4963D0 读 +117C3C，4577F0 读 +117F20 |
| 仅静态线索 | 416 | 保留逐条用途与原分类，包括引擎、库、空壳及附加段。8 个附加段待定项仍缺具体用途，未归入确定的运行库 |

**引用与执行分四步核验。**

1. 固定第三版的地址集合。REA 第一轮以全部 5,927 个导出作种子，459 个函数的汇编哈希与第三版相同，均未查到调用方或引用。第二轮不预先加入这 459 个，用其余 5,468 个作种子重新查询 459 个地址的引用，仍未命中。
2. 允许其余每个导出成为起点，跟进直接调用、长短跳转、连续执行、已解跳表和可读静态指针。遍历 519,863 个指令起点，命中 501 个已解分派点，与 459 个函数的 23,638 个指令起点无交集。尚有 3,475 个未跟进的间接位置，含外部接口。116 个函数有结构相近者，不能仅按形状合并。
3. [逐条列出同值来源](game_mechanisms.html#values)。81 个绝对值、35 个入口 RVA 和 1 个相对位移共 117 处，含 26 个自身跳表槽、30 个位于指令内或跨指令的数字、5 个单位模板字段、54 个数据同值和 2 个未确定解码边界的位置。唯一相对命中 `54AE68 → 54BB26` 起于 `54AE66` 的 LEA 位移字节。4E3290 内部的 5 个数来自[单位记录](../analysis/decomp_all/4da450.c#L24)偏移 +6。436850 的 RVA 位于 `428DD0` 的两条压栈指令交界。
4. [固定地址检查](game_mechanisms.html#fixed)有 46 个函数的操作数落在 `7A2988–80DFFF`。仅 4A2700 与 [459450](../analysis/decomp_all/459450.c#L42) 直接写到其中 `80A3A0` 之前的区间，分别对应课程移除和手选战果。后者有显式按键提示并清理单位记录，未见一般结算进入。此筛查不涵盖对象指针、间接写入或被调函数的副作用。

因此，459 项中 **14 项有启动入口或指针证据，445 项仍缺本体的直接上游证据**。没有从中确认额外独立玩法。未覆盖的间接调用、其他发行版、回放载荷和未观察到的运行状态都保留为未知。现有结果不能证明机制已全部穷尽。

## 第三版记录 · 六项与 840 个入口

以下保留第三版当时的受控输入和名单，H13 已按本版复核更正。三项脚本和七项候选的最新判断见上文。

### 第三版的六项结论

| 项目 | 可以复核的行为 | 还缺什么 |
|---|---|---|
| A15 原版回放 | `4511DB` 构造内层对象，`+190 + 117C3C = +117DCC`。[两处调用](../analysis/decomp_all/496390.c#L14)均传 0。既有[启动报告](../analysis/school-tactical-startup-v1-20261009.json)中 initial、student9_waiting、fifth_class 三个含 startup_prefix 的案例均经过 496390 和 496490，写到 `[E117DCC,E117DCD)`，结束模式均为 0。单独传 0、1、2、255 时 [4963D0](../analysis/decomp_all/4963d0.c#L14)分别返回假、真、真、真 | 所查常规启动未开启。读写回放的实现仍保留，未证实玩家如何开启录制或播放。三例为历史隔离记录 |
| C08 个人菜单 | [六个按钮](../analysis/decomp_all/4aa320.c#L23)的第四个是区 2F，`625540` 记为 (278,10,75,19)，取 +198C 的位 0。`4A72C3` 查 `4A7C16`，按钮 1–7 依次写 11、12、7、8、维持、维持、13。状态 8 的[旧计数为 30](../analysis/decomp_all/4a6f90.c#L111)才转 9 并置共享标志 1。已存在的 [4B8D50](../analysis/decomp_all/4b8d50.c#L2) 驱动个人页，区 1F (9,719,197,42) 读取 +1990 位 0，[退出](../analysis/decomp_all/4b5fc0.c)置 2，淡出清 0 后校务回 2 | 普通个人页不依赖状态 10。命中框、按钮返回值分派、计数 29/30/31 分段验证，未实跑完整 UI。另有 `MENU006+264 → MM001+148 → KOJINMAIN` 文件链。进入状态 10 或菜单链的初始请求仍未查到 |
| E10 脚本来源 | `439E30` 的 65 个调用点中 64 个直接传常量，没有 22、24。仅 `4D1B0B` [读返回字段](../analysis/decomp_all/4d1a80.c#L27) `7E0F04`，-1 不请求。8 处 `4CE210` 载入，CH001/2/3 返回 8、9、7 或 18，MM001、MVP 和动态路径传 -1，MENU001 传 22。[7F 保留旧值](../analysis/decomp_all/4ce560.c#L32)，不能凭此产生新的 22。命令行路径保存与初始请求 0 分开 | 22 能回到自身，未见首发 22 或 24。CH001–3 与 MVP 沿 15/172 覆盖 150 份含 132 章。另放入 MM001 新增 26 份，再放 MENU001 新增 30 份含 21 章。8 份资料池。HATUBAI、MAP、FUNCTIONEXP 仍悬空，MAP+A8 的 SHITUMU.YBC 在当前目录缺失 |
| E12 异常段 | 从原始段头加载、清工作区、开预检，逐步执行至首次缺参或清理。30 个单条段分别停在 148×9、137×9、129×12。10 个多条段中 4 个先到短 100，1 个到短 129，5 个先到长 8 的 19 清理。**35 段缺参前停，5 段进入清理** | 这是当前解释器处理指定输入的结果。未执行越过记录边界的读，未推定真实游戏崩溃或资源必然废弃 |
| E13 短 30 | 18 条分布于 9 段。这组输入均没到达。每段以首条短 30 向前 3 条为起点，连续 11 条与 T0080 组 1 子段 3 第 20–30 条长度及参数逐字节相同。旧序列 `42 43 47 30 42 43 47 30 23 12 20` 对照 `43 44 48 31 43 44 48 31 24 12 21` | 支持另一套编号的解释。没有运行时 30 改派 31 的证据，不能统一加一或跨记录读参数 |
| E16 短 148 | T0080 九个独占段与 T0086 同组同号的单条 19 整段只差编号。T0082 的九个独占段相同规律。T0090 的十二个单条段少一项段头，编号以后字节相同。T0080 组 0 子段 10 这次先在代码 +20 进入[需读 +0C 的 100](../analysis/decomp_all/42ca20.c#L22)，记录仅 12 字节，未执行到 +2C 的跳转 | 不能将长 4 的 148 当成可成功写入战果的指令，也不能直接当成 END。未发现常规选择该组 7–10 的证据 |

**多条段为何分流。** 首条 96 经 [42C720](../analysis/decomp_all/42c720.c#L24) 写系统槽，随后 [4C23F0](../analysis/decomp_all/4c23f0.c#L24) 以 0 和 1 比较。T0080、T0082 的条件 1 不成立。T0090 的条件 0 落在 [4C2060](../analysis/decomp_all/4c2060.c#L15) 的 1–6 之外，本镜像的栈填充值 `CCCCCCCC` 被当成真，组 0 子段 1 到短 129，其余五段经 55 到清理。该结果只适用于这份镜像。离线页给出每个停点的文件来源及代码偏移。

**事件入口也受地图和门控约束。** [496BC0](../analysis/decomp_all/496bc0.c) 初始化事件映射、开关与阵营掩码，[496E70](../analysis/decomp_all/496e70.c) 和 [496F10](../analysis/decomp_all/496f10.c) 检查。当前 MAP80 的 3,072 格中 9 格事件号为 1，其余为 0。T0080 的 0/1 在 +3F8 开 1，1/1 在 +28FC 关 1，1/2 在 +2E32 注册计时器 (0,0,3,600)，+2E46 关 2。按末条为 19 的段检查，未见 114/115 重映射或改格。MAP82 的 6,144 格均为 0，T0082 同口径未见 113–115、124、125。[场景分支](../analysis/decomp_all/4327e0.c)对 82/83 选择组 0 的 2、3、4、5、6、10。因异常段内部也有同号记录，不能反过来用其内容证明它自身能触发。

**H13 的修正影响 T0090。** 此段已按第四版更正。[联机表复制](../analysis/decomp_all/44bd70.c#L17)从 `6000B0` 读取两组各 64 个短整数，初始仅槽 0–10 和 64–72 非零。[选图](../analysis/decomp_all/44c0a0.c)还要检查开关，[合入标志](../analysis/decomp_all/44be10.c#L22)覆盖两组全部 128 槽，包括 73。槽 73 的名称号 69 指向「デバックシナリオ199」，开关为 0。即使单独取出编号 199，[4DA8E0](../analysis/decomp_all/4da8e0.c#L16) 也会从 `6AD1D0 + 42 × 199` 重读成 96，128 槽中只有这一项不一致。`448BA8` 比较不符进入[断言路径](../analysis/decomp_all/448a30.c)。原表 199 指 T0150，回读的 96 才指 T0090。[454FA0](../analysis/decomp_all/454fa0.c#L19)按当前场景号选包。[499DA0](../analysis/decomp_all/499da0.c#L104)要求非联机或 7F4504 非零才预检 0/1。此外，第三版旧场景表收录的 81、90–94、96、97 以及本次补查的 95、99 均指 T0090，在目标分派均进默认断言，未见学校或网络表直接选中。尚无 T0090 常规执行证据。

### 840 个入口分别是什么

固定 `72ce64b3` 的 840 个地址，重新请求每一项的 REA 汇编、调用方和交叉引用。「840函数」保留逐项的分类、依据、函数链接、原始查得的引用点、直接下游及上游等级。输入 `=436850` 可精确定位函数。点击来源数可查 652 条明细，包括被排除的同值。下表按函数体互斥归类，和上游计数分开。

| 按函数体归类 | 数量 | 判断边界 |
|---|---:|---|
| 规则候选 | 7 | 场景 80 条件、路径三项、课程记录两项、周历比较。尚未证明会由玩家路径执行 |
| 游戏辅助、游戏诊断 | 15 + 7 | 目标重复实现、当前场景字段、脚本循环、单项数值、路径取点，以及计时、字段打印和手选战果等 |
| 库签名 | 29 | 反编译导出有库匹配，含多重匹配。能看到异常、堆、浮点、字符和整数转字符串等，不保证每个符号命名准确 |
| 运行库候选、通用库候选 | 91 + 114 | 依据相邻签名、函数族和调用分组推断。未逐项匹配到具体库版本 |
| 引擎与通用辅助 | 183 | 图形、字体、设备、窗口、输入、配置、文件及常规对象辅助等。用途按组推断，保留接口和全局量核查 |
| 附加段表函数 | 299 | 256 个同型函数、两组各 20 个配对函数、10 条记录共用的 3 个目标。均核对取表指令及具体槽值 |
| 附加段辅助、用途待定 | 45 + 23 | 45 个按数据处理和位运算族初分，23 个标出局部操作、具体用途待查。尚未连到游戏任务 |
| 空壳或常量、边界冲突 | 26 + 1 | 无业务写回或固定返回。另有 411516 是 411290 内部位置，不能依导出名称单列输入机制 |

**[值得追的七项](game_mechanisms.html#candidates)。** 以下全部缺已证实的玩家入口，保留在候选表中，不增加原 130 项的缺失计数。

- [436850](../analysis/decomp_all/436850.c) 的 C 导出漏了布尔返回。`436874–436899` 在场景非 80 时返回 1，场景 80 时读 `4E2760(80,3,1)`。[场景 80](../analysis/decomp_all/436500.c#L58)写同一位。探针在 `8093C0` 单独置位验证只有 bit 30 通过。它读的是共享区，另两个包装 [4E21B0](../analysis/decomp_all/4e21b0.c) 和 [4E2440](../analysis/decomp_all/4e2440.c) 按场景取 `7F8020 + B0 × 场景`。两类写入不能混记。
- [44F870](../analysis/decomp_all/44f870.c#L20) 和 [44F940](../analysis/decomp_all/44f940.c#L28) 共用 [44F680](../analysis/decomp_all/44f680.c#L52)。在宽 7 的合成地图从 (1,1) 向右，x=4 受阻，前者向 (6,1) 直达失败，后者写 (3,1)。首步受阻均失败，全通均写 (6,1)。[44F460](../analysis/decomp_all/44f460.c#L45) 的点串另有边界。长 1 或 2 的前驱链写首点和目标，长 3 起反向输出节点。长 100 可附终点写到第 101 点，长 101 反而只写 100 点。以上是隔离输入结果。
- [4A2700](../analysis/decomp_all/4a2700.c#L16) 和 [4A28D0](../analysis/decomp_all/4a28d0.c#L16) 均用 `7AA9EA[g]` 的计数定位第 count 行，将 ID 与组号 g 比较，没有随循环索引前进。两者均 `RET 8`，只见第一个栈参数参与。读探针确认，后者在计数 3 且未命中时连续三次读第 3 行，对照命中时只读一次。前者无论命中与否都减计数，0 变 −1。命中时行内 +0、+1、+4、+6 取下一行，+2 取前一行，+8 不搬。后者未见外部写回。[4A2D60](../analysis/decomp_all/4a2d60.c) 另走 [4A2980](../analysis/decomp_all/4a2980.c#L36) 的组 0 列表整理。没有证据把异常移除行为当作正常课程规则。
- [4E3290](../analysis/decomp_all/4e3290.c) 的 C 导出看似空函数。REA 给出 466 条指令，`4E32A8` 起算月×5+周，按月 4–15、周 0–4 逐个比较并可提前退出。对总值 19–80 的 62 组输入逐次记录条件跳转，覆盖全部 60 个比较点。未见据此写入事件或请求任务。

**排除重复与诊断。** [437280](../analysis/decomp_all/437280.c#L17) 和 [4373A0](../analysis/decomp_all/4373a0.c#L17) 的目标判断主体相同。两计数均零写结果 1，否则 431890 成立或时间为零写 5。[459450](../analysis/decomp_all/459450.c#L19) 是带按键提示的手选战果路径。4936E0、493720、493760 经下游显示 ScriptTimer、Interval、ApTimer。另有 [4DB420](../analysis/decomp_all/4db420.c#L15) 与 [4DB470](../analysis/decomp_all/4db470.c#L15) 清缓冲后调用模式 1 的单项复制，和模式 0 的累加上限分支应分别核对。

**按上游另算。** REA 在 840 项中给出 304 项交叉引用，仅 2 项有调用方。独立扫描后，299 项有表槽，2 项有 FF15 间接调用，2 项有运行库跳转。其余 537 项仍缺这三种强关系。具体分布如下。

- `83AE0C` 按索引调用 `86E81C` 起 256 项，均引用 `874450`。`8230CD` 和 `8230F3` 使用 `872C00 / 872C50` 两表，`83AC67` 经 `872DB0` 复用前 20 项。`83EC96` 取 `872E80` 起 12 字节记录的首指针，10 槽共用 3 个目标。包含重复槽共 326 处。表存在只证明静态分派关系。
- 51 项有可从附近导出、函数序言、填充后或疑似返回后解码到的转移，9 项仅有相对位移候选。另 5 项见对象 +4 的回调地址写入，3 项见连续指针，1 项仅见压栈。尚未证明调用方本身能运行。
- 459 项在这次扫描中没有任何命中。其余 9 项仅有被跳过的路径、内部跳转、误报、区段相对地址或数据同值。`411511` 落在 `41150F` 的栈初始化指令中。`4273BF → 427514`、`459E1D → 459F98` 跳过所查调用点。没有命中也不能断言函数永远不可达。

扫描覆盖主代码及附加段中的 E8/E9、全镜像未对齐的绝对地址同值和 REA 返回的引用。未穷举计算地址、运行时复制后的函数指针或所有间接调用。辅助函数和库候选的归类是排查优先级，不能作为删除或免于验证的依据。


**影响重建决策的断点仍在四月第四周。** 默认入口能打完前三场。排课和后续校务另有试玩实现，起点直接设置成 4/4。两条路径没有在玩家自己的那份进度上接起来。即使把试玩的所有关卡都列为可玩，这个断点仍然存在。详见 A08–A14、B01、B09、D05。

## 第二版记录 · 23 项的当时判断

本节保留第二版的分组和证据范围。上方第三版已更新其中六项及 840 个入口，后文逐项表采用最新判断。

| 判定 | 条目 | 判断依据和限制 |
|---|---|---|
| 明确缺失 2 | A04、H13 | 网络入口未接同步消息，本地会话明确拒绝六个高号场景。与 A03 相关，不另推六个可玩关卡 |
| 已见差异 3 | F03、F04、G04 | 前两项是可见性表示、排序算法的差别。技能 29 的效果参数和取随机次数已有可构造的差异 |
| 局部接入 7 | B08、B18、C07、E11、F09、G05、G07 | 原版触发条件、分派或计算已能定位，重制仍按教师、技能、场景等子集处理 |
| 样本吻合 2 | D08、H06 | 四转五周目引用历史整档。四塔六泉在声明输入下的请求号与当前函数分支相符 |
| 常规未开 3 | D09、D13、I09 | 分别受模板存在位、场景目标分派、消费选择器限制。保留资源，不计作漏做的常规任务或结局 |
| 待核 6 | A15、C08、E10、E12、E13、E16 | 以下逐项列最后已知位置和需要补的证据 |

### 第二版的六项起点

| 条目 | 已定位到哪里 | 尚不能断言什么 |
|---|---|---|
| A15 回放 | 「字段写入」中唯一固定偏移字节写在 `4963B3`，该函数的两个 E8 调用点 `4516E0` 和 `465A6A` 均传 0。读写文件及回放校时逻辑仍在 | 未发现把模式设为 1 或 2 的玩家路径。还需排查整块初始化、地址别名或其它版本开关 |
| C08 个人脚本 | 校务字段 `+76C6` 有 19 个常量写点和 1 个寄存器写点，常量无 10。[寄存器来源](../analysis/decomp_all/4a6460.c#L27)只看到保留原值或取 6。主循环请求 9 同时创建编班与[个人任务](../analysis/decomp_all/4b8d50.c#L2) | 不能把能执行 MM001 的状态 10 当作打开普通个人面板的必要步骤。缺进入该状态的现场 |
| E10 文件来源 | [主循环的 C 导出](../analysis/decomp_all/49e2b0.c#L20)在间接跳转处中断。机器码 `49E304` 查 `49E4D3`，请求 22 在 `49E3F8` 指向 MENU001，请求 24 在 `49E413` 解析路径并于 `49E4A5` 加载。排除 MENU001 后有 132 章可沿静态文件边找到，另 21 章仅经菜单链可达 | 仍缺 22、24 的自然请求来源。HATUBAI、MAP、FUNCTIONEXP 未接到已知根。MAP 引用的 SHITUMU.YBC 在本次安装目录未找到，成因不明 |
| E12 异常段 | 三包共 40 段。按原始段头逐一绑定当前 VM，首指令 96 有 10 条，129 有 12 条，137 与 148 各 9 条。另将 PC 单独移到 9 个长 8 的 19 上，均进入 `4CE090` 清理 | 强制载入及指定 PC 没有证明真实关卡会选择这些段。仍缺自然触发时的包、组、子段、首次 PC 和取到的字节 |
| E13 短 30 | 18 条短记录都成对取参数 (7,30) 和 (8,30)。T0082 与 T0090 各自组 1 子段 2、3 对照 T0080 同组同号，从第 5 条起连续 26 条的长度和参数逐字节相同。17、12 等低号不变，19、29、30、42 分别对应常规的 20、30、31、43 | 支持编号表不同的解释。不能用 [30 的四参数处理器](../analysis/decomp_all/4c61c0.c#L18)硬读，也没有证据证明运行时会改派给[两参数的 31](../analysis/decomp_all/4c6330.c#L18) |
| E16 短 148 | T0080 的 9 个独占段在强制装载时进入 `4D0FB0`，探针在读取参数前停止。另一条是子段 10 的跳转目标。[场景 80 的目标函数](../analysis/decomp_all/436500.c#L35)明确预检组 0 子段 2–5 | 未看到该处选择 7–10。不要把短 148 当作成功写入战果或有效 END。还需查其他触发者及三包实际使用的解释器版本 |

### 会改变重建方式的几条规则

- **班级操作有同周顺序。** 将 4/3 代入 CH001 得 012。其首条记录 `+14` 是 144(117)。6/3 代入 CH003 才看到 145(117)。课 14–16 的日期与加入同周，课 13 在 5/2。周历页三列独立求值，提交前还要核对[开课检查](../analysis/decomp_all/4a5a60.c#L64)、强制冒险和实际教师名单。直接设为 4/4 的试玩样本无法验证整个链条。
- **出击工作区是派生数据。** 令 A1–A7 为按战备记录顺序、限制到 1–135 的七属性。按 [4B93C0](../analysis/decomp_all/4b93c0.c#L167)，HP 以 `3×A6+A1+A2+两项HP修正` 乘职业表 `+06` 再除 100，MP 以 `3×A7+A5+A4+两项MP修正` 乘 `+0A` 再除 100。按原有有符号短值语义限制到 1–999。当前[出击构造](../prototype/sim/school_sortie_units.gd#L46)中 MP 未计这两项。应在同一角色换职业、装卸后比较工作区，尚未量化所有组合的实际差额。
- **技能 29 要核到效果参数。** 单格、一个可选目标、第四属性 100、无地形和状态修正。从 `482B50` 的阶段 1 进入 `488BC0`，在 `46BEB0` 记录效果 3032，10 组输入得到 10–19，单目标消耗 4 次随机。重制[对应分支](../prototype/sim/school_sortie_session.gd#L1510)保留基础值 10，只抽延迟及两次偏移。另查 `484080` 可见固定值写法，本次路径未经过它。比较边界在效果入队前，不能直接外推实战最终 HP。
- **状态清除、覆盖和倒计时要分开。** [492320](../analysis/decomp_all/492320.c#L18)以第四属性的 31、51、76、91 分档，再按旧状态优先级查概率。实测旧状态 14，前两档门槛为 35、75，其余三档为 100，掷值必须严格小于门槛。48 例中 40 次清零整个 16 字节槽。另两例观察到冲突清旧，三例验证新优先级较低拒绝、相等或更高放行。清旧观察止于首次效果调用，之后的控制流按静态证据判定。

### 函数和分支还剩多少

本轮给 REA 的起点是已有 C 导出的地址。入口是否一致、是否被调用、是否属于某规则、是否移植等价分别判断。**地址全查过，不代表函数都读懂了。**

| 索引 | 本轮可复查的结果 |
|---|---|
| REA 调用 | 5,927 个地址首轮及补查合并后，5,925 个采用对应入口。最初无结果的 572560、576B40、57DE80、57E0F0 在缩小种子集后均可读，涉及浮点辅助。415570 位于 415530 内 `41556F` 指令中，单独强建会错位。837D03 仍落到 837CB6，原导出也报告重叠和坏指令。后两处排除出调用统计 |
| 调用关系 | 22,209 个不同 E8 位置逐条核对原字节与目标。576B40 和 576B57 共用 576B60 后的尾部，同一位置只数一次。另有 27,956 条条件跳转与 4,091 条间接调用记录，按函数累计。重点查询含 85 项调用方和 96 项交叉引用 |
| 线索分层 | 依次归类，正文直接提及 156 个、另有模块归档 1,088 个、文件名线索 192 个、直接调用方 2,480 个、其他指令引用 447 个、数据区同值 722 个、待找上游 840 个、入口冲突 2 个。数据同值可能只是常量。840 个中 233 个低于 `500000`，其余也保留，未按地址段判成无用函数 |
| 分支内容 | C 导出 506 处 switch，4,226 个 case 加 154 个显式 default。合并相邻空标签后得到 3,598 组。按文本优先级，153 组含断言、1,366 组含其它直接调用、274 组转标签、142 组空或跳出、429 组含返回、1,228 组含赋值、5 组在 589D40 调用字符串写入函数、1 组在 432100 只有共用出口标签。这是查找线索，不能推出每条分支的最终副作用 |
| 机器跳表 | REA 报告 555 个内存跳转位置，含 505 个索引跳转与 50 个单指针。索引跳转中 120 处先查字节重排。64 处位于复制辅助代码。408130 的表位于常真回跳之后，不能视为已进入。另有主循环 25 个请求、任务构造函数、虚表和首项的独立清单 |
| 补充跳表 | 在可执行节按本批三种寻址编码独立复扫，另得 45 处。`4D9DFC` 补回存读任务的内层六槽，另有 `537856` 经 `75E454` 跳至 `53ABC8` 后的八槽。`53780B` 经 `75E450` 到 `53AA3B` 的八槽已在 REA 表。其余新增为三组各 14 处错误码相关候选及 `58839D` 的 64 槽。未把原始字节匹配直接算作可运行机制 |

## 先看缺口

| 观察 | 当前证据 | 对重建范围的影响 |
|---|---|---|
| 默认学校与试玩分离 | [默认学级](../prototype/ui/player_school.gd#L174)只能看名单、翻页、存读、确认既定行程及周目操作。[试玩准备](../prototype/sim/new_game_school_session.gd#L87)直接设周数 | 将原档读入、班级编辑、个人页、账本、任务提交、结算、换周连成同一份可续状态，分别核 4/4、12/2 和 13/3 |
| 同一任务有多重门槛 | [原表](../analysis/decomp_all/4a17b0.c#L24)有 30 个模板通过基础字段检查，23 号首场景为 0。其余 29 项中[默认原档适配](../prototype/sim/school_native_departure.gd#L25)只覆盖 1、2、3、31、44，且要再核日期、名单、账本 | 24 项缺默认原档出击路径。试玩和战斗实现另计。45 张地形均有重制体验记录，其中含 2 张自定义演练 |
| 同操作有结果差异 | [任务 44 既有对照](m3_battle_map_coverage.md#L135)击破 14 对 9，经验 320592 对 324144，返校 3000 字段中 19 项不同 | 后继成长、技能和物品可能继承上游偏差。应先定位首次状态分歧，保留同存档同操作验收 |
| 规则强证据仍有价值 | [153 章已有 186 条路径](m4_story_acceptance.md#L10)，[四到五周目整档吻合](m5_endings_and_cycles.md#L20)，另有当前寻路试点 | 可保留原始脚本、映射、回放输入和已核样本。当前不宜先删除这些证据，也不能据此为全部玩法背书 |

**阅读方法。** 130 条按规则或玩家动作拆分，有上下游交叉。8 条「默认缺失」指默认新局或原档链缺该能力，另处可能有实现。3 条「明确缺失」分别为多人连接、同步消息和六种场景的会话入口，三者相关。8 条「已见差异」包括历史实测、数值路径、可见性表示和排序差异，不能直接按缺陷数解读。90 条「局部接入」受场景、日期、名单或证据范围限制。14 条「样本吻合」只对所列观察成立。7 条「常规未开」指原版在所查路径未接通。原先 3 条「待核」已按当前发行版和入口范围归入其中。条目内的未知条件仍按原样保留。这些计数不能换算成游戏完成率。

「实测」引用仓库既有原程序、隔离函数执行或对照记录，包含声明输入与受控分支。「静态」来自反编译、数据、分发表或当前源码。A14、I11、I12 等重制特有条目注明用途。本轮用 REA 和 Unicorn 复查原镜像，三套探针范围见复算。没有启动游戏、重跑整局或做原版与移植模块的双端差分。旧结果遇到工作区变化须重验。日期用内部月/周，13、14、15 月分别为次年一、二、三月。编号用十进制，原程序地址、脚本偏移和记录字段偏移用十六进制。

## 原始范围与未查明入口

| 范围 | 实际枚举 | 仍缺的证据 |
|---|---|---|
| 反编译 | [全量导出](../analysis/decomp_all)有 5927 个函数文件，1172 个在 30 个[已归类模块](../analysis/decomp_modules)中。300 个文件内含 506 处 switch、4226 个 case 标签 | 全部地址可筛。没有同名模块文件、没有直接来调、没有移植映射是三种不同情况。还存在间接调用、回调、编译器辅助和反编译警告 |
| 剧情与系统 | 安装目录 217 个独立 YBC，另有 175 份同名字节相同的 BIG5 副本。153 章全部 46374 行逐项匹配源摘要、偏移与编号。其他 ADV 4189 行、ALLRESULT 2643 行、YSTEXT 7664 行 | 以六个原生载入名及八份资料为根，按 15 和 172 追静态引用。三份未挂接，另有一处缺目标。是否从正常游戏进入须另证 |
| 战术脚本 | 45 个独立包及 45 份同名同字节副本。第一组 334 段、22377 条、57 种，第二组 61 段、2074 条、58 种 | 组 1 对应跨格事件入口。31 个未见 END 的段与 9 个 END 后仍有记录的段单列。静态记录不保证可达 |
| VM | [4CE8F0](../analysis/decomp_all/4ce8f0.c#L37)的 5–172 共 168 个槽，163 个直接处理地址已同[原映射](../analysis/ybc32_opmap.json)及原镜像调用核对。19 先行特判，另列 30 个等待分支。附表另保留 0–4 表外编号 | 当前六类代码区合计出现 94 种编号。标签只作检索。直接处理地址不能证明行为、副作用或调用时点已查完 |
| 其他分派 | 两张单位行为表并列 0–29。汇总场景配置、目标分派、后继、学校与网络引用共 126 个场景号，关联 45 张地形 | 未见两表引用的场景仍可能有教学、专用或调试入口。优先查 93、94、150 以上场景及控制器状态 |
| 学校 | 逐字段核对 100 个冒险模板和 100 个课程模板。课程中 1 项类别或键为空、51 项无教师标记、48 项有教师，返校计划白名单覆盖其中 44 项 | 13–16 依赖教师 117，入校与开课日期有交集，实际提交仍需查周内顺序。白名单是上界 |

**为何旧统计不同。** [旧脚本导出器](../tools/ybc32_disasm.py#L66)只接收四指针战术段并按首次 END 或文件边界停下。[肖像目录](../tools/school_retained_portrait_catalog.py#L14)只取第 0 组。这里按两组各自段头和代码结束偏移扫描，允许三指针段，逐文件比较指令起始地址。战术旧文本 24145 行，少录 324 个段内地址，另有 18 个地址不在本次边界内，故得到 24451。差异只涉及 T0080、T0082、T0090。YBC 旧文本 60879 行，其中 9 个 YSTEXT 地址在边界外，得到 60870。保留差额，未把尾部数据直接判作有效玩法。

**工作区快照。** 当前 `native/port_map.json` 是未提交的寻路试点，SHA-256 为 `fb4fed81995a7e004b94840d21047213729ef9a32e718453404eaf9e17a72f79`。第一版运行该目录的映射校验，覆盖 31 个寻路文件及 3 个依赖。读取已有 `analysis/findpath-difftest-report.json`，报告 2188 例通过。以下只记录状态以供索引复现，未把试点文件纳入本次交付。

| 试点标记 | 原地址 |
|---|---|
| 已验证 | 437C90 437E40 4380B0 438610 438860 4388E0 438AD0 438BA0 439380 4394A0 439520 439550 4396E0 439750 439790 439820 4398D0 439C60 43BFA0 43C0C0 |
| 已移植 | 4385A0 4387F0 438F70 |
| 平台替代 | 4390E0 4391C0 |
| 不需要 | 437C10 437C50 437D10 437D90 438D00 4392B0 4392E0 439350 439410 |

## 复算

在有原始目录的项目根目录，用安装了 Capstone（本轮 5.0.7）的 Python 3.10 或更高版本运行 `python -B devtools/game_mechanisms.py --check`。去掉 `--check` 只重新生成 [离线页](game_mechanisms.html)。规则正文和试点标记由人复核，程序重算地址与数量、检查证据链接和筛选页一致性。若实现改动，先重新核对入口、受限日期和结论再更新快照。

第四版的 [REA 摘要](../analysis/game-mechanisms-rea-v4.json.gz) SHA-256 为 `5bd141f9012abab8523ae77521661ec3714b4632a517a48cd6a5812e043dac9e`，保留两轮查询、原始响应与种子清单的哈希，以及 459 个函数的指令起点差值。第一轮有 522 份函数查询、544 份引用查询，第二轮分别为 42 和 513。重新获取时需有 Git 提交 `007c59c1`、相同版本 REA 和两个新的输出目录。`REA_PACKAGE` 指向含 `scripts/rea.mjs` 的包目录。已提交摘要可以直接用于[复算](../devtools/mechanism_activation.py)。

```bash
base=.venv-audit/rea-activation-reproduction
python -B -m devtools.rea_mechanisms "$base/run" --activation --package "$REA_PACKAGE"
python -B -m devtools.rea_mechanisms "$base/unseeded" --activation --recheck --package "$REA_PACKAGE"
python -B -m devtools.rea_mechanisms "$base/summary.gz" --activation --summarize "$base/run" "$base/unseeded"
.venv-audit/Scripts/python.exe -B devtools/mechanism_activation_probes.py
python -B devtools/game_mechanisms.py --check
```

[第四版探针](../devtools/mechanism_activation_probes.py)用原指令装载 400 个索引，验证默认和人为开槽后的表、128 次单标志合入、20 次条件分支、14 次目标分派、两种寻路各 128 对、6 次行为分派、2 对短链和 3 次课程筛选。第三版和第二版探针仍可独立运行。`--check` 校验摘要、原始表、历史记录和页面，动态探针需另跑。

第三版的 [REA 上游摘要](../analysis/game-mechanisms-rea-v3.json.gz) SHA-256 为 `5891cd7c8ef7bfc4ac467d2716cf9ef88827f6a6dd201998f67379c1f9a9e1de`。使用与下文相同的工具版本。[补表程序](../devtools/mechanism_upstream.py)重算第二版名单，摘要保留 884 个入口的汇编行数、哈希、调用方和引用，另查 11 个数据地址。首轮缺 576B40、57DE80，以六个小范围种子补查。仅重新获取 REA 原始响应需要 Git 历史中含 `72ce64b3`。复算第三版的命令如下。

```bash
base=.venv-audit/rea-upstream-reproduction
python -B -m devtools.rea_mechanisms "$base/run" --upstream --package "$REA_PACKAGE"
python -B -m devtools.rea_mechanisms "$base/retry" --upstream --recheck --package "$REA_PACKAGE"
python -B -m devtools.rea_mechanisms "$base/summary.gz" --upstream --summarize "$base/run" "$base/retry"
.venv-audit/Scripts/python.exe -B devtools/mechanism_entry_probes.py
python -B devtools/game_mechanisms.py --check
```

[第三版原指令探针](../devtools/mechanism_entry_probes.py)覆盖模式 4 组、场景条件 14 组、单独重读场景号 4 组、命中区域 4 组、按钮分派 8 组、计数 3 组、课程查找与移除各 3 组、路径 12 组、周历 62 组、联机表取号及装载 128 组，以及 40 段各一次保留请求和一次步进。没有操作桌面、读写玩家存档或改动重制逻辑。`--check` 校验离线清单和表内断言，需另跑探针验证动态结论。

第二版 [REA 摘要](../analysis/game-mechanisms-rea-v2.json.gz)的 SHA-256 为 `d28c0076ad644666e3961ea092339f5f8cae9a102aa4cfc1e1e480c914d4363c`。保留三轮种子和解压后响应的摘要、地址、调用点、条件计数、字段写点与定向查询，未复制汇编正文。用于交叉核验的 [REA 驱动](../devtools/rea_mechanisms.py)使用仓库已有后台 MCP 传输、rea-agents 6.4.0、Ghidra 12.1.3 与 JDK 21。要重新获取原始响应，需准备相同版本的包和驱动中指定的工具路径，在项目根目录下为三轮指定新的目录。以下示例中 `REA_PACKAGE` 指向含 `scripts/rea.mjs` 的包目录。

```bash
base=.venv-audit/rea-mechanisms-reproduction
python -B -m devtools.rea_mechanisms "$base/run" --package "$REA_PACKAGE"
python -B -m devtools.rea_mechanisms "$base/other" --package "$REA_PACKAGE" --remaining
python -B -m devtools.rea_mechanisms "$base/recheck" --package "$REA_PACKAGE" --recheck
python -B -m devtools.rea_mechanisms "$base/summary.gz" --summarize "$base/run" "$base/other" "$base/recheck"
.venv-audit/Scripts/python.exe -B devtools/mechanism_probes.py
```

[原机器码探针](../devtools/mechanism_probes.py)使用 Unicorn，输入为隔离内存、原镜像及原始脚本。238 例包括目标选择 96、行为切表 6、结局选择 14、技能算术和效果入队前各 10、状态处理 53、异常段首处理器 40、强制 END 入口 9。验证对象为函数返回、指定字段或选定调用点参数。本次没有改动重制、移植映射、旧验收记录或原始资料。未做新移植的模块验收，也没有重跑完整游戏。

原镜像 `analysis/hermit_game.exe` 的 SHA-256 为 `588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005`。每个独立脚本的文件名与二进制摘要依扫描顺序串联后再取 SHA-256，结果为 `ab00d7af721e59a116cba9ff26992331846dc7041263b769d7198b3d82d8d5db`。文件路径和行号指向本次工作区。离线页包含索引，不包含原游戏资源、原档或剧情正文。


## A 起点、菜单与存读档

| 编号 | 机制 | 原版证据 | 重制判定 | 规则或待解入口 | 接入边界、差异与核对点 | 证据 |
|---|---|---|---|---|---|---|
| A01 | 片头和标题待机 | 实测 | 样本吻合 | 场景0由5063A0推进。标题空闲约61秒回到片头，跳过后回标题。 | 冷启动、跳过和待机回调有对照。演示片是另一场景。 | [original_player_flow:13](original_player_flow.md#L13) · [m6_original_media:18](m6_original_media.md#L18) |
| A02 | 标题按钮 | 实测 | 样本吻合 | 标题有新局、读档、退出、多人、选项五条路径。空列表仍能进，读入按钮禁用。 | 有按下、释放、取消的画面对照。仅覆盖已走过的菜单状态。 | [original_player_entry:3](original_player_entry.md#L3) · [original_player_entry:23](original_player_entry.md#L23) |
| A03 | 多人连接 | 实测 | 明确缺失 | 原版姓名页后有连接选择，另有网络任务和消息模块。 | 当前两项都停在未接入网络提示，本地练习无法建立多人会话。 | [original_player_entry:21](original_player_entry.md#L21) · [original_title_extras:227](../prototype/ui/original_title_extras.gd#L227) · [original_title_extras:261](../prototype/ui/original_title_extras.gd#L261) |
| A04 | 联机同步 | 静态 | 明确缺失 | 448CC0与448E50取消息+0D，分别进443400、443780。后者5号取+10的选图号写任务+1A88，经44C200查模式写+1A8B，再刷新并回复。11、13号有共用处理。 | 两处标题入口只给提示。本地练习不处理这两套会话消息。尚无断线重连或观战证据，不按消息名称推定。 | [448cc0:51](../analysis/decomp_all/448cc0.c#L51) · [448e50:51](../analysis/decomp_all/448e50.c#L51) · [443400:73](../analysis/decomp_all/443400.c#L73) · [443780:47](../analysis/decomp_all/443780.c#L47) · [44c200:1](../analysis/decomp_all/44c200.c#L1) · [original_title_extras:265](../prototype/ui/original_title_extras.gd#L265) · [network_battle_session:1](../prototype/sim/network_battle_session.gd#L1) |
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
| A15 | 原版回放文件 | 实测 | 常规未开 | 控制器+117C3C为1记录、2读取。头长378C含8C及80份B0记录。随后每条1C含时钟、种子、计数和16字节命令，7FFFFFFF结束，回放校时后投递。 | 496390仅见451670和4653D0两处直接调用，均传0。三例隔离启动结束均为0。判定限所查出击路径，非零模式的玩家入口未知。重制自有指令回放另计。 | [496390:14](../analysis/decomp_all/496390.c#L14) · [451670:30](../analysis/decomp_all/451670.c#L30) · [4653d0:164](../analysis/decomp_all/4653d0.c#L164) · [496490:16](../analysis/decomp_all/496490.c#L16) · [4964f0:53](../analysis/decomp_all/4964f0.c#L53) · [496690:28](../analysis/decomp_all/496690.c#L28) · [4967b0:24](../analysis/decomp_all/4967b0.c#L24) · [4969d0:22](../analysis/decomp_all/4969d0.c#L22) · [school_sortie_record:1](../prototype/sim/school_sortie_record.gd#L1) · [三版探针](../devtools/mechanism_entry_probes.py) |

## B 编班与教学

| 编号 | 机制 | 原版证据 | 重制判定 | 规则或待解入口 | 接入边界、差异与核对点 | 证据 |
|---|---|---|---|---|---|---|
| B01 | 五班布局 | 实测 | 默认缺失 | 每班一名教师、四个学生槽，共五班，待命另列。 | 默认学级有点选和翻页。调整班级在试玩面板内，普通新局不能直接使用。 | [new_game_school_grouping:17](new_game_school_grouping.md#L17) · [player_school:174](../prototype/ui/player_school.gd#L174) · [school_postbattle_panel:152](../prototype/ui/school_postbattle_panel.gd#L152) |
| B02 | 学生移位 | 实测 | 局部接入 | 4A4680区分班内、待命、空槽、占用和无教师目标。 | 已有37组局部证据和编班交互。需覆盖同一存档跨周后的交换与取消。 | [school_student_movement:3](school_student_movement.md#L3) · [new_game_school_grouping:17](new_game_school_grouping.md#L17) |
| B03 | 教师与工作列表 | 实测 | 局部接入 | 4A4680教师分支经4A8BF0、4A8B50、4A2980更新班级和课程视图。 | 移动与整理已有独立对照。不同教师名单连续换班需追到提交。 | [school_teacher_movement:11](school_teacher_movement.md#L11) · [school_teacher_movement:1](../prototype/sim/school_teacher_movement.gd#L1) |
| B04 | 待命排序 | 实测 | 局部接入 | 待命名单能按等级、职业类别、属性等模式排序。 | 有纯排序及返回会话调用。默认学级只列名册，未见完整排序交互。 | [school_waitlist_sort:3](school_waitlist_sort.md#L3) · [player_school:174](../prototype/ui/player_school.gd#L174) |
| B05 | 关系与评级 | 实测 | 局部接入 | 4A95F0读取组内有向关系，算均值和七档评级。4D3960将关系限制在1到100。 | 评级用于编班及后续授课。旧笔记中仅影响显示的结论需要收窄。 | [battle_mechanics:233](battle_mechanics.md#L233) · [school_course_settlement:15](school_course_settlement.md#L15) · [school_teacher_group_replay:1](../prototype/sim/school_teacher_group_replay.gd#L1) |
| B06 | 日期解锁 | 实测 | 局部接入 | 课程按月×6加周比较，日期已到、未解锁、类别与键非零才解锁。空教师掩码也可置全局标记。 | 已有15组局部案例。教师在校条件与全局标记分别判断。 | [school_course_unlocking:11](school_course_unlocking.md#L11) · [school_course_unlocking:1](../prototype/sim/school_course_unlocking.gd#L1) |
| B07 | 课程插入 | 实测 | 局部接入 | 4A24A0按教师掩码头插，旧槽只搬前8字节，末2字节留在物理槽。 | 课程10至12在4/4显示为12、11、10。教师列表扫描100行，计数为0仍读有效末行。未见候选移除或查找参与。满表之后的原行为未验。 | [school_course_unlocking:15](school_course_unlocking.md#L15) · [school_course_planning:7](school_course_planning.md#L7) · [七项对照](game_mechanisms.html#activation) |
| B08 | 教师117路径 | 静态 | 局部接入 | CH001在4/3转012，+14的144令117加入，已在校不重复计数。CH003在6/3用145移除。课14–16日期4/3，课13为5/2。 | 日期与在校期有交集。4/4试玩起点未带117，返校计划未列这四课。同周加入后是否已通过解锁和必修门，仍缺连续原档提交。 | [4d0900:21](../analysis/decomp_all/4d0900.c#L21) · [4d3e90:96](../analysis/decomp_all/4d3e90.c#L96) · [4d0990:21](../analysis/decomp_all/4d0990.c#L21) · [4d4250:73](../analysis/decomp_all/4d4250.c#L73) · [4a5a60:64](../analysis/decomp_all/4a5a60.c#L64) · [school_return_courses:203](../prototype/sim/school_return_courses.gd#L203) · [school_sortie_continuation:61](school_sortie_continuation.md#L61) |
| B09 | 活动与选课 | 实测 | 默认缺失 | 4A3CA0按五班分别切换冒险或授课。有强制冒险时切回冒险，切换保留课程选择。 | 试玩有模式与选课操作，默认学校缺少本周计划编辑入口。 | [school_course_planning:9](school_course_planning.md#L9) · [school_course_planning:1](../prototype/sim/school_course_planning.gd#L1) · [player_school:174](../prototype/ui/player_school.gd#L174) |
| B10 | 选课提交 | 实测 | 局部接入 | 4A6A10按五班写入状态、关系均值及四个工作字段，待命者不拿本次课程点。 | 返校模块按月份和课号再次限流，选中后仍可能在提交被拒。 | [school_course_settlement:15](school_course_settlement.md#L15) · [school_return_courses:203](../prototype/sim/school_return_courses.gd#L203) |
| B11 | 授课系数 | 实测 | 样本吻合 | 4C0400使用关系均值。样例课程10基础6000、均值65，两次截断后每槽3450。 | 已覆盖课程10至12和换班、待命、封顶样本。属性均值在该原函数路径保持0。 | [school_course_settlement:9](school_course_settlement.md#L9) · [school_course_settlement:17](school_course_settlement.md#L17) |
| B12 | 成长预算 | 实测 | 局部接入 | 总预算850万需扣七池和已学技能点。难度0或1单属性上限100，其余135。溢出一半转入第八槽。 | 有封顶反事实输入。总量检查累计原始点包，需另核其他难度的自然存档。 | [school_course_settlement:19](school_course_settlement.md#L19) · [school_course_settlement:1](../prototype/sim/school_course_settlement.gd#L1) |
| B13 | 学习判定 | 实测 | 局部接入 | 先更成长池再用旧属性判学习，概率非100时取随机数模101且小于等于门槛。概率0仍可能通过。 | 成功置状态2。已学点另看3、5、6。不能把可学视为已经学会。 | [school_course_settlement:21](school_course_settlement.md#L21) · [school_course_settlement:1](../prototype/sim/school_course_settlement.gd#L1) |
| B14 | 授课随机源 | 实测 | 已见差异 | 原授课使用时钟种子，保留了种子1和4660两个案例。 | 返校界面调用未传种子，默认固定4660。可重放性已具备，正式授课的取种路径与原流程不同。 | [school_course_settlement:7](school_course_settlement.md#L7) · [school_postbattle_flow:335](../prototype/sim/school_postbattle_flow.gd#L335) · [school_return_courses:85](../prototype/sim/school_return_courses.gd#L85) |
| B15 | 职业周进度 | 实测 | 局部接入 | 4C1350对全校学生更新当前职业，待命也增加，100是保留值。 | 已核确认阶段的写入。不能与实际听课者的成长发放合并。 | [school_course_confirmation:15](school_course_confirmation.md#L15) · [school_battle_settlement:26](school_battle_settlement.md#L26) |
| B16 | 周履历 | 实测 | 局部接入 | 索引为(月−4)×5加周减1。授课写1与工作字段，出战写2，待命只写首字节3。 | 已有授课与战果样本，需跨学年核对未覆盖字节。 | [school_course_confirmation:17](school_course_confirmation.md#L17) · [school_battle_settlement:26](school_battle_settlement.md#L26) |
| B17 | 换周顺序 | 实测 | 局部接入 | 课后CH003结束后只结算一次，再走新周CH001和返校CH002。新生可能赶在本周资格刷新前加入。 | 有固定三人连续30次周函数对照，实际试玩另有跨月路线。默认入口缺全年连续串接。 | [school_year_loop:5](school_year_loop.md#L5) · [school_year_loop:23](school_year_loop.md#L23) · [school_year_loop:1](../prototype/sim/school_year_loop.gd#L1) |
| B18 | 菜单分派 | 静态 | 局部接入 | 4A3CA0用4A45E7把55个选择压到15组，4A45AB取地址。六组再做首、前、后、末切换。18–20直接退出，25–29无教师置活动1，有教师且必修置0。 | 逐号写入和双层地址见校务菜单。试玩可切换计划，默认入口受B09限制。页面名称、取消恢复仍需对照。 | [4a3ca0:59](../analysis/decomp_all/4a3ca0.c#L59) · [4d6230:15](../analysis/decomp_all/4d6230.c#L15) · [school_course_planning:9](school_course_planning.md#L9) · [school_course_planning:1](../prototype/sim/school_course_planning.gd#L1) |

## C 角色、职业与装备

| 编号 | 机制 | 原版证据 | 重制判定 | 规则或待解入口 | 接入边界、差异与核对点 | 证据 |
|---|---|---|---|---|---|---|
| C01 | 七属性与等级 | 静态 | 局部接入 | 力、敏、感、活、智、耐、精各有独立点池。显示值走6E4308，等级用七池与已学技能点走6252FC。 | 模板种子等级可能与训练后重算不同。现有角色投影需按时点比较。 | [character_growth:13](character_growth.md#L13) · [school_course_settlement:21](school_course_settlement.md#L21) |
| C02 | 转职资格 | 实测 | 局部接入 | 换周后4D3510调用4D3AA0，按日期、职业进度、单属性与合计追加解锁位，保留旧资格。 | 固定队伍的周历有核对，其他队伍和难度组合待核。 | [school_year_loop:17](school_year_loop.md#L17) · [school_job_eligibility:37](../prototype/sim/school_job_eligibility.gd#L37) |
| C03 | 职业菜单 | 实测 | 默认缺失 | 4B12A0将30职业分15对，模板选每对可见项，再看资格。确认时更新职业并处理装备与技能。 | 默认无个人页。试玩十月后有转职，学生3由职业10转2有重读样例。 | [school_year_loop:19](school_year_loop.md#L19) · [school_year_loop:57](school_year_loop.md#L57) · [school_postbattle_panel:152](../prototype/ui/school_postbattle_panel.gd#L152) |
| C04 | 购买技能 | 实测 | 默认缺失 | 技能能否购买取决于可学状态、余额及等级。支付同时增加个人消费。 | 试玩有购买和结局联动。默认学级无法使用个人购买页。 | [m5_endings_and_cycles:9](m5_endings_and_cycles.md#L9) · [school_personal_skills:96](../prototype/sim/school_personal_skills.gd#L96) · [player_school:174](../prototype/ui/player_school.gd#L174) |
| C05 | 装配技能 | 静态 | 局部接入 | 存档有84个技能状态和8个技能栏，职业限制有效槽数。 | 试玩可选只取11、20、31、57、59。13/5另加2、3、5、33、48、55、75。其余技能逐项可装性待核。 | [character_growth:27](character_growth.md#L27) · [school_personal_skills:7](../prototype/sim/school_personal_skills.gd#L7) · [school_personal_skills:57](../prototype/sim/school_personal_skills.gd#L57) |
| C06 | 换装 | 静态 | 局部接入 | 原档有8个装备槽，道具记录有类别和加成。装备合成与技能合成分别入缓冲。 | 当前玩家换装限13/5，只从30种标签按持有、职业等级和同类上限筛选。 | [character_growth:230](character_growth.md#L230) · [character_growth:257](character_growth.md#L257) · [school_january_gear:5](../prototype/sim/school_january_gear.gd#L5) |
| C07 | 战斗属性生成 | 静态 | 局部接入 | 4B92C0经4B9340到4B93C0。4DB340清4C字节，+52起8技能、+62起8物品分别累加。七属性夹到1–135，HP与MP带独立修正和职业系数，结果夹到1–999。 | 重制有职业、装备及技能白名单，MP公式缺原版两项修正。只复制职业允许的槽，物品标8000。旧说明的两组栏位以读取者为准，公式见复核说明。 | [4b92c0:19](../analysis/decomp_all/4b92c0.c#L19) · [4b9340:17](../analysis/decomp_all/4b9340.c#L17) · [4db340:16](../analysis/decomp_all/4db340.c#L16) · [4b93c0:137](../analysis/decomp_all/4b93c0.c#L137) · [4b93c0:409](../analysis/decomp_all/4b93c0.c#L409) · [school_native_return:68](../prototype/sim/school_native_return.gd#L68) · [school_sortie_units:25](../prototype/sim/school_sortie_units.gd#L25) · [school_sortie_units:46](../prototype/sim/school_sortie_units.gd#L46) |
| C08 | 个人菜单脚本 | 实测 | 局部接入 | 4A7C40转4A6F90，状态10在旧计数30处经4CE210载入MM001，驱动解释器后回状态2。MM001+148的15号指向KOJINMAIN，后者引用六个子脚本并可回MM001。 | 普通个人页走请求9的4B8D50。第四按钮进8，旧计数30时转9，退出后回2。另有MENU006+264指向MM001。仍缺状态10的写入者。重制个人面板独立实现。 | [4a7c40:26](../analysis/decomp_all/4a7c40.c#L26) · [4a6f90:135](../analysis/decomp_all/4a6f90.c#L135) · [4a6460:127](../analysis/decomp_all/4a6460.c#L127) · [4a6f90:141](../analysis/decomp_all/4a6f90.c#L141) · [4ce210:1](../analysis/decomp_all/4ce210.c#L1) · [school_postbattle_panel:152](../prototype/ui/school_postbattle_panel.gd#L152) · [三版探针](../devtools/mechanism_entry_probes.py) |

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
| D08 | 第23号任务 | 实测 | 样本吻合 | 模板23在15/5，类型4，首场景0。4AB7A0分支7提交后按日期走49EE30，周目加一夹到1–99，回4/0，状态5请求7，跳过通常的请求10。 | 四转五整档对照已吻合。触发条件为日期，未发现需要先选23号。场景0直接返回，不据此推定缺一场战斗或绑定MAP23。 | [4ab7a0:45](../analysis/decomp_all/4ab7a0.c#L45) · [4ab7a0:79](../analysis/decomp_all/4ab7a0.c#L79) · [49ee30:23](../analysis/decomp_all/49ee30.c#L23) · [4326d0:14](../analysis/decomp_all/4326d0.c#L14) · [m5_endings_and_cycles:20](m5_endings_and_cycles.md#L20) |
| D09 | 关闭的任务 | 静态 | 常规未开 | 4A17B0要求存在位非零且同月同周。12、19、42、43存在位全零。19仍有7/5和类型2，其余三项日期和类型为零。 | 场景42、43另见网络槽68、69。学校常规过滤可确认，不能外推所有专用入口都关闭，也不计作四项重制缺失。 | [4a17b0:27](../analysis/decomp_all/4a17b0.c#L27) · [m3_battle_map_coverage:84](m3_battle_map_coverage.md#L84) · [44c200:1](../analysis/decomp_all/44c200.c#L1) |
| D10 | 战术交接 | 实测 | 局部接入 | 学校提交冻结本周计划，移交队伍、成长与场景，交接本身不发奖励。 | 准备与实际场景之间仍按任务分支，需查中断重读是否重复老化账本。 | [school_return_adventures:20](school_return_adventures.md#L20) · [school_adventure_preparation:3](school_adventure_preparation.md#L3) |
| D11 | 部署与出场 | 实测 | 局部接入 | 场景5在场景构造后经468910、49A480执行学校布阵。 | 已有该场部署、单位构造及后续开场记录。其他阵型和不同人数不能套用此样本。 | [school_formation_placement:3](school_formation_placement.md#L3) · [school_deployment_tail:3](school_deployment_tail.md#L3) · [school_sortie_units:1](../prototype/sim/school_sortie_units.gd#L1) |
| D12 | 原版教学与本地练习 | 实测 | 局部接入 | 场景80用教学脚本。联机场景108也用MAP80地形，包却为T0008。场景71、42、43出现在网络选图表里。 | 试玩提供教学和本地练习。体验版任务2选项1装载80。唯一常量请求在82战后，未见正常首发或联机同步验证。 | [m3_battle_map_coverage:5](m3_battle_map_coverage.md#L5) · [school_playground:203](../prototype/ui/school_playground.gd#L203) · [network_battle_session:1](../prototype/sim/network_battle_session.gd#L1) · [场景回读](game_mechanisms.html#reload) |
| D13 | 自定义地形练习 | 静态 | 常规未开 | 场景93、94在60BC78均指T0090。432100落到43243C默认断言，学校和网络两表未见对应引用。 | 地形MAP23、30在重制可练习，胜负条件自定。保留原资源引用，不能算成原版两场任务。 | [432100:224](../analysis/decomp_all/432100.c#L224) · [m3_battle_map_coverage:39](m3_battle_map_coverage.md#L39) · [verify_m3_unused_map_routes:18](../devtools/verify_m3_unused_map_routes.py#L18) · [network_battle_session:20](../prototype/sim/network_battle_session.gd#L20) |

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
| E09 | 周历与评级 | 实测 | 局部接入 | CH001管新周，CH002管回学校，CH003管课后或战后。169读取任务评级，章节分支随之变化。新闻按月×5+周−1，开课按月×6+周。 | 评级路径有受控例子。独立开章通过仍需核对从真实周历自然进入的前置写入。 | [school_year_loop:7](school_year_loop.md#L7) · [m4_story_acceptance:13](m4_story_acceptance.md#L13) · [school_ybc_player:250](../prototype/sim/school_ybc_player.gd#L250) · [七项对照](game_mechanisms.html#activation) |
| E10 | 非章节脚本 | 静态 | 局部接入 | 直载CH001、CH002、CH003、MM001、MVP、MENU001，另8份YSTEXT可追到资料池。15及172共424条指向现存文件，另有MAP+A8指向本目录未见的SHITUMU.YBC。 | 四根可沿静态边追到150份。MM001另增26份，菜单链再增30份。64个直接请求无22或24，唯一变量请求只见返回旧值或菜单自返22等。FUNCTIONEXP、HATUBAI和MAP仍无已知根。重制章节覆盖见E01–02。 | [49e2b0:20](../analysis/decomp_all/49e2b0.c#L20) · [49f4e0:23](../analysis/decomp_all/49f4e0.c#L23) · [4a1570:45](../analysis/decomp_all/4a1570.c#L45) · [4c1aa0:67](../analysis/decomp_all/4c1aa0.c#L67) · [4a6f90:141](../analysis/decomp_all/4a6f90.c#L141) · [4bdac0:129](../analysis/decomp_all/4bdac0.c#L129) · [4d6420:21](../analysis/decomp_all/4d6420.c#L21) |
| E11 | 战术包第二组 | 静态 | 局部接入 | 46B760调用430400。跨格后事件号非零、与单位+4E6不同且阵营位匹配时记录触发者。4551C0预检组1与事件号，通过后4549D0加载同组同号。 | 17包共61个非填充段，含异常记录。已有特定场景的条件处理，尚未核到覆盖全部格子事件的通用分派。组1的6、97、98、99、115、125、126、160不应按组0覆盖。 | [46b760:45](../analysis/decomp_all/46b760.c#L45) · [430400:32](../analysis/decomp_all/430400.c#L32) · [496f10:24](../analysis/decomp_all/496f10.c#L24) · [4551c0:1](../analysis/decomp_all/4551c0.c#L1) · [4549d0:1](../analysis/decomp_all/4549d0.c#L1) · [455060:1](../analysis/decomp_all/455060.c#L1) · [scene5_condition_selection:22](../prototype/sim/scene5_condition_selection.gd#L22) |
| E12 | 异常段边界 | 实测 | 常规未开 | T0080、T0082、T0090共40段，30段只含一条，10段均有11号跳向末条，末号分别148、137、129。31段未见19，其余9段在内部有长8的19。 | 强制从4CE460装入，35段缺参前停，5段进19清理。学校和初始联机含后继75个索引未选三包，体验版分支未见常规首发。旧编号来源待查。 | [4ce460:15](../analysis/decomp_all/4ce460.c#L15) · [4ce560:20](../analysis/decomp_all/4ce560.c#L20) · [4ce8f0:41](../analysis/decomp_all/4ce8f0.c#L41) · [ybc32_disasm:66](../tools/ybc32_disasm.py#L66) · [mechanism_probes:174](../devtools/mechanism_probes.py#L174) · [三版探针](../devtools/mechanism_entry_probes.py) · [异常路径](game_mechanisms.html#paths) |
| E13 | 肖像短参数 | 实测 | 常规未开 | 共18条长12的30号，组0的6条见于T0080组0子段10及T0090组0子段2、3。组1另12条见T0082与T0090子段1–3。在前三段，入口可跳至末条或进55号，后一路在短30前先遇长8的19。 | 9段逐一核两条分支。跳转经55到19清理，顺序分支先遇短100，按标长继续也会跳过短30。未见运行时改派。 | [4c61c0:1](../analysis/decomp_all/4c61c0.c#L1) · [4c6330:18](../analysis/decomp_all/4c6330.c#L18) · [4ce8f0:41](../analysis/decomp_all/4ce8f0.c#L41) · [school_retained_portrait:7](school_retained_portrait.md#L7) · [三版探针](../devtools/mechanism_entry_probes.py) · [异常路径](game_mechanisms.html#paths) |
| E14 | 战术工作等待 | 实测 | 局部接入 | 118经42D9F0到497980进入工作等待，需要世界侧解除。130经42E340到4988D0求值并发命令。 | 已有场景5等局部链。需将每处命令和实际完成回调对齐，编译器标签不足以确认行为。 | [battle_scripts:48](battle_scripts.md#L48) · [battle_return_audit:281](battle_return_audit.md#L281) |
| E15 | 战术脚本退出 | 实测 | 局部接入 | 112在T0005子段20后仍有等待、动画与END。其消费者发单位命令。 | 退出要追到任务选择、战果及学校。独立收尾与评分模块已存在。 | [battle_return_audit:9](battle_return_audit.md#L9) · [tactics_exit_handshake:1](../prototype/sim/tactics_exit_handshake.gd#L1) |
| E16 | 短记录148 | 实测 | 常规未开 | T0080组0子段7–10及组1子段4–9共10条长4的148。9条独占一段，组0子段10的11号可从代码+2C跳到+10C。 | 9个独占段与T0086同位置单条19只差编号，装载后到4D0FB0即停。另一个段的条件跳转进19清理，顺序边先遇短100。场景目标和地图事件均未选这些段。 | [4d0fb0:18](../analysis/decomp_all/4d0fb0.c#L18) · [mechanism_probes:174](../devtools/mechanism_probes.py#L174) · [4ce8f0:41](../analysis/decomp_all/4ce8f0.c#L41) · [battle_return_audit:13](battle_return_audit.md#L13) · [三版探针](../devtools/mechanism_entry_probes.py) · [异常路径](game_mechanisms.html#paths) |
| E17 | 音乐及配音 | 实测 | 局部接入 | 63选曲、64停止、65用低16位选表和高16位选语音。 | 章节分支生成媒体提示，确认指令顺序不代表声画时点或每个设备输出都已对照。 | [m6_original_media:7](m6_original_media.md#L7) · [school_ybc_player:266](../prototype/sim/school_ybc_player.gd#L266) |
| E18 | 演示与片尾 | 实测 | 已见差异 | 场景23演示循环，场景18片尾原程序转场9。 | 重制可重看演示，结业片尾后返回学年结束页。转场去向与原程序不同。 | [m6_original_media:18](m6_original_media.md#L18) · [school_playground:630](../prototype/ui/school_playground.gd#L630) |
| E19 | 等待与恢复 | 静态 | 局部接入 | 4CE8F0的状态1按30个编号续查。30要等面板与人物，51查按键，151和64共用停乐路径。状态4另等工作标志归零。 | 附表列出候选等待函数。只对比指令首次调用会漏掉后续帧的状态变化。 | [4ce8f0:546](../analysis/decomp_all/4ce8f0.c#L546) · [4ce8f0:628](../analysis/decomp_all/4ce8f0.c#L628) · [4ce8f0:656](../analysis/decomp_all/4ce8f0.c#L656) |

## F 实时战场、单位与移动

| 编号 | 机制 | 原版证据 | 重制判定 | 规则或待解入口 | 接入边界、差异与核对点 | 证据 |
|---|---|---|---|---|---|---|
| F01 | 世界更新 | 实测 | 局部接入 | 4539B0调用46B470。开启时更新地图、视口、列表，再分发旧命令并扫250槽。关闭时不扫槽、不交换可见区。 | 现有出击和独立战斗会话各有循环。跨场景的门控与更新次序尚无统一对照。 | [battle_world_update:9](battle_world_update.md#L9) · [shared_battle_controls:11](shared_battle_controls.md#L11) · [school_sortie_session:1](../prototype/sim/school_sortie_session.gd#L1) |
| F02 | 时钟与暂停 | 实测 | 已见差异 | 467B60按时间步进累计经过值并把剩余值夹到0。 | 首战既有样例终场时钟原26994、重制25802。该记录证明观察值不同，输入采样也不同，原因未定。 | [battle_live_terminal:5](battle_live_terminal.md#L5) · [original_player_flow:33](original_player_flow.md#L33) |
| F03 | 雾与可见性 | 实测 | 已见差异 | 46B760在更新后按分派结果和阵营填视野，43D270逐格取最大，43C160可取前帧。46CBD0另做关系隐藏，47E460读友方视野。 | 重制首战场景按我方存活单位算当前和历史布尔区，未保留同结构的前帧。已确认数据表示差异，未判定每次选中或AI感知均受影响。 | [46b760:47](../analysis/decomp_all/46b760.c#L47) · [43d270:77](../analysis/decomp_all/43d270.c#L77) · [43c160:1](../analysis/decomp_all/43c160.c#L1) · [46cbd0:43](../analysis/decomp_all/46cbd0.c#L43) · [47e460:37](../analysis/decomp_all/47e460.c#L37) · [player_first_battle_field:249](../prototype/ui/player_first_battle_field.gd#L249) · [player_first_battle_field:299](../prototype/ui/player_first_battle_field.gd#L299) · [battle_world_update:13](battle_world_update.md#L13) |
| F04 | 视口与列表 | 实测 | 已见差异 | 46E520按槽收已用且状态1的单位。屏幕X为−64至1088，Y加30为−34至664，两端均含。按定点Y降序交换，同Y不保序。46E730另重建五组状态名单。 | 重制首战绘制按插值Y升序并用实例号破同值。列表算法有差异，最终遮挡与点选还受遍历方向影响。 | [46e520:19](../analysis/decomp_all/46e520.c#L19) · [46b130:15](../analysis/decomp_all/46b130.c#L15) · [46e730:17](../analysis/decomp_all/46e730.c#L17) · [player_first_battle_field:470](../prototype/ui/player_first_battle_field.gd#L470) · [battle_world_update:17](battle_world_update.md#L17) |
| F05 | 鼠标坐标 | 实测 | 样本吻合 | 原内容区为4比3，点击判定需落在实际像素边界内。 | 已有1024、1360、1280、1536四种客户区回归，覆盖黑边、缩小和放大。 | [original_player_flow:22](original_player_flow.md#L22) · [original_player_flow:29](original_player_flow.md#L29) |
| F06 | 框选与多单位命令 | 实测 | 局部接入 | 46EFA0到46FD70用定点脚点、镜头和命中框做相交。46F440每帧建请求，各单位独立检查。 | 有三人框选和移动样本。多人重叠、选择失效和同帧切换需另核。 | [shared_battle_controls:12](shared_battle_controls.md#L12) · [shared_battle_controls:13](shared_battle_controls.md#L13) |
| F07 | 双缓冲命令 | 实测 | 局部接入 | 本地非回放路径帧尾48CE60移交16字节命令，下次世界启用时48CD90分发。 | 重制有指令记录。未证明本地、回放与网络模式在暂停恢复时同序。 | [shared_battle_controls:14](shared_battle_controls.md#L14) · [school_sortie_record:1](../prototype/sim/school_sortie_record.gd#L1) |
| F08 | 四种策略 | 实测 | 样本吻合 | 攻势、守势、定点、待命按被选中的角色更新，重复选择当前策略不重复记令。 | MAP01六次切换和两种画幅有记录。这里只核对策略字节及切换行为。 | [original_player_flow:31](original_player_flow.md#L31) · [shared_battle_controls:11](shared_battle_controls.md#L11) |
| F09 | 单位行为双表 | 实测 | 局部接入 | 4751F0消费+292请求，旧行为存+291，重置+293阶段。+2A7为零时4697F0返回1，475700走限制表。非零才走16巡逻、24召唤、26等待，另一表这些号断言。 | 6个输入验证切表条件。行为15的476470置1，48E5D0、48E6D0清零后经475370直切4或6。重制按场景分路，尚缺全部切换和中断顺序对照。 | [4751f0:17](../analysis/decomp_all/4751f0.c#L17) · [476470:23](../analysis/decomp_all/476470.c#L23) · [48e5d0:22](../analysis/decomp_all/48e5d0.c#L22) · [48e6d0:21](../analysis/decomp_all/48e6d0.c#L21) · [475370:1](../analysis/decomp_all/475370.c#L1) · [475700:20](../analysis/decomp_all/475700.c#L20) · [475700:129](../analysis/decomp_all/475700.c#L129) · [4697f0:1](../analysis/decomp_all/4697f0.c#L1) · [47ed90:50](../analysis/decomp_all/47ed90.c#L50) · [47f1d0:30](../analysis/decomp_all/47f1d0.c#L30) · [47efb0:23](../analysis/decomp_all/47efb0.c#L23) · [school_sortie_session:1195](../prototype/sim/school_sortie_session.gd#L1195) · [mechanism_probes:78](../devtools/mechanism_probes.py#L78) |
| F10 | 单位更新顺序 | 实测 | 局部接入 | 先处理AI门、附着效果和命令，再更新状态、主附动画及事件队列。部分完成位下一次命令才消费。 | 原机器码有连续帧样本。现有不同会话的帧序不能由最终战果推出。 | [battle_combat_aftermath:7](battle_combat_aftermath.md#L7) · [school_sortie_session:1](../prototype/sim/school_sortie_session.gd#L1) |
| F11 | 粗区域选路 | 实测 | 局部接入 | VPT前四段为分模式区域和边，后四段为格到区域索引。44EA80同区返回2。 | MAP05有局部实测，MAP44另有区域图接入记录。需核其他场景何时切换到细格搜索。 | [battle_region_routing:7](battle_region_routing.md#L7) · [m3_adventure44:300](m3_adventure44.md#L300) |
| F12 | 细格搜索 | 实测 | 局部接入 | 437E40搜索、节点池和地图查询决定路径包。直达要求全段通行，沿方向搜索可截到阻挡前。两者各128组对照一致。 | 工作区寻路试点有34项映射和局部差分报告，含20项标为已验证。该状态不外推到整条移动链。 | [battle_pathfinding:3](battle_pathfinding.md#L3) · [pathfinding:1](../prototype/sim/pathfinding.gd#L1) · [七项对照](game_mechanisms.html#activation) |
| F13 | 主路径与局部避让 | 实测 | 局部接入 | 单位偏移2F4保存主路径、3E0保存局部路径。阶段3领点，阶段4重评局部路径。 | 现有常规和地下城导航有不同入口。需按同地图、相同占用核对路径切换。 | [battle_route_admission:7](battle_route_admission.md#L7) · [school_sortie_session:504](../prototype/sim/school_sortie_session.gd#L504) |
| F14 | 受阻改道 | 实测 | 局部接入 | 下一格和目标都被占时，470840释放本次预约，43D660按移动类型等选替代格。 | 已有声明布局下的改道证据，未覆盖多单位同帧争用。 | [battle_nearest_free:3](battle_nearest_free.md#L3) · [shared_battle_controls:15](shared_battle_controls.md#L15) |
| F15 | 移动步进 | 实测 | 局部接入 | 476680阶段7领路径段，8选下一格，9检查到位，地形影响速度。 | 需要对照逐帧坐标、占用和到位发布时点。重制已有按场景选择移动路径的分支。 | [battle_unit_movement:9](battle_unit_movement.md#L9) · [school_sortie_session:539](../prototype/sim/school_sortie_session.gd#L539) |
| F16 | 巡逻与增援 | 实测 | 局部接入 | T0041按十个计时器触发两组增援，人物出场须承接实际阵营和位置。 | 行为23由两表进入自由巡逻，三种转向均走细格截取。MAP41有十人样例。增援批次、巡逻与动态选组仍需跨图对照。 | [school_november_forty_one:7](school_november_forty_one.md#L7) · [school_sortie_session:938](../prototype/sim/school_sortie_session.gd#L938) · [七项对照](game_mechanisms.html#activation) |
| F17 | 开场脚本预检 | 实测 | 局部接入 | T0005首次检查后由4549D0重新绑定同一子段，程序计数归零，清预检查标志。 | 有独立原版执行和开场投影。其他场景是否都遵循同一预检路径待核。 | [school_script_preflight:5](school_script_preflight.md#L5) · [school_script_opening:5](school_script_opening.md#L5) |
| F18 | 对话计时 | 实测 | 局部接入 | 4CCB90先保存计数加一，再用旧值比较，限值30在第31次解除等待。 | 原版有边界记录。章节解释器直接跳过12，战术对话需另查等待与世界暂停之间的联动。 | [school_vm_panel:7](school_vm_panel.md#L7) · [school_ybc_player:270](../prototype/sim/school_ybc_player.gd#L270) |
| F19 | 友方光墙 | 实测 | 局部接入 | 首战三段光墙角色号均为411。友方能穿行，目标被占用时另分配落脚格。 | 已有透明度和通行记录。其他阵营的可穿行性、破坏后占用变化尚待核。 | [sortie_light_wall:3](sortie_light_wall.md#L3) · [sortie_light_wall:7](sortie_light_wall.md#L7) |

## G 数值、技能与事件

| 编号 | 机制 | 原版证据 | 重制判定 | 规则或待解入口 | 接入边界、差异与核对点 | 证据 |
|---|---|---|---|---|---|---|
| G01 | 战术随机数 | 实测 | 局部接入 | 467E00先取旧状态高16位并掩至32767，再以48D159E1乘加1按32位回绕。 | 重制有相同生成器。取数者、取数次数与先后仍会改变结果，另分授课和掉落随机源。 | [battle_hit_damage:13](battle_hit_damage.md#L13) · [school_native_battle_rng:1](../prototype/sim/school_native_battle_rng.gd#L1) |
| G02 | 物理命中 | 实测 | 局部接入 | 命中余量扣地形修正的回避和掷值。有回避时低于5走暴击路径，至少95或余量为负会落空。 | 原版基础样本已跑。需按同一输入核普通、强制分支及边界，旧早期笔记只作线索。 | [battle_hit_damage:13](battle_hit_damage.md#L13) · [battle_mechanics:119](battle_mechanics.md#L119) |
| G03 | 伤害打包 | 实测 | 局部接入 | 物理威力含浮动，扣地形修正装甲。48AC90将低16位取负写入有符号短值，后续再消费。 | 打包、命中分类和生命变化分三处核。大数溢出在常规战果中不易暴露。 | [battle_hit_damage:15](battle_hit_damage.md#L15) · [battle_hit_damage:18](battle_hit_damage.md#L18) |
| G04 | 魔法与固定效果 | 实测 | 已见差异 | 488BC0中命中特效非零且主表+5为2时，模式1–3走4826F0减抗保底1，4–6走482810加随机余数，浮动零时不取数。技能29第四属性100，效果3032入队前数值10至19。 | 重制对29跳过浮动取10。原版从482B50进入，单个目标消耗4次随机。484080另有固定值代码，未见此链调用它。尚未比较最终HP。 | [482b50:47](../analysis/decomp_all/482b50.c#L47) · [488bc0:289](../analysis/decomp_all/488bc0.c#L289) · [488bc0:339](../analysis/decomp_all/488bc0.c#L339) · [482810:17](../analysis/decomp_all/482810.c#L17) · [484080:71](../analysis/decomp_all/484080.c#L71) · [mechanism_probes:116](../devtools/mechanism_probes.py#L116) · [school_sortie_session:1510](../prototype/sim/school_sortie_session.gd#L1510) · [school_sortie_session:1524](../prototype/sim/school_sortie_session.gd#L1524) |
| G05 | 属性与技能修正 | 实测 | 局部接入 | 488AF0先合并基础与地形，允许时依次调48A260命中、48A380威力、48A730浮动。模式取6D4E58行内+1、+4、+5。4DEAF0在738AF8的状态11槽。 | 纠正旧表把浮动当命中、把状态回调当通用等级函数的解释。99项模式、10个出击命令编号和70个状态槽分别列。仅29做了本轮数值复测。 | [488af0:17](../analysis/decomp_all/488af0.c#L17) · [4de8f0:15](../analysis/decomp_all/4de8f0.c#L15) · [48a730:1](../analysis/decomp_all/48a730.c#L1) · [4dea30:1](../analysis/decomp_all/4dea30.c#L1) · [4deaf0:1](../analysis/decomp_all/4deaf0.c#L1) · [school_sortie_session:116](../prototype/sim/school_sortie_session.gd#L116) · [mechanism_probes:100](../devtools/mechanism_probes.py#L100) |
| G06 | 恢复与资源 | 静态 | 局部接入 | 492C20恢复量由基础值和属性比例组成，恢复和MP各有事件入口。 | 48号技能在一月分支有20次恢复记录。自然恢复、倒下和满值溢出的交互待核。 | [battle_mechanics:179](battle_mechanics.md#L179) · [sortie_skill_visual_coverage:30](sortie_skill_visual_coverage.md#L30) · [school_sortie_session:1100](../prototype/sim/school_sortie_session.gd#L1100) |
| G07 | 附加状态 | 实测 | 局部接入 | 492320、492680按记录+7第四属性分五档，成功调4902E0清16字节槽。490180负责施加，冲突时只清旧项，否则新优先级不低于原值才可替换并回调。 | 50对14、51对15为冲突例。490A50中时长0不倒数，正时长减至0清槽。重制有护盾和毒等分支，未逐槽验证冲突与跨层清除。 | [492320:39](../analysis/decomp_all/492320.c#L39) · [492680:1](../analysis/decomp_all/492680.c#L1) · [4902e0:16](../analysis/decomp_all/4902e0.c#L16) · [490180:33](../analysis/decomp_all/490180.c#L33) · [48ff70:34](../analysis/decomp_all/48ff70.c#L34) · [48fe50:25](../analysis/decomp_all/48fe50.c#L25) · [490a50:20](../analysis/decomp_all/490a50.c#L20) · [mechanism_probes:142](../devtools/mechanism_probes.py#L142) · [school_sortie_session:1560](../prototype/sim/school_sortie_session.gd#L1560) · [school_sortie_session:1587](../prototype/sim/school_sortie_session.gd#L1587) |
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
| H06 | 四塔六泉 | 实测 | 样本吻合 | 四塔先于时间和可战人数。缺泉请求8，齐泉无伤亡2、有伤亡5。塔不足则先查剩余时间为零请求11，再查无人可战请求14，否则继续。 | 原机器码96组覆盖优先级及六种人物状态，所列分支与重制末层选择一致。停在454AB0请求入口，未复跑完整三层胜利。 | [434770:17](../analysis/decomp_all/434770.c#L17) · [431dd0:1](../analysis/decomp_all/431dd0.c#L1) · [430ba0:1](../analysis/decomp_all/430ba0.c#L1) · [430df0:1](../analysis/decomp_all/430df0.c#L1) · [school_fourteen_dungeon:113](../prototype/sim/school_fourteen_dungeon.gd#L113) · [mechanism_probes:66](../devtools/mechanism_probes.py#L66) |
| H07 | 城堡与参战选择 | 实测 | 局部接入 | 任务18可参战或不参战，两路均能到7/3，场内另有城堡和增援次序。 | 试玩已有战败、胜利和不参战记录。默认新局无法连续进入该月。 | [m3_battle_map_coverage:35](m3_battle_map_coverage.md#L35) · [school_native_departure:25](../prototype/sim/school_native_departure.gd#L25) |
| H08 | 救援与治疗 | 实测 | 局部接入 | MAP21涉及治疗与胜负边界，MAP24有救援和双首领退场，战后另有三次入队。 | 各有路线和局部条件核对，尚缺全套结果与人物副作用交叉比对。 | [m3_battle_map_coverage:37](m3_battle_map_coverage.md#L37) · [m3_battle_map_coverage:40](m3_battle_map_coverage.md#L40) |
| H09 | 冒险44同操作 | 实测 | 已见差异 | 既有19人原档对照，原版击破14、经验320592。 | 重制击破9、经验324144，返校3000字段中19项不同。上次结果需在当前寻路试点上复验。 | [m3_battle_map_coverage:135](m3_battle_map_coverage.md#L135) · [m3_adventure44:269](m3_adventure44.md#L269) |
| H10 | 连续场景 | 实测 | 局部接入 | 6AD1D0每场景42字节，后继为正时经4536C0检查继续条件，负一时453890合并。 | 14至16、37至40、48至68三条链有记录。层间累计贡献、倒下与生还名单分开传递。 | [school_dungeon_chain:11](school_dungeon_chain.md#L11) · [school_dungeon_chain:17](school_dungeon_chain.md#L17) · [m3_battle_map_coverage:125](m3_battle_map_coverage.md#L125) |
| H11 | 四层迷宫 | 实测 | 局部接入 | 任务37在13/5进入场景37至40，对应地形72至75。前三层共用T0037，末层转T0040。 | 已有学校接续和末层撤离样本。每层脚本、地形、场景号须分别追踪。 | [m3_adventure37:5](m3_adventure37.md#L5) · [m3_battle_map_coverage:131](m3_battle_map_coverage.md#L131) |
| H12 | 二十一层迷宫 | 实测 | 局部接入 | 任务48也在13/5开放。前20层共用T0048，依场景号选目标、增援坐标和间隔。 | 试玩20人出发、2人生还，逐层交接并返校。一次路线不覆盖全部随机位置。 | [m3_january_abyss:3](m3_january_abyss.md#L3) · [m3_january_abyss:11](m3_january_abyss.md#L11) |
| H13 | 非学校场景 | 实测 | 明确缺失 | 网络槽64、67、70–73分别指150、151、152、153、154、199。432100给150独立入口，151查四点，152查特定编号，153查45–47，154查两表，199经4313F0统计。 | 初始仅0–10、64–72非零。128槽均合入标志。人为开启73可取199，回读96后编号不符。重制本地会话只收71、42、43、93、94、64、75，拒收上述六个编号。不能把六个编号都计为可玩关卡。 | [432100:25](../analysis/decomp_all/432100.c#L25) · [432100:224](../analysis/decomp_all/432100.c#L224) · [436b40:1](../analysis/decomp_all/436b40.c#L1) · [436c80:1](../analysis/decomp_all/436c80.c#L1) · [436de0:1](../analysis/decomp_all/436de0.c#L1) · [4370d0:1](../analysis/decomp_all/4370d0.c#L1) · [4373a0:1](../analysis/decomp_all/4373a0.c#L1) · [network_battle_session:19](../prototype/sim/network_battle_session.gd#L19) · [network_battle_session:38](../prototype/sim/network_battle_session.gd#L38) · [三版探针](../devtools/mechanism_entry_probes.py) · [场景回读](game_mechanisms.html#reload) |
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
| I09 | 章节097L | 实测 | 常规未开 | 097的+7C0运行171。4D1560初选1，仅严格更大才替换，扫描1–11。+8A4比较12，命中才跳+AFE，再由+B30的172转097L。 | 14组输入含12号更高、同分及全负。该选择器不会给12。仅找到这一条脚本入边，独立读章不等于自然结局。 | [4d1560:22](../analysis/decomp_all/4d1560.c#L22) · [mechanism_probes:82](../devtools/mechanism_probes.py#L82) · [m4_story_acceptance:17](m4_story_acceptance.md#L17) · [school_ybc_player:285](../prototype/sim/school_ybc_player.gd#L285) |
| I10 | 新周目继承 | 实测 | 样本吻合 | 角色1至44的七能力向下取整减半，反查成长池再算等级。清个人消费，300项评级置5，360项物品按位保留。 | 四至五周目样例在4/1重读，198356字节整档相符。其他周目与异常名单未穷举。 | [m5_endings_and_cycles:20](m5_endings_and_cycles.md#L20) · [m5_endings_and_cycles:28](m5_endings_and_cycles.md#L28) |
| I11 | 旧学年档导出 | 实测 | 局部接入 | 原档带角色记录。旧重制学年档另靠操作序列重建毕业状态。 | v40有1700步冷重放记录，未保存的原始字段需区分初始化来源。 | [m5_endings_and_cycles:32](m5_endings_and_cycles.md#L32) · [m5_endings_and_cycles:34](m5_endings_and_cycles.md#L34) |
| I12 | 模组与存档隔离 | 静态 | 局部接入 | 重制扩展功能，单列以免计入原版机制缺口。 | 试玩可替换技能名和部分行走规则，按包摘要分槽。默认学校没有对应工具栏。 | [m6_mods:7](m6_mods.md#L7) · [m6_mods:11](m6_mods.md#L11) · [school_playground:166](../prototype/ui/school_playground.gd#L166) |
