# 自由练习：四条赛道，不计时、不改成绩

基于 #27 精确 `0974348e5ef87f8e9f0f4e1b788d7ad0b9bfda6f`。这不是四步教学的改名：教学仍使用自己的入门路线；自由练习使用玩家选定的 Flow / Switchback / Precision / Crossover 完整赛道。

## 实际入口

主界面 → 驾驶试炼 → 顶栏「自由练习」。选择模式后仍停在准备状态，点击「开始练习」才发车。可以通过左右箭头选择四条原有赛道，保持自由练习模式。

沿用 CharacterBody3D 移动、物理碰撞和 Area3D 有序检查点。碰撞会挡住车辆，复位返回最后一道已通过的门；都不罚秒。暂停、相机旋转、制动和原始触控沿用现有实现。跑完后停留在场景内显示完成提示，可重练、选择其他赛道或回到计时试炼；不会展示虚构金银牌或成绩表。只有准备/完成阶段能切换模式，切回计时试炼也不会自动开始。

## 数据边界

自由练习的状态时钟/罚秒保持零，计时分段列表为空；不采集或播放最佳影迹，不调用成绩持久化，也不保存影迹开关。四条路线的既有 PB 配置文件在完整实际输入流程前后逐字节一致。模式本身只是当前场景内存状态，退出场景不把它保存为启动偏好。用户主动修改语言等既有独立偏好仍遵循原有行为。

## 精确验证

- Godot 官方 4.3 stable，Linux 隔离 HOME，Mesa llvmpipe Compatibility。
- `free_practice_smoke.gd` 使用真实主界面、鼠标/键盘事件以及原始 ScreenTouch/ScreenDrag；不直接调用 gate、teleport 或启用测试移动。51 项固定步长检查，包括四条完整路线、交叉回环的键盘及触控各一次、原生撞墙、初始/已赚得检查点复位、暂停、模式切换、教程区分及记录逐字节不变。
- 相同脚本在普通渲染时序（不传 `--fixed-fps`）另跑一次，含三张截图写入共 54 项通过。若指定截图目录还额外检查图片写入，故总数不同。
- `free_practice_render.gd` 在真实 640×360 画布通过物理屏幕坐标点按模式、语言、开始、暂停和返回，并做 1280×800→640×360 来回重排；原分支 32 项通过（包括三张截图写入）。
- 原有八组训练测试全部通过，共 426 项：84 路线、65 影迹、25 教学、31 触控按钮、4 键盘焦点、140 复盘、45 结算界面、32 八字赛道。
- 同一新增功能与 #29 的 HUD 索引树 `cb1ea803be45d60a04ca5c61938a7738338c6496` 做了隔离洁净叠加：51 项功能与 32 项图形检查通过。**该 HUD 改动没有包含在本分支**。

新增功能测试已接到现有 Godot CI 的检查器，错误输出或非零退出均导致失败；导出/发布流程未改变。

```sh
python tools/check_godot_probe.py --godot /path/to/Godot \
  --script res://tests/training/free_practice_smoke.gd \
  --expect DRIVING_FREE_PRACTICE_OK --fixed-fps 60
# 图形检查需要真实显示；不支持 --headless
mkdir -p captures
RM_PRACTICE_CAPTURES="$PWD/captures" /path/to/Godot --path godot \
  --rendering-method gl_compatibility --audio-driver Dummy \
  --script res://tests/training/free_practice_render.gd
```

### 原分支桌面实际渲染

![准备状态不自动开始](desktop-ready.webp)

### 与后续小屏 HUD 的隔离兼容检查

这是本分支叠加 #29 的图形检查，不是单独安装本分支后已经具备的布局：

![兼容分支640×360原生画布](compatible-hud-ready.webp)

未验证 Windows 图形、实体 Android、触控设备延迟或覆盖安装。本分支单独仍保留 #27 的小屏文字缩放局限；应与已验证的小屏 HUD 合并后再提供完整紧凑体验。无 main 合并、标签或 Release。
