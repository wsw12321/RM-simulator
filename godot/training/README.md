# 驾驶试炼 / Driving trials

独立的 Godot 3D 非战斗训练场景，不连接旧的事件表、网络服务、真实机器人或自瞄系统。

## 进入

主场景的暂停菜单选择 **Driving trials / 驾驶试炼**。也可以在编辑器中打开 `scenes/driving_trials.tscn` 按 F6，或运行：

```sh
godot --path godot res://scenes/driving_trials.tscn
```

返回比赛会重新进入主场景，不保留先前正在进行的比赛。切换训练路线、Restart 都会放弃当前训练成绩，重新倒数；只保存完整通过全部关卡的最佳成绩。

## 驾驶入门

在试炼入口选择 **驾驶入门 / Driving basics**，再点 **开始练习**。在独立的两检查点场地，按提示做四件事：驶离起点、转动视角、先加速再制动、穿过两道发光检查点。

练习没有倒计时和罚时，操作失误可以复位或重开，不会修改最快成绩、分段记录或影迹。完成后点 **计时试炼 / Timed trials** 回到原先选中的路线。手机左侧摇杆和右侧制动支持双指同时操作；旋转按钮可以更换视角。

## 玩法

- **Flow**：基础转弯和加减速；金牌 7.5 秒，银牌 11 秒。
- **Switchback**：交错障碍和连续回转；金牌 12.5 秒，银牌 17 秒。
- **Precision**：较窄通道；金牌 12 秒，银牌 16.5 秒。
- **Crossover / 交叉回环**：绕过两座实体岛台，两次穿越中央交叉区；10 道检查点，金牌 15 秒，银牌 21 秒。根据当前发光编号选择方向，提前经过终点不会算完赛。
- 点击 Start，三秒倒数后按编号依次通过发光检查点。不可跳点或重复刷点。
- 成绩为驾驶用时加罚时。碰撞加 1 秒，同一持续挤压不会每帧计罚；再次碰撞有 1 秒冷却。主动复位加 3 秒，回到最近已通过检查点，尚未通过则回起点。
- 暂停和窗口失去焦点会停止计时、清空控制输入。结束后成绩冻结。
- 最佳成绩按带版本号的赛道 ID 存储在本机 `user://driving_trial_records.cfg`。不会上传。用临时文件再替换，保存失败会明确提示，旧记录不被较慢成绩覆盖。

## 发车前准备

- **路线图册 / Route atlas**：逐门查看当前赛道的方向和地形。关闭图册后仍在待发车状态。
- **自由练习 / Free practice**：在四条赛道上无计时练车，保留检查点顺序，不写入成绩或影迹。可以回到同一条赛道的计时模式。
- **分段练习 / Practice from here**：在路线图册选定路段，点击 **练习此路段**，再手动开始。车辆从该段起点出发，需要按顺序开到终点。通过下一道门前复位会回到该段起点，此后回到最后通过的门。重开保留所选路段。切换赛道或回到计时试炼后，从整条赛道的起点发车。
- **成绩簿 / Logbook**：显示四条赛道的本机最佳用时、完赛评级和下一档奖牌所需的进步。没有成绩时显示银牌门槛。正式成绩、奖牌门槛与分段对比按毫秒显示，计时中的跑表按百分之一秒刷新。可从成绩簿选赛道，选中后仍需手动发车。

## 赛后复盘

完整跑完计时试炼后，复盘会自动打开。它把驾驶用时、碰撞与复位罚时分开列出，并用最终成绩说明获得金牌、银牌或仅完赛的依据。检查点用时从起点累计，包含当时已产生的罚时。对比基准是出发前的个人纪录，不是刚跑完、可能已写入的本轮成绩。首次完赛或只有总成绩的旧纪录不会显示不存在的历史分段。

关闭复盘会留在已完赛的赛道，可以点击 **查看复盘 / Review run** 再打开。**再跑一轮 / Run again** 才会重置当前赛道并开始新的三秒倒数。横屏较窄时上下滑动看分段；键盘可用 Page Up / Page Down 或 Home / End，Esc 先关闭复盘而不离开赛道。复盘只读，驾驶入门完成后不会打开。

## 个人最佳对比

- 有新的最佳成绩后，下次驾驶每通过一关，顶部显示相对该成绩的领先或落后秒数。分段时间包含当时的罚时。
- **Ghost** 默认关闭。在完成一次无碰撞、未复位且用时不超过 180 秒的新纪录后，可打开 Ghost 与紫色标记同跑。仅记录显示所需的位置和朝向，不回放按键，也不会占道、触发关卡或改变分数。暂停会冻结标记；标记结束后自动隐藏。
- Ghost 开关和成绩都只保存在本机。更快但有罚时的纪录仍会更新成绩和分段时间，此时没有对应的移动标记。旧版只有总分的纪录继续保留；在刷新之前不显示虚构的分段或 Ghost。
- 位置按 10 Hz 采样，数据按赛道版本和采样版本隔离。无效的分段或位置记录会分别忽略，合法的最好成绩仍保留。

