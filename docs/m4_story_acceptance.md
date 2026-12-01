# M4 剧情验收

从 Godot 学校界面打开「剧情章节」，选择章节，读取原版学校存档，即可使用存档中的名册、评级与个人消费推进对话。选择「开始章节」可从同一初始状态重试其他选项。学年试玩中的冬季剧情也使用此解释器。

## 验收结果

两端从十二月第 1 周的同一份 34 人学校存档取数。原版侧在 Unicorn 中运行已固定 SHA-256 的原程序 x86 剧情调度与状态处理代码，使用发行版 Big5 章节资源，并为呈现和玩家输入提供适配。重制侧以 Godot 无窗口运行玩家入口使用的解释器。每条路径从指定章节独立开始。CHAPTER309 另有原版与重制版在隔离虚拟机内从出击到返校的实玩记录。

| 核对项 | 结果 |
| --- | --- |
| 章节与路径 | 153 个入口、186 条路径均到达 END，跨章替换顺序一致 |
| 剧情与菜单 | 16,918 条实际台词记录、9 次选项决定，文本索引、顺序、选项与页面文字通过核对 |
| 状态 | 249 条有序事件记录一致；逐例核对章节前后的学生、教师、可用位、班组、带队教师、背景和两项事件旗标 |
| 分支输入 | 157 例保留存档字段；29 例在同一存档的工作副本上指定评级或个人消费，覆盖三处评级入口和 11 个可选的消费优胜者 |
| 重复入队与离队 | CHAPTER309 两个选项退出时仍为 34 人。CHAPTER082 离队时同步清空对应班组槽 |
| 章节退出与返校 | CHAPTER309 两个选项的退出旗标均为 (9, 0)，十二月第 2 周返校时均为 (11, 1)，顺序为 0x7a55f6、0x7e11a0 |

CHAPTER097 的原版选择器比较成员 1 至 11，消费相同时保留较早成员。CHAPTER097L 以章节入口单独验证。逐章对照覆盖剧情读取和事件结果；图像、动画、音轨同步与跨周目的成长继承分别属 M6、M5。

## 复跑

在仓库根目录、装有 Unicorn 的 Python 环境执行以下命令。将 GODOT_EXE 替换为本机 Godot 控制台可执行文件路径。验收程序校验原程序、原存档与章节身份，在项目专用目录生成临时记录，退出时自动清理。原存档默认位于 F 盘项目的 .venv-audit/native-worker/m3-new-baseline/school-12-1.sav，可用 --save 指定相同字节的副本。

```sh
python -B -m devtools.verify_m4_corpus --godot "GODOT_EXE"
python -B -m devtools.m4_original_regression
python -B devtools/compare_native_chapter309.py .venv-audit/native-worker/m3-new-baseline/school-12-1.sav analysis/m4-chapter309-paired.json.gz
```

原版可执行文件、存档、逐例记录的 SHA-256 和对照计数见[全章节验收摘要](../analysis/m4-corpus-acceptance.json)。两个选项的虚拟机时序、名册及旗标采样见[CHAPTER309 对照记录](../analysis/m4-chapter309-paired.json.gz)。
