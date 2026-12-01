# 驾驶试炼 / Driving trials

独立的 Godot 3D 非战斗训练场景，不连接旧的事件表、网络服务、真实机器人或自瞄系统。

## 进入

主场景的暂停菜单选择 **Driving trials / 驾驶试炼**。也可以在编辑器中打开 `scenes/driving_trials.tscn` 按 F6，或运行：

```sh
godot --path godot res://scenes/driving_trials.tscn
```

返回比赛会重新进入主场景，不保留先前正在进行的比赛。切换训练路线、Restart 都会放弃当前训练成绩，重新倒数；只保存完整通过全部关卡的最佳成绩。

## 玩法

- **Flow**：基础转弯和加减速；金牌 7.5 秒，银牌 11 秒。
- **Switchback**：交错障碍和连续回转；金牌 12.5 秒，银牌 17 秒。
- **Precision**：较窄通道；金牌 12 秒，银牌 16.5 秒。
- 点击 Start，三秒倒数后按编号依次通过发光检查点。不可跳点或重复刷点。
- 成绩为驾驶用时加罚时。碰撞加 1 秒，同一持续挤压不会每帧计罚；再次碰撞有 1 秒冷却。主动复位加 3 秒，回到最近已通过检查点，尚未通过则回起点。
- 暂停和窗口失去焦点会停止计时、清空控制输入。结束后成绩冻结。
- 最佳成绩按带版本号的赛道 ID 存储在本机 `user://driving_trial_records.cfg`。不会上传。用临时文件再替换，保存失败会明确提示，旧记录不被较慢成绩覆盖。

## 个人最佳对比

- 有新的最佳成绩后，下次驾驶每通过一关，顶部显示相对该成绩的领先或落后秒数。分段时间包含当时的罚时。
- **Ghost** 默认关闭。在完成一次无碰撞、未复位且用时不超过 180 秒的新纪录后，可打开 Ghost 与紫色标记同跑。仅记录显示所需的位置和朝向，不回放按键，也不会占道、触发关卡或改变分数。暂停会冻结标记；标记结束后自动隐藏。
- Ghost 开关和成绩都只保存在本机。更快但有罚时的纪录仍会更新成绩和分段时间，此时没有对应的移动标记。旧版只有总分的纪录继续保留；在刷新之前不显示虚构的分段或 Ghost。
- 位置按 10 Hz 采样，数据按赛道版本和采样版本隔离。无效的分段或位置记录会分别忽略，合法的最好成绩仍保留。

## 控制

| 功能 | 桌面 | 触屏 |
| --- | --- | --- |
| 移动 | WASD / 方向键，相对当前镜头 | 左侧摇杆 |
| 低速精确驾驶 | 按住 Space | 按住右侧 BRAKE，可与摇杆同时使用 |
| 旋转 / 缩放 | 右键拖动 / 滚轮，或按钮 | Orbit / Zoom 按钮 |
| 暂停 | P / Pause | Pause |
| 回检查点 | R / Recover | Recover |
| 重开 | Enter / Restart | Restart |
| 返回比赛 | Esc / Back to match | Back to match |

## 原生引擎机制

驾驶使用 `CharacterBody3D.move_and_slide()`、加速度和制动；障碍是 `StaticBody3D`，检查点是 `Area3D.body_entered`。没有手写距离碰撞或固定步长瞬移。路线数据只描述场景布置。计时状态机不控制几何判定。镜头根据 UI 留出的可用矩形和视角重新取景，触屏摇杆及制动独立追踪手指，松开或失去焦点即清零。

## 验证

在 CI 使用的官方 **Godot 4.3 stable** 上运行：

```sh
godot --headless --path godot --fixed-fps 60 --script res://tests/training/smoke.gd
```

预期 `DRIVING_TRIALS_OK checks=70 courses=3 native_physics=true`。测试包括：

- 倒数、暂停、顺序和重复检查点、罚时、成绩冻结、重开；
- 本地最佳成绩持久化、较慢成绩和非法值处理；
- 从真实场景入口加载后，三条路线逐一用实际物理移动完整走通，检查点信号来自 Godot 原生 Area3D；
- 实际障碍阻挡、碰撞罚时、复位、跳点拒绝、镜头相对输入、焦点丢失暂停；
- 三个旋转角度下的 HUD 安全取景区、独立双指摇杆与刹车、离场恢复主场景缩放。

无头模式仅不创建装饰网格，物理体、Area3D、HUD 和玩法逻辑相同，以避开 Godot 4.3 dummy renderer 在释放 PrimitiveMesh 时的可复现的空网格日志。另在 4.3 OpenGL Compatibility + llvmpipe 下实际渲染，检查桌面和较小横屏触控布局。

Ghost 和分段时间另有入口级回归：

```sh
godot --headless --path godot --fixed-fps 60 --script res://tests/training/ghost_smoke.gd
```

预期 `DRIVING_GHOST_OK checks=55 courses=3`，真实走完三条赛道，验证干净最佳成绩的存取、分段领先/落后、独立无碰撞回放、默认关闭、设置保存、暂停和无效数据回退。

尚未在 Android 真机/模拟器和 Windows 原生二进制上验收；此处的合成触屏事件测试不能替代设备验收。金银目标是当前关卡设计值，不是通过大量玩家测试校准的评级。
