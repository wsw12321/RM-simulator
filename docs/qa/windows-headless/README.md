# Windows 独立包无头运行诊断

在 [Godot desktop and Android](https://github.com/wsw12321/RM-simulator/actions/workflows/godot.yml) 工作流中手动勾选 **windows_headless**。诊断在 `windows-2022` 托管运行器上使用同次构建的 artifact ID 下载包，按 `SHA256SUMS.txt` 核验完整 bundle。临时目录中的实际运行文件来自 Windows ZIP，其 SHA-256 必须与同次构建的独立 EXE 一致。测试不为 Windows 重编译、改写或替换引擎。

共五组测试。两次以全新配置启动普通入口并在 120 帧后退出，另外运行 EXE 内置的训练键盘焦点、自由练习与双进程成绩存档探针。每组有独立的用户数据、缓存、临时目录和工作目录。探针只用合成成绩，超过期限、进程退出码异常、启动标记缺失、脚本错误或退出时对象和资源泄漏都会失败。报告保留进程和引擎日志，不收集桌面截图、系统事件或游戏配置。

可在原生 Windows 上对已下载并解压的 Actions bundle 复跑：

```powershell
python tools/check_windows_runtime.py --bundle C:\qa\godot-bundle --output C:\qa\new-report
```

这是手动诊断。发布工作流不会启用它，普通 PR 构建也不会另外占用 Windows runner。输出成功状态为 `passed_headless_only`。原先的 [#35](https://github.com/wsw12321/RM-simulator/pull/35) 检查固定的 #32 包，后续 [#37](https://github.com/wsw12321/RM-simulator/pull/37) 与 [#38](https://github.com/wsw12321/RM-simulator/pull/38) 分析模板和引擎差异。这些记录仍保留。新诊断把相同类型的检查用于当前构建产物，仍会报告既有引擎错误。

本地已通过包校验与诊断单元测试，并用实际 Linux 独立版走通同一套命令、限时和日志收集逻辑。新 Windows 作业尚未在托管运行器执行，也未做 Windows 图形、驱动或实体输入验收。
