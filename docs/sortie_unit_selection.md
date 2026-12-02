# 公共战场的单位命中、选中图与人物面板

### 原版如何确定哪些像素可以点中单位？

工作槽构造器按角色编号从 `615EAC + 2 × 角色编号` 取一字节，写入 `work+502`。`46FD70` 用这个值索引 `615E5C` 的四个有符号字节，依次为横、纵中心偏移以及半宽、半高。脚点采用移动中插值的位置，两个坐标轴都包含边界。3 号学生的四字节为 `0,-26,18,26`，389 号守护塔为 `0,-62,22,72`，大型角色还有非零横向偏移。公共视图在同一脚点深度使用相同的绘制与点击顺序，头像区域优先接收选择。[选择分支的原始 REA 记录](../analysis/rea-sortie-controls.json)　[本轮命中表原字节](../analysis/rea-sortie-unit-display.json)

### 头顶的图来自哪里？

`46D107` 读取选中位 `work+28C`，`46D112` 压入绘制参数 `352h` 后调用 `472860`。`466212–46622B` 将第 1 块、第 `41h` 个程序装入公用动画状态 `+109388`。`472893–4728BE` 使用这份状态、绘制坐标和排序参数提交图像。原档 `DATA/DXANIM/EFCT.BIN` 的该程序循环播放 632–639 八张图，每张 5 个动画时钟，每层位置均为 `(0,-55)`，另叠加各自裁切偏移。重制直接读取该档内的 BMP 与画布记录。[REA 调用与字节](../analysis/rea-sortie-unit-display.json)

已有隔离客体的 MAP01 八方向移动取样提供 23 张原图。按脚点和裁切元数据定位，在横纵各一像素的采样偏差内，有 22 张的所有可见前景像素与原图的 RGB555 完全相同，覆盖全部八帧。`direction-0-3.png` 的最佳匹配为 209 个可见前景像素中的 130 个。该样本其余像素的产生条件，以及各关原生渲染时钟与重制时钟的逐帧相位，仍待确认。[逐像素复算](../devtools/verify_sortie_unit_sources.py)

### 普通行走朝向如何区别于设施的阵营图？

移动角色的北、东北、东、东南、南、西南、西、西北使用原方向码 `8,9,6,3,2,1,4,7`。原档导出的 `N` 槽标的是键位 2，读取时按原方向码映射。`46C040` 的角色表把 387–406 及 411–414 交给 `46C290`，后者依据阵营关系选择键位 3、6、9 或 2。公共战场依当前单人阵营表选择相应姿态，泉、塔和箱子的占领条沿用 `46D6F7` 处的角色分支。无窗口回归逐单位读取原版动作程序与翻转位，核对 MAP02 的 56 个实例和 MAP31 的 39 个实例的全八向静止和移动姿态。[回归](../devtools/verify_sortie_unit_display.gd)

### 后续关卡面板显示的是谁？

面板按当前单位的角色与职业编号读取原版繁中姓名、职业、状态表（`6162AC`、`616AAC`、`617AAC`），生命和攻防从当前战斗会话获取。场上角色的等级、攻击作用半径、附加状态可从实有的 176 字节记录读取，已投影的学生使用自己的职业攻击记录。MAP31 的 1237、1236、1235 号实例分别显示「加德摩斯」「派洛斯」「休迪」，职业均为「受傷的重戰士」，保留独立的控制编号。MAP02 的泉与宝箱分别读出半径 3 和 16。测例还覆盖等深遮挡、护送生退出后的选中清理及头像命中。[原表数据](../prototype/data/school_battle_display_names.json)　[战场回归](../devtools/verify_sortie_unit_display.gd)

### 怎样复核？

本轮 Windows REA 6.4.0 使用 Ghidra 12.1.3 打开固定映像 `analysis/hermit_game.exe`，SHA-256 为 `588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005`。两个 `procedure_assembly` 地址为 `466000`、`472860`，四个 `read_bytes` 地址和十进制长度分别为 `466212/30`、`472893/48`、`615E5C/80`、`6161B2/38`。完整会话的十次调用保存在 F 盘 `.venv-audit/native-worker/shared-sortie-20261202/selection-rea/queries.jsonl.gz`，22,442 字节，SHA-256 为 `f400c63f883c67c7d29742150b4a37a9ae2a222c233bb9027644237408aa4398`。简要记录保存了 REA 的证据编号、汇编和原字节。[简要记录](../analysis/rea-sortie-unit-display.json)

从仓库根目录执行以下两项检查。原图复用 `.venv-audit/native-worker/map01-gestures-20261202/native.zip`。Godot 检查的两个参数依次为四月第二周的学校档与映像的绝对路径。

```sh
.venv-audit/Scripts/python.exe -m devtools.verify_sortie_unit_sources
bash .venv-audit/native-worker/shared-sortie-20261202/test-gd.sh devtools/verify_sortie_unit_display.gd "$(cygpath -aw .venv-audit/native-worker/new-game-flow-big5-20261202/returned.sav)" "$(cygpath -aw analysis/hermit_game.exe)"
```
