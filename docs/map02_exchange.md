# 第二次接敌的短程对照

[前一次调查](map02_patrol.md)发现第二轮受伤不同。客体内用 observe_second_exchange.py 和新的字母数字标签复现。它沿用同档出击、框选、待命、直走出口，记录读前读后时钟。只取学生三槽、敌兵 206 和 207。每拍写随机状态、五槽工作区及生命魔力记录相对上一拍的异或差值，直接压缩。其它敌人只记目标变化。samples(path) 可逐拍恢复，截断的记录会被拒绝。

compare_map02_exchange.gd 接受 returned.sav 和这份 ZIP，也能读取原先的稀疏包。旧包比较结果未变。新包 900 至 1550 共 651 拍，326 个偶数边界可比。原版 85 至 94 拍之间设待命，130 拍观察到行军请求。V105 对照在第 900 拍已见学生相差一格。第 1280 拍原版前两人 HP 为 103、63，重制为 115、50。此前稀疏包里的伤亡时刻不能套到这次操作。需要分开核对请求何时生效、受击后是否重算路径及第二次攻击朝向。

本地 .venv-audit/native-worker/sortie-visual-survey 下保留 nativeExchange.zip（59516 B，SHA-256 fc9a9a4bba2ca665f3b50c72d854df6370be95311b6e1dda4d08c1d4f7fd8a8d）和 nativeExchange-compare.log（990 B，SHA-256 6901dce71114821817d4b806f93fd0f59781f514076fe0c910393493bd6a84ea）。
