# Godot 主线整合验证

[PR #41](https://github.com/wsw12321/RM-simulator/pull/41) 的原始整合提交是 `bde0ee67d85e42c75408e57dce59ae420c171ec9`。它已经包含 #13–#34、#36、#39 和 #40 的准确 PR 头提交。合并时保留这些提交和原有整合分叉。#35、#37 和 #38 是另一条诊断分支，继续独立保留。

| 范围 | 验证结果 |
| --- | --- |
| 无头运行 | Godot 4.3 项目导入、主场景、驾驶、输入、音效、相机、选图、车库和迁移探针通过 |
| Linux 原生图形 | 13 组源码测试通过，覆盖中英双语、640×360 窄屏、比分、场地、跑完十道门、图册和成绩簿。使用 X11 和 Mesa 软件 OpenGL |
| Linux 独立包 | 从导出程序执行六组图形测试，共 303 项。两条整合流程另外各重复五次，日志未出现先前的焦点信号断开错误 |
| Linux 窗口退出 | 修复了对局音效尚未被 Godot 4.3 混音器释放时关闭窗口的资源泄漏。CI 以独立包复验开赛、暂停及切换到训练后发出关窗信号 |
| Windows | 生成 x86-64 EXE。旧包的原生退出诊断仍有未决项，当前未完成 Windows 图形验收 |
| Android | ARM64 APK 通过签名、横屏启动项、权限和资源校验。无真机或覆盖安装结论 |
| 旧版实验与发包工具 | `bash tools/check.sh` 全部通过，旧版场景、桥接和 Web 处理器回归通过。发布资产校验单元测试通过 |

普通帧时序下的合成键盘与触摸输入可以验证交互和状态转换，实体输入设备和手机性能仍需另外验收。修复前，普通游戏入口开赛、暂停、关窗会记录 WAV 播放资源泄漏。退出时现在先停止音效，保持主循环运行直到混音器释放本游戏的播放资源。为避免输出设备卡住时无法退出，等待上限为 350 毫秒。旧预览的焦点信号断开错误是单独的现象，本次未复现。

## 复跑 Linux 独立包

从成功的 [Godot 构建](https://github.com/wsw12321/RM-simulator/actions/workflows/godot.yml) 下载产物，校验 SHA-256 并解压 Linux 压缩包。以下命令在仓库根目录运行，使用已解压的程序和独立的用户数据目录。

```sh
XDG_DATA_HOME="$(mktemp -d)" LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a \
  python3 tools/check_godot_probe.py \
  --godot /path/to/rmuc-tactics-lab-godot-linux-x86_64 \
  --standalone --graphical \
  --script res://tests/training/score_logbook_preview_flow.gd \
  --expect SCORE_LOGBOOK_PREVIEW_OK
```

该测试经原生界面开始和暂停一局，进入驾驶试炼，触摸打开成绩簿，选择第四条路线，再返回停止的赛前简报。测试检查合成成绩文件逐字节保持不变。
