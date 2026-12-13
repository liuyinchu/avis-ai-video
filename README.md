# 托起，还是吊起？｜六自由度主动隔振

[下载影片](https://github.com/liuyinchu/avis-ai-video/releases/download/avis-2026-12-13/AVIS.mp4)　·　[打开离线交互导览](output/研究导览.html)　·　[阅读研究报告](research/report.md)　·　[中文字幕](output/旁白.srt)　·　[发布封面](output/AVIS-cover.jpg)　·　[视频标题、简介与章节](output/AVIS-publish.txt)

![分布式下支承与四点上悬挂](output/AVIS-cover.jpg)

**先看振动从哪里来。** 本文仿真中，长摆悬挂传入的水平地振较少，较硬的分布式下支承更能抵抗低频直接力、脉冲后恢复更快。把两者调成相同的水平频率，地振差距大幅缩小。若实际设备反力谱或控制整定改变，排序也能改变。分布式与悬挂式可以同时成立。

## 下载与恢复

[打开本次发布页](https://github.com/liuyinchu/avis-ai-video/releases/tag/avis-2026-12-13)，按用途选择下载内容。

| 文件 | 内容 |
|---|---|
| [AVIS.mp4](https://github.com/liuyinchu/avis-ai-video/releases/download/avis-2026-12-13/AVIS.mp4) | 1080p 中文成片，Breeze TTS 2 配音 |
| [AVIS-delivery.zip](https://github.com/liuyinchu/avis-ai-video/releases/download/avis-2026-12-13/AVIS-delivery.zip) | 推荐下载。完整交付工程含成片、研报、离线交互导览、封面、文案、分镜、配音、源码及数据 |
| [AVIS-workspace.zip](https://github.com/liuyinchu/avis-ai-video/releases/download/avis-2026-12-13/AVIS-workspace.zip) | 制作目录快照。包含交付包、历史版本、封面母图、配乐和旁白素材、无声片及制作中间文件。包含隐藏的 .build 目录 |
| [AVIS-Tingting.zip](https://github.com/liuyinchu/avis-ai-video/releases/download/avis-2026-12-13/AVIS-Tingting.zip) | 早期系统配音版本，独立保存 |

Git 主分支保留可编辑工程、声源和文档。GitHub 自动生成的 Source code 压缩包不含大视频。仅克隆主分支时，请将下载的成片放在 output/AVIS.mp4，或按下文重新渲染。原交付包中的 SHA256SUMS 与包内文件配套，主分支清单针对 Git 里的版本。

**完整性核对**　把 [release.sha256](https://github.com/liuyinchu/avis-ai-video/releases/download/avis-2026-12-13/release.sha256) 与对应附件放在同一目录。在 macOS 上，执行下列命令核对工作区快照，解压到独立目录，并检查所有项目文件。需另下载同页的 [AVIS-workspace.sha256](https://github.com/liuyinchu/avis-ai-video/releases/download/avis-2026-12-13/AVIS-workspace.sha256)。

~~~sh
grep '  AVIS-workspace.zip$' release.sha256 | shasum -a 256 -c -
unzip -q AVIS-workspace.zip -d restored-avis
(cd restored-avis && shasum -a 256 -c ../AVIS-workspace.sha256)
~~~

快照不含空的原 Git 元数据、浏览器测试配置、带本机路径的调试日志及临时锁文件。原项目没有提交历史。研究用途的旁白许可说明见[配音记录](film/breeze/README.md)。

## 第一次打开

请将压缩包完整解压后，用浏览器打开 output/研究导览.html。视频与页面需保存在同一目录。交互图表和全部输入数据已内嵌，无需启动服务器。点击章节可跳转，也可以用播放器单独打开 MP4。字幕已烧录，额外的 SRT 适合剪辑和无障碍处理，不必重复开启。外部论文链接需要联网。

在导览里先试“只看地振”和“只看反力”。再将地振调到 100 nm，残余力调到 1.50 mN，对比影片参数和“阻尼比均调至 0.7”。观察同一输入下，控制器如何改变结果。所有曲线采用文中设定的模型与频谱，不是商业设备的实测指标。

## 影片章节

| 时间 | 主题 |
|---|---|
| 00:00 | 从哪里托住一吨多的光学台 |
| 00:25 | 光刻机与 Advanced LIGO 的两种工程路径 |
| 00:53 | 六自由度、测点和等效摆长 |
| 01:36 | 基座激励、台上外力和主动阻尼 |
| 02:00 | 两组频响与短脉冲恢复 |
| 02:52 | 联合扰动、交点及同频对照 |
| 03:23 | 参数抽样与控制器重调 |
| 03:55 | 倾斜串扰、实验前沿与工程选型 |

影片约 4 分 41 秒，1920 × 1080，24 fps，H.264 / AAC 立体声。中文配音采用 HPC 部署的 Breeze TTS 2 合成男声，配乐和转场音效由程序生成。机械示意采用三维几何建模及正交投影，用于解释机构和运动，非商用整机 CAD。各实机示意与对照原型分开。文献图表未直接搬入影片。技术来源及适用范围见下列分章。

## 研究材料

- [主报告](research/report.md)包含假设、旋转耦合、闭环方程、六轴对照、反例和样机验证路径。
- [分布式专题](research/distributed.md)讨论光刻计量框架、工业气浮隔振器、反力补偿、控制分配与前沿工作。
- [悬挂式专题](research/suspended.md)核对实机、专利、悬挂几何与重力恢复项，区分悬挂、磁悬浮和倒摆。
- [控制专题](research/control.md)检查等增益、等名义阻尼比、带通滤波、传感噪声、动态力与行程限制。
- [频响输出](results/frf.csv)、[控制试验](results/control.csv)、[参数抽样](results/uncertainty.csv)、[完整六轴矩阵](results/matrices.csv)和[输入频带反例](results/variants.csv)供二次分析。rig 列 D 代表分布式下支承，S 代表四点悬挂。control 列 1 为开主动反馈，0 为仅被动。NA 为无唯一正交点。
- [旁白和分镜](film/script.tsv)每行依次为镜头编号、屏显字幕、发音文本和句尾停顿秒数。时间表随每句实际合成长度生成。

## 复算和再制作

在仓库根目录执行。远端环境为 Apple Silicon macOS 14，Apple Clang、Swift 5.9、系统 AVFoundation / CoreGraphics 及已保存的 Breeze WAV 录音。计算部分只需 C++17 标准库。可选的离线页面回归检查调用已存在的 Chrome，临时配置目录在 .build 内。重混和渲染无需访问 HPC。

~~~sh
bash reproduce.sh model
bash reproduce.sh sound
bash reproduce.sh movie
bash reproduce.sh guide
bash reproduce.sh check
~~~

也可运行 bash reproduce.sh all 依次完成。重新制作将更新结果文件和同名影片。导览依赖音频产生的时间表与数值结果。旁白使用随附的 65 条录音，可离线重混。详见[配音记录](film/breeze/README.md)。控制与参数变更后，请同步审阅报告、分镜文字、数值标注和坐标范围。配音、压缩码流及部分字体渲染因系统版本而异。

- 主模型 model/compare.cpp 完成复频响、力分配、时间积分和参数扫描。model/verify.cpp 用解析子块交叉复核。model/axes.cpp 给出完整复矩阵，model/control.cpp 完成整定对照。
- film/Rig.swift 生成三维模型。film/main.swift 读取时间表和 CSV，渲染字幕、曲线及镜头。film/Sound.swift、film/Mux.swift 分别负责旁白配乐和无重编码的视频混流。
- [数值复核](results/verify.txt)、[影片解码校验](results/movie-check.txt)、[页面交互测试](results/guide-check.txt)为本次运行记录。可在解压后的根目录运行 shasum -a 256 -c SHA256SUMS 校验文件。
