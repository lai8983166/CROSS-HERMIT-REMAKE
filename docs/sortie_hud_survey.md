# 同档战场界面对照

固定四月第一周学校档，使用两版的正式战场。一次运行按相同顺序选人、移入指令区、扫过人物面板的全部 24 个原版矩形，切换技能、策略和角色，再移出。原版从标题读档，客体内送鼠标输入。Godot 从读档和出击入口创建正式场景，投递视口鼠标事件，等待绘制后读回窗口。两版按玩家操作对齐。移动速度和出手时钟须另用动作检查，两个窗口的整帧时间不同。

## 重跑

沿用已有的 Windows 客体隔离和图形预检，客体系统代码页为 950。以下命令在已部署引擎、dotnet、project 和 prebattle.sav 的独立客体测试目录执行。将 devtools 的 run_sortie_hud_survey.py、observe_map01_gestures.py、capture_player_april.py 和 sortie_hud_survey.json 放在测试目录，将 capture_sortie_hud_survey.gd 和 verify_shared_sortie_orders.gd 放在其 project 子目录。每次选新标签。

```text
C:\ChaomofaWorker\Python\python.exe run_sortie_hud_survey.py C:\ChaomofaWorker\battle-presentation original hud-survey-native
C:\ChaomofaWorker\Python\python.exe run_sortie_hud_survey.py C:\ChaomofaWorker\battle-presentation remake hud-survey-before
```

将两个成功的同名 ZIP 取回 F 盘，运行下列比对。首个参数也可以使用同一操作表的封存原版采样。调整操作表后需重采两版。

```text
python devtools/compare_sortie_hud_survey.py hud-survey-native.zip hud-survey-before.zip
```

每步分别截取人物面板、命令按钮、文字说明与小地图，保存选择名单。原版还记录帮助类型、行号、启用标志、非空行掩码。比较器输出两版之间的像素差、每一版相对上一步的变化量，以及四行说明相对同版空白区域的着色量。选择名单不同或一方有明显反馈而另一方没有时列为候选。动态人物、字体和小地图时间差都可能造成候选，须查看同一动作的原图和状态再归因。

## 原程序依据

REA 6.4.0 查询 49C400、49C560、49C670、49C850、49C9B0 的函数体和两组原始矩形。战术更新先按指针位置选择说明类型和下标，有变化才按原表准备文字。人物区域取自 61AEA8，索引 15 被显式跳过。命令区域取自 61ADB8，通用说明、策略以及装备技能走各自的表项。技能项在战场通常只有标题；学校购买页面使用另一份说明。49C850 在 x=465、y=697/718/732/746 按非空位绘制。原程序哈希见 [既有原版依据](terminal_rea_wait_route.md)。

## 首次实测

44 步的选择名单全部一致。第一次可见分歧是点选队长后，把指针移到普通攻击按钮。原版亮起四行说明，共 4067 个像素改变，旧版同区改变 0 个像素。之后悬停 HP 时原版有三行、1974 个像素变化，旧版仍为空。24 个属性格中，原版有 22 个能显示文字。策略和已装备技能在旧版已有响应。画面比较共标出 32 个候选，同一个缺失的说明在移入、切换和移出时会被多次标出。

本地证据位于 .venv-audit/native-worker/sortie-visual-survey。两版各截 176 个区域，ZIP 内按内容去重。标识如下。

- hud-survey-native.zip，2271880 字节，SHA-256 ea6ce84641e55d3143070197d3e8bea1cba181dee4b74f0faf580caae20bbee9。
- hud-survey-before.zip，2555718 字节，SHA-256 1785641ad16e3b1913651636f4b1624932a06142b1605e68b8f00a47d6b7119e。
- rea-help/queries.jsonl.gz，22093 字节，SHA-256 a4c5194f56849f6a30d0ad9ab565aaf935736a332b1478ba49eb53a23fb17480。
- rea-input/queries.jsonl.gz，23383 字节，SHA-256 bb770faeaba5a827bcf5b518012c8bea19ca41f9dd97a56b15c18848482ceffb。