默认跟随系统语言。点击右上角的 English / 简体中文可以切换界面；赛道名称、分段对比和场内下一站标记会同步更新，当前试跑和个人纪录不会重置。退出练习返回赛前简报，不会自动开始比赛。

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

预期 `DRIVING_TRIALS_OK checks=84 courses=4 native_physics=true`。测试包括：

- 倒数、暂停、顺序和重复检查点、罚时、成绩冻结、重开；
- 本地最佳成绩持久化、较慢成绩和非法值处理；
- 从真实场景入口加载后，四条路线逐一用实际物理移动完整走通，检查点信号来自 Godot 原生 Area3D；
- 实际障碍阻挡、碰撞罚时、复位、跳点拒绝、镜头相对输入、焦点丢失暂停；
- 三个旋转角度下的 HUD 安全取景区、独立双指摇杆与刹车、离场恢复主场景缩放。

无头模式仅不创建装饰网格，物理体、Area3D、HUD 和玩法逻辑相同，以避开 Godot 4.3 dummy renderer 在释放 PrimitiveMesh 时的可复现的空网格日志。另在 4.3 OpenGL Compatibility + llvmpipe 下实际渲染，检查桌面和较小横屏触控布局。

Ghost 和分段时间另有入口级回归：

```sh
godot --headless --path godot --fixed-fps 60 --script res://tests/training/ghost_smoke.gd
```

预期 `DRIVING_GHOST_OK checks=65 courses=4`，真实走完四条赛道，验证干净最佳成绩的存取、分段领先/落后、独立无碰撞回放、默认关闭、设置保存、暂停和无效数据回退。

用图形模式运行 `res://tests/training/logbook_render.gd` 可检查中英文成绩、毫秒奖牌边界、窄屏布局、键盘焦点与触屏选赛道。测试预期输出 `DRIVING_LOGBOOK_OK`，只读取隔离的测试成绩文件。

自由练习探针 `res://tests/training/free_practice_smoke.gd` 验证分段练习的选段、发车、复位、重开和回到完整计时模式。图形探针 `res://tests/training/visual_atlas_preview_flow.gd` 从实际赛场入口通过触屏开始分段练习并完成最后一门，也校验成绩文件保持原样。

驾驶入门入口级回归：

```sh
godot --headless --path godot --fixed-fps 60 --script res://tests/training/tutorial_smoke.gd
```

预期 `DRIVING_TUTORIAL_OK checks=25 failures=0`，覆盖按键实际移动、旋转、双指驾驶与制动、顺序检查点、中英文界面切换，以及完成练习后最快成绩文件字节不变。设 `RM_TUTORIAL_CAPTURE_DIR` 后用带显示的 Godot 启动，可在测试中额外输出桌面与触控界面的截图。

复盘的数据和交互有不同的原生入口探针：

```sh
godot --headless --path godot --fixed-fps 60 --script res://tests/training/debrief_smoke.gd
godot --headless --path godot --fixed-fps 60 --script res://tests/training/debrief_ui.gd
```

检查三条赛道的真实用时与罚时、开跑时的对比基准和旧分段回退，另走通首跑、带罚时次跑、中文切换、640 × 360 上滑和回到赛场。带显示运行 UI 探针并设定 `RM_REVIEW_CAPTURES` 可输出实际渲染画面。

尚未在 Android 真机/模拟器和 Windows 原生二进制上验收；此处的合成触屏事件测试不能替代设备验收。金银目标是当前关卡设计值，不是通过大量玩家测试校准的评级。


第四路线还有真实主菜单、键盘和触屏的完整入口回归：

```sh
python tools/check_godot_probe.py --godot /path/to/godot-4.3 --script res://tests/training/crossover_smoke.gd --expect DRIVING_CROSSOVER_OK --fixed-fps 60
```

它从主场景的静止简报进入试炼，使用鼠标/键盘选择，再以真实 WASD 输入跑完 10 道 Area3D 检查点；返回主场景后再以 ScreenTouch / ScreenDrag 完成第二次驾驶。还覆盖乱序终点、实际撞墙、复位、重开、暂停、中文提示、旧路线纪录保留、个人影迹与复盘再次挑战。固定帧率测试记录的是实际物理仿真的累计驾驶时间，不是人类试玩速度或图形性能基准。CI 检查退出码、错误日志和成功标记。设置 `RM_CROSSOVER_CAPTURES` 并使用带图形的 Godot 可保存真实渲染帧。
