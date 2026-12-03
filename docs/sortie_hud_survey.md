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