## 公共战场说明修复

正式界面读取原战场的 24 个属性区域、20 个指令位置及公共、策略和技能文本表。旧版缺失的 22 个有文字的属性区域及四个左侧命令现已显示。原版空白项、指针移出、人物切换、技能标题均按同一套查表规则处理。

首战重新执行全套 44 步。逐步以原进程选中的表项读取原镜像文本，与 Godot 的完整字符串、窗口中四个行位的显示情况及角色选择名单核对。两份学校档另外实际点普通攻击按钮，标题随普通／技能模式来回切换。首战截图仍可看到系统字形、英文宽度不同，尤其是“其他”说明的末行。

给比较命令追加 `--verify-help analysis/hermit_game.exe` 即可执行上述文本和可见行断言。单独复测前两场可在相同客体工程运行 verify_shared_sortie_help.gd，传入 prebattle.sav 和 returned.sav。

- hud-survey-rendered.zip，2873060 字节，SHA-256 374e2b71b891e1a602e9059f14be22ff043db3b2ba13b25dc15ecb06d80e98f9。
- help-modes.log，346 字节，SHA-256 1f50406fa13168dfa12704567a01f1739debdaa38215c292a45e7273fb32cadf。

## 原字形和字距

客体 Windows 为原版 12 像素字型请求选中「新細明體」（PMingLiU）。同一字体集合的首个字体 MingLiU 使用固定英文宽度，A 在两者中分别为 8 和 6 像素。Godot 现在在加载集合前指定字体序号，启用原点阵，使用独立字宽绘字。缺少该字体的系统沿用已有字体。未另行分发字体文件。

首战 44 个操作逐一扣除同版空白底图后，原版与重制版的文字像素差全部为 0，含中英混排、符号、空格、四行说明和移出。用 `--verify-help analysis/hermit_game.exe --verify-glyphs` 复验。在已恢复文字但未修复字距的窗口采样上同一断言会失败。最终文件 hud-survey-final.zip 共 2870844 字节，SHA-256 1c0a2553a41424ca3e63ec753e0702285f97d2ddd18139cf757eb65921476a6a。

## 顶栏的剩余时间

最短复现是从第二周学校出击并开始操作。此前两关的时限栏固定显示横线。原版首关无限时，第二关显示 20 分钟。第二关撤退现场的战术时钟为 3404，已用 56 秒，剩余 19 分 03 秒。两项分别舍去不足一秒的部分。

REA 6.4.0 查询了 467AA0、467B60、467C20、472F40、472BF0。原版从关卡初值建立上限、剩余、经过三个计数，战场运行时推进，绘制时分别除以 60。原任务配置第 16 字节以分钟为单位，255 对应无限。正式界面按本层配置和战术时钟的半步显示，取 COMMON 第 20 张图，使用原数字、冒号、斜线和横线。[任务时限换算](../prototype/sim/school_adventure_handoff.gd)

在客体用 verify_sortie_clock.gd 从两份学校档正常出击，检查第 0、1、59、60、61、3404 拍与暂停。将独立存档目录内该次生成的 PNG 放在同一 ZIP 根目录，交给 verify_sortie_clock.py。后者执行原版 467C20 的指令，按实际提交的 300 个矩形重建期望图，12 个窗口样本全部通过。特殊加速模式下 415040 的扣时量还需独立对照。

- rea-clock/queries.jsonl.gz，25642 字节，SHA-256 5e0cb39cc3ed1f1bf517e5e83c0ea17c9d97fa3056321be6eea5895a01d3ed8e。

- time-bounded-window.zip，71796 字节，SHA-256 db62712ce91569af8c785b1dfc62aad8c35e837e335ec79c99e85da293ee5720。

