# 第一、二场的战果画面

普通学校从原档进入 MAP02 时，成绩页使用本场会话的计分、人物数据和掉落。MAP01 复用同一张成绩页，继续按钮仍交给首场自己的成长和返校流程。后续出击只有拿到原始学校席位和受支持的计分结果时才使用该页。切换楼层继续使用原有按钮。读取席位只增加了会话内数据，不改变学校存档与历史回放格式。

## 原程序

- 原资产 `DATA/TACTICSRESULT/TACTICSRESULT.BIN` 的 SHA-256 为 `114592751bc2f93c9322bc46d12e9de2d61631c03de76fd717bcda371f090f21`。0 号图为物品，1 号图为背景、评价及数字，2 号图为学生的名字与立绘。
- `4A95F0` 从 `7AAA22h + 28 × 班级 + 2 × 席号` 读取五班各四席。`4BBD40` 依每席出击索引写入角色、击破、贡献、状态和个人所得。原席缺人时，`4BAE30` 绘制原色值 `A0010101h` 的 97 × 118 遮罩。
- `4BBD40` 写入 `+3C` 新累计、`+40` 本次所得、`+44` 旧累计。`4BAE30` 分别在 y=198、230、258 显示。首场此前交换了前两栏，旧累计为零时两栏恰好相等。原程序向带符号短整数累计贡献、再将负值归零。`4BB520` 独立控制千位分隔符的宽度预留和可见数字后的实际绘制。
- `4BAE30` 还读取本场的时间条件、单位条件和 7 × 10 个掉落位置；右侧学生的名字、立绘及个人计分均由其原角色号定位。通用场景原有的鼠标处理负责确认和下层按钮。原程序另画鼠标、在确认时有短暂的按钮按下效果；本次比对范围为成绩页内容。

## 复验

用 `devtools/verify_player_first_battle.gd` 传入原版第一周 `prebattle.sav`，实际三次打到评价 1、3、5，所得分别为 16533、14877、9298；确认、取消、撤退路径均通过。

将既有 `battle-presentation/campaign-final-new.zip` 中的 `school-week2.SAV` 和 `campaign-final-resume.zip` 交给下面两项检查。第二场原档 SHA-256 为 `5e29ed0c21735c8842986abe07802673b51625be64fdbd1e903f32c6f8a7df72`。验证器按封存的 V100 规则，在普通学校入口读取原档并重放 7335 帧。评价为 3，新累计 45326、本次所得 28793、旧累计 16533。实际三个角色为 3、4、9，掉落在第六行有 46 和 41，第七行有 5 和 14。

```sh
godot --headless --path prototype --script ../devtools/verify_sortie_result_sheet.gd -- "$WEEK_TWO_SAVE" "$RESUME_ZIP" "$OBSERVATION_JSON"
python devtools/verify_sortie_result_sheet.py "$OBSERVATION_JSON"
```

Python 检查在已核验 SHA-256 的原程序中执行 `4BAE30` 和 `4BB520`，截取纹理与矩形提交。真实席位与错开席位的两个案例，各有 85 次提交在目标坐标、图页、源矩形、遮罩颜色和次数上全部吻合。错开席位是测试输入。这项检查没有比较最终图像像素、鼠标、转场时间或绘制队列内部顺序。

## 实际窗口

在通过隔离预检的繁中客体，使用原版第二周返校档。框选三人、切到待命、直接向出口 (32,118) 行军。三人途中倒下，推进撤退对话进入原版画面 11。左侧三行依次为 25458、8925、16533，右侧为三名实际学生，第四席为空，奖品落在普通行。退出后核对原档和选项摘要一致。复现入口为同目录部署的 observe_second_result.py，参数为客体测试目录和新的字母数字标签。首次采集使用同路线的开发版，报告中的逐秒记录键名为 route。

重制版连续路线先打南部目标再出场，实际成绩页为 45326、28793、16533。两条路线可直接对照栏位、人物席次、遮罩和奖品分组。两场战果不同，数值与贴图按上述同输入原指令检查验收。原版直奔出口的逐次接敌仍待对齐。

最终成绩页复测从空目录 New Game 进入，进程 1220 完成首战、返校、保存退出。第二周档 SHA-256 为 1973f4f83551b4508683c2fdadfca9aedf9789d1b409b594b71e47ae2eefe176。进程 1572 从标题读回该档，完成第二场，返校至 4 月第 3 周，重新读回进度并核对学校状态。两场均实际框选、分兵、改令、集合、切换策略、施法和边缘滚屏。

证据目录在 .venv-audit/native-worker 下。

- result-sheet/rea/queries.jsonl.gz，39336 字节，SHA-256 e9d5e85de73555f81e2f767f40a650daac211882712f2e2172519b650769a59f。
- result-sheet/calls.json，5798 字节，SHA-256 aa760df513e00eea50f3464b7392627d973225873e2d4268ba95f88dff0e3760。
- sortie-visual-survey/nativeResultExit.zip，579903 字节，SHA-256 e15373fba3051fbcd146e2d7eb6463c8965a3b4dddad330bfe8502ca52e86a80。
- sortie-visual-survey/campaign-result-confirm-new.zip，1362935 字节，SHA-256 641bdc7ba8511dc4a6c825b1cf133a174e12a348036da94df664545f2a2327c5。
- sortie-visual-survey/campaign-result-confirm-resume.zip，1538416 字节，SHA-256 1f4f4652bd0d87e99592c793cdeca36abe7859a09cd1d557ad2a6475fbdf08a2。
