# RM-simulator 开发状态

更新于 2026-12-13。

## 当前开发版

`codex/rm-polish` 从 [PR #41](https://github.com/wsw12321/RM-simulator/pull/41) 整合后的原生 Godot 游戏继续开发，保留各阶段提交。

- 原生 3D 对局支持两座原创场地、练习／标准难度、实时记分和对局复盘。桌面可从赛前简报直接启用手柄，完成驾驶、瞄准、发射与镜头操作。开始或恢复时会清除上一阶段的操作。
- 驾驶训练包含入门课程和四条路线。可从图册选择任意赛段进行无计时练习，计时试炼仍从起点出发。成绩簿显示毫秒级个人最佳、奖牌和下一目标。涂装、设置和试炼成绩留在本机。
- 旧版 C++／Python／浏览器工具新增[场地驾驶试验](field_sim/README.md)及[车辆参数车库](field_sim/VEHICLES.md)。28 m × 15 m 场地由官方参考 STEP 采样，场地驾驶使用简化车辆模型。它和 Godot 对局各有独立入口。

## 验证范围

官方 Godot 4.3 的无头回归与 Linux 独立包原生图形检查均通过。Android ARM64 调试预览包在 Android 14 模拟器的软件 ANGLE 环境通过安装、首帧和同签名覆盖检查。旧 SwiftShader 后端的 3D 着色器失败已记录。Windows EXE 已导出并校验，Windows 原生运行、Android 真机和实体手柄待验收。详见[整合验证](docs/qa/polish-integration/README.md)。

Windows 无头和 Android 模拟器运行检查是 Godot 工作流的手动选项。常规 Godot CI 验证 Linux 独立运行并生成 Linux、Windows、Android ARM64 预览包。正式发布仍由 `v*` 标签触发。本次未创建标签或发布资产。

工具仍使用简化赛制、模型和近似地形采样。现场一致性、完整 RMUC 规则、真实机器人接口和多人联机还未完成。[后续计划](docs/PLAN.md)中列出了场地与接口的开发边界。

## 入口

- [原生 Godot 运行与设置](godot/README.md)
- [驾驶试炼](godot/training/README.md)
- [本机场地驾驶](field_sim/README.md)
- [下载和旧版工具](README.md)
