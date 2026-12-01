# 原版媒体与 Godot 播放

学校的「剧情章节」有 153 份章节脚本；选择章节或按原档重读结局时，解释器沿实际分支把音乐和语音交给两个独立的播放器。「周目继承」中的开场和入校对白也使用这套指令，回到职务室或关闭窗口会停止音频。媒体加载失败会显示路径，仍可继续读对白。存档只保存原有剧情状态。

开发检出的默认资源目录为仓库中的 `CROSS HERMIT/CROSS HERMIT/DATA`。导出后，将环境变量 `CROSS_HERMIT_DATA` 指向合法安装的 **DATA 目录**，保留 SOUND/BGM、SOUND/VOICE 和 OP 的原目录结构。原游戏媒体无需导入 Godot 或复制进 Git。

* 音乐。YBC 63 发起音乐、64 停止。章节引用的编号由原函数 0x4DB060 在 0x6B2CF4 的表中选曲。34 指向 SE-001。Godot 在切换点直接更新播放，原机 90 tick 渐弱尚未复刻。
* 语音。YBC 65 低 16 位从 0x621988 取表，高 16 位索引 MP3。按实际执行的指令换句，下一页没有配音时结束上一句。目录由 `python tools/chapter_media_catalog.py` 复建，涵盖 4,595 个 ID。V019 第一条路径在原指针表中误含垂直制表符，重制使用磁盘上的 V019_001_01.MP3。原安装有 6,211 条 VOICE 文件，其余并非这批章节的指令引用。
* 原片头首镜。在「剧情章节」点击「播放原版片头首镜」，引擎从 OPDATA.BIN 的第一张 DX 纹理按原坐标读取三块图像，播放 OPENING.MP3。时间点与透明度分别来自 0x5063A0、0x524580、0x5246A0，三个矩形来自 0x757DA8。首镜约 4.53 秒，可提前返回。后续实时演出、演示片和片尾的逐镜还原尚待完成。
* 完整视频。「打开过场影片…」使用 Godot 的 Theora 解码器播放用户提供的 Ogg Theora 文件；在 DATA 下提供 `MOVIE/OPENING.OGV` 或 `MOVIE/ENDING.OGV` 时也会显示相应快捷按钮。已检查的繁中安装 DATA 只有 OP/ED 的自绘演出资源，未发现完整的视频容器。这两个 OGV 文件名是重制约定。学校、战斗的全局背景曲及作战单位语音不在本记录的验证范围内。

## 无窗口复验

四月学校的线性阅读页另接通了 CHAPTER016、017、018 和职务室 CHAPTER205，共 267 页。音频按各页在原脚本中的偏移定位；读档或后退时恢复该页的背景曲，保存状态提示刷新时沿用正在播放的语音。CHAPTER205 的这 32 页在原脚本中没有语音指令。

在 F 盘的临时目录中用 FFmpeg 生成一秒的人工解码样片。将项目自己的 Godot 4.7.2 控制台程序作为下列 `godot` 命令。最后的两个参数分别是测试影片和既有三月第 5 周存档的绝对路径。

```sh
ffmpeg -f lavfi -i testsrc2=size=80x64:rate=12 -t 1 -c:v libtheora -pix_fmt yuv420p F:/project/chaomofa/.venv-audit/m6-media/decoder.ogv
godot --headless --audio-driver Dummy --path prototype --log-file F:/project/chaomofa/.venv-audit/m6-media/godot.log --script F:/project/chaomofa/devtools/verify_m6_media.gd -- F:/project/chaomofa/.venv-audit/m6-media/decoder.ogv F:/project/chaomofa/.venv-audit/native-worker/m3-new-baseline/earth01.SAV
```


默认学校入口的实测核对 Chapter002 的 M-005 及前两条语音与原 MP3 字节一致、34 号音乐可播，片头三层均有非透明像素、片头自然截止及按钮跳过都释放资源；Theora 播放位置推进、自然结束；周目开场实际播放音乐和语音并在职务室停止。无窗口 Dummy 音频后端验证解码和播放器状态；未进行扬声器听感或显示器画面验收。
