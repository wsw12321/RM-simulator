# RM-simulator Godot 开发状态

更新于 2026-12-13。

## 当前主线

[PR #41](https://github.com/wsw12321/RM-simulator/pull/41) 汇总原生 Godot 4.3 游戏的 25 个前序功能与构建 PR，保留它们的提交历史。旧版 C++／Python／浏览器实验工具仍是独立入口。

- 原生 3D 对局从停止的赛前简报进入。两座场地可选，支持练习／标准难度、记分和对局复盘。键鼠、触控和可选手柄共用原生输入，窄屏有独立布局。
- 驾驶训练包含入门教程和四条路线。可在发车前查看路线图册和本机成绩簿，进入无计时自由练习，或跑计时试炼并回看分段与罚时。
- 涂装车库、机体和场地美术、局内反馈和音效均已接入。涂装、设置和试炼成绩留在本机。
- Godot CI 构建 Linux、Windows 和 Android ARM64 预览包，并用独立 Linux 包运行图形检查。正式发布仍由 `v*` 标签触发，发布任务使用同一工作流运行已验证的产物。

## 验证范围

官方 Godot 4.3 在 Linux 上通过无头回归，以及 X11／Mesa 软件渲染下的原生界面和打包版测试。ARM64 APK 的签名、横屏启动项、打包资源和权限已检查。详情见[整合验证](docs/qa/main-integration/README.md)。

Windows EXE 已导出，图形运行仍待验收。沿用 Godot 4.3，保留 [#35 原包运行诊断](https://github.com/wsw12321/RM-simulator/pull/35)、[#37 引擎版本对照](https://github.com/wsw12321/RM-simulator/pull/37)和 [#38 隔离场景对照](https://github.com/wsw12321/RM-simulator/pull/38)。Android 真机、覆盖安装和实体手柄仍待验收。本次整合不创建发行标签。

Godot 客户端使用简化赛制和自制场地。官方赛场复刻、完整 RMUC 规则、面向真实机器人的接口和多人联机仍未完成。

## 入口

- [Godot 运行与设置](godot/README.md)
- [驾驶试炼](godot/training/README.md)
- [旧版工具及开发计划](README.md)
