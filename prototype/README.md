# prototype/ — Godot 4 复刻原型

运行项目（F5）进入 `game_entry.tscn`，片头结束或点击跳过后进入原版标题。需要开发试玩时，打开 `school_playground.tscn` 按 F6。[玩家入口与存档](../docs/original_player_entry.md)

2026-11-14新增开场接续：第五周「战斗操作试验」现在先播放十段原文对白，在原脚本
四处确认点等待，最后选择「开始操作」进入现有战斗。对白期间作战冻结，Esc可结束；
与结果消费、结果页及返回学校准备组成同一试验会话。未接原世界波次或正式通关。

2026-11-14：`sim/tactics_result_consumer.gd` 新增来源推导的结果消费状态机，显式处理
首次恢复后读取完成值、可选回放记录调用及另两次恢复；通过
`TacticsResultTransition.after_waits()` 连接既有场景5分派预测。现已另接入第五周
「战斗操作试验」：清初始敌人、全员倒下或主动结束后，完成消费、显示结果页，再返回
学校准备；暂停也可结束，重开重建初始队伍。该返回不使用场景5投影，不执行原外层
清理、发奖励或写存档，也不计原生连续验收。见
[逻辑还原与正确性未知](../docs/terminal_logic_reconstruction.md)。

开发试玩入口 school_playground.tscn（图形化学校养成试玩，2026-10-09）。独立4月第4周会话支持编班、选课、成长与MVP，再播放Chapter016/017的109页原版剧情，完成后一次推进到4月第5周。Chapter018有126页，结束后可进入原版BG002_B职务室、阅读Chapter205的32页巡逻班对白，再调整第五周教师与学生。点击「必修冒险 · 出发准备」显示当前队伍，实际冒险战斗暂未开放，授课保持锁定。存档version4兼容version1/2/3，十项指纹未改。

本轮完成原版首句的真实纹理上传与自然文字/VM返回。三种编班案例完整比较八个父阶段后，显式绑定仍存活的32位真实设备，执行原创建/描述/锁定/像素转换/解锁和GDI清理。首句行数1，PC232→238；同一次VM尾部激活首帧，mode3、间隔计数1，还没有完成淡入和对白。Godot地图与十段可读原文预览保持原样。

独立规则比较八个完整区域、四次真实COM调用/外部读取、完整16384字节纹理及填充、原栈参数、765720记账和54项面板终端记录；三例一致，其余120549305字节保留。最终v2逐例核对固定辅助程序的实际文件身份。Python278项、Godot62套件409项、严格规格30项通过；已有253项实际窗口验收原字节保留。524个历史/运行时/界面/素材文件与十项v4存档指纹不变。原renderer启动、文字就绪、GPU绘图/Present、完整对白和事件/波次仍未执行。

[本轮首句与VM验收](../analysis/school-live-text-final-20261012/README.md) · [来源边界](../docs/school_live_text.md) · [前轮设备可行性](../analysis/school-texture-platform-final-20261012/README.md) · [试玩操作](../docs/school_playground.md)。106项完成仅表示已规划阶段，本地提交未push。下一步继续首句淡入、就绪与下一条原指令，再推进后续对白和事件/波次。

「战斗预览」打开旧 `main.tscn`（MAP01底图、红蓝实时互殴、点选、速度档及研究窗口），右上返回学校试玩。研究窗口的新局/旧返回数据与默认试玩独立。直接运行旧场景：`~/bin/godot --path prototype res://main.tscn`。

操作: `[1/2/3]` 速度 `[空格]` 暂停 `[R]` 新种子重开；点击单位看摘要、点击空地锁格看三层值。

数据来源: `python tools/map_export.py 01` → `data/map01.json`（游戏目录不入库，JSON 入库）。
调色板: `data/terrain_palette.json`（占位语义，直接改颜色即可换肤/魔改）。
可行走规则: `data/walk_rules.json`（占位=object≠0 阻挡；实机对照后改表即改通行语义）。

## 目录

| 目录 | 用途 |
|---|---|
| `sim/` | 战斗模拟器模块（tables/unit/derive/battle_math/engage 已就位），按 openspec change 逐个扩展 |
| `sim/tests/` | 测试（自研 runner）：`~/bin/godot --headless --path prototype -s res://sim/tests/test_runner.gd`（改 class_name 后先 `--import`） |
| `data/` | 表导出 JSON（tools/table_export.py 产出）+ 地图逻辑层 + 文本池 |
| `scripts_gen/` | YBC32→GDScript 转译输出（**不手改**，工具再生成） |
| `assets/` | 离线转换素材（PNG/OGG） |

## 规格锚点（docs/REMAKE_BLUEPRINT.md）

- 格 = 32×16 px 菱形；MAP01 = 64×96 格（2048×1536 px）
- 速度档 1/2/3 ↔ `Engine.time_scale`
- 数据只读 JSON，运行时不解析原版格式

## 运行

本机 Godot 4.7.2 (winget: `GodotEngine.GodotEngine.Mono`)，bash 包装器 `~/bin/godot`：

```bash
~/bin/godot --path prototype            # 窗口运行
~/bin/godot --headless --path prototype --quit   # CI/无头校验
~/bin/godot --path prototype --quit-after 60     # 渲染 60 帧自退 (验证通过, RTX 3060 Ti)
```

exe 直达路径 (cmd 用):
`%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine.Mono_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe`

## 战后返回基线 (2026-10-05)

`sim/tests/test_battle_campaign_replay.gd` 已使用实际Battle终局和明确提供的原版场景5回放输入，验证共享目录的评分/成长包/战利品→角色战果→剧情入学→完整周结算→职务室→学校数据初始化。两条源子程序11/8路径的完整角色与学校快照均与同CPU原版报告一致，重复送达不重发奖励或结算；本地伤害、HP和winner不代替原版事件/结果输入。

运行全部离屏测试：

```bash
~/bin/godot --headless --path prototype -s res://sim/tests/test_runner.gd
```

当时39套件284项Godot测试通过；Python279项已于返回变更13/13验收时通过。主窗口“返回流程演示”变更3/3完成：选择两条源路线之一，运行本地战斗、确认战果，再浏览学校学生名单和详情。可重开或返回默认战斗，操作说明见 [返回流程演示](../docs/campaign_return_ui.md)。这是有来源的数据演示，教师课程、编班/排课、完整战术VM和存档仍未开放，完整学校就绪标记保持false。完整来源及边界见 [战斗返回审计](../docs/battle_return_audit.md) §57–69。