- time-bounded-window.log，318 字节，SHA-256 da0d0b6fc28d7a5f4e65943e8a313a31108c1a369e04c7a0b6cf338ab43ca74f。

## 队伍头像、编组和血魔条

同档进入第二场，不下令就能看到第一处分歧。旧界面缺编组号，魔力条偏黄。单击第一张头像再框选三人，旧界面只画黄框，倒下后仍显示原色。

REA 6.4.0 查询 46DB20、46E3D0、49AB60、49AD90、46E0F0。46DB20 读记录状态和工作区选择位，活动选中用两层绿框及 90h 色值。实测原图通道加 32 并截顶，按比例提亮在第一人脸上仍有 1945 个像素超差。状态 3、4 分别保留红色和暗红色。46E0F0 画 50×9 深灰底及红绿条，调用 4944A0 检查组内成员，再从记录 +98h 取组号交给 472B90。界面从学校座位或出击编组读组号，不改存档。未独立验证临时改组、离场闪烁和非满条的舍入。

在合格客体运行 observe_second_portraits.py 和 verify_sortie_portraits.gd，后者沿用双档窗口驱动。将四张裁图置于 ZIP 根，运行 verify_sortie_portraits.py 原版包 窗口包。检查全部九个 50×57 区域，不含旁边随时间变化的时钟。三人未选、单选和全选最大通道差 1，旧包被拒绝。倒下与移除另用窗口合成状态核验颜色，未当作原版实战对照。以下文件在本页同一调查目录。
- rea-portrait/queries.jsonl.gz，24957 B，2e81200713c7854a1ae5edbeb2ed241f8606936e42fcec7533f061b7df75e4dc
- rea-badge/queries.jsonl.gz，23028 B，7c384086b8b5d255fa1fd38474405beb4b2dd9b6a19471b4fdbd0d240813ca70
- rea-number/queries.jsonl.gz，22360 B，b3fb917085e60e7eb63eced55e59aa643b838f4d476bddbab7e21b4505f9793d
- nativePortraitStable.zip，29804 B，130a95c16517c0861c31b316113556b78059b08b1869b72f17fdadf1d5a1bedd
- portraits-before-window.zip，52852 B，947b28154078602443608b8689670c79774355d99d982794c6a7f5bbb47338af
- portraits-seats-window.zip，47400 B，64fb2bdf98cd3906d379f26c46f3ebc5d59313f73c062ac08885ee3171895e03

## 头像下遗漏的施法与恢复条

首战对自己用 57，观察头像下第三行。此前只有人物脚下有青条。上节 REA 的 rea-number 查询显示，46E0F0 另在头像相对 (1,55) 画一像素高的青条。先取整到百分比，再按 48 像素计算。恢复计数 +10h 优先，准备计数 +0Ch 反向填充。HP、MP 同样分两次取整。两处绘制共用计时，只在最后按各自宽度换算，避免从脚下的 40 像素二次放大。

在合格客体运行 observe_battle_presentation.py，标签以 roster 开头。用 VERIFY_ROSTER_BARS 指向独立输出目录运行 verify_shared_sortie_cast.gd，打包其 PNG 后交给 verify_sortie_roster_bars.py。原版首战采到 153 帧。相对第 30、80、150、168 拍完整条带逐像素相同。第 10、138 拍原版缺帧，只确认重制宽度落在相邻两拍之间。两场 Godot 窗口六个时点青条相同，脚下条及释放效果回归通过。这里未对原版第二场或所有技能逐帧取样。资料同上。
- rosterGaugeOriginal.zip，164261 B，1af0b104c73efd8b569a52f7ba051a1cf5cfddbfeb00edf169b2e04c0a7e3ce4
- rosterGauge-window.zip，2832 B，7f049aa195bcd92a26d54b8cf0198848bd30e55681f9b872e5750129a3acc812
- rosterGauge-window.log，501 B，4b50be3924afecb6c58d4395a5c5d09e29335023a472ce18e69bc5ffe9c494d0
