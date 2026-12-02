# Crossover 交叉回环：开发与验证记录

## 范围

- 基于 PR #26 的 `75b621e025071ac0eb8aca5227e7840d2b7a6760`，追加第 4 条纯虚拟、非战斗驾驶路线，不修改前三条路线 ID 或布置。
- 新 ID `crossover-v1`，10 道有序 `Area3D` 检查点，双岛 figure-eight，延续 `CharacterBody3D.move_and_slide`、原生实体碰撞、暂停、复位、最佳成绩、影迹和赛后复盘。
- 岛台与路面绘制由独立原生静态网格呈现。装饰不创建物理体、额外灯光、贴图或逐帧计算；几何布局只读取同一份 course 数据。
- 界面可以使用中文或英文；键鼠和触屏都复用既有入口，不增加权限、网络请求、外部设备连接或真实机器人控制。
- 新课程金牌 15 秒、银牌 21 秒；这些是设计目标，不是伪造的玩家纪录。

## 已执行：官方 Godot 4.3 stable / 77dcf97d8

集成游戏逻辑及美术后执行了现有 Godot CI 中 34 个脚本探针，全部退出 0 并匹配各自成功标记，包括驾驶、镜头、暂停、触控、手柄、复盘、声音、配色与现有迁移探针。这里不等同于运行完整的跨平台导出/签名工作流。

驾驶专项 8 套探针覆盖：

- `smoke.gd`：84 checks，四条路线实际逐关移动完成，零碰撞。
- `ghost_smoke.gd`：65 checks，四条路线的最佳成绩/影迹/分段读写与回放。
- `debrief_smoke.gd`：124 checks。
- `debrief_ui.gd`：45 checks。
- `touch_buttons_smoke.gd`：31 checks，含四路线循环选择与返回主菜单。
- `keyboard_focus_smoke.gd`：4 checks。
- `tutorial_smoke.gd`：25 checks。
- `crossover_smoke.gd`：完整主菜单→课程选择→原生输入驾驶→复盘→返回→触屏第二次完整驾驶；不使用直接触发检查点或瞬移的测试捷径。

固定 60 Hz 物理步长下，实际模拟输入累计驾驶时间为：WASD 12.883 秒、触屏摇杆 11.467 秒，均无碰撞/复位；这是引擎仿真计时，不是现实墙钟性能或人工通关测试。起点位于终点触发区之外，乱序终点测试实际驶入 Area 并检查 overlaps_body，不能提前领取成绩。

最初的内收弯道在八方向键盘驾驶时发生碰撞，已将外侧检查点移到 x=±9 留出转弯空间；没有降低碰撞范围或修改计分来掩盖它。

## 尚不能据此保证

- 头显/真机 Android 的触屏和性能没有验收；这里只验证了 Godot 原生屏幕触摸事件及软件环境。
- Windows 图形启动、Android 签名/覆盖安装、跨平台发行包仍需各自运行验证。
- 没有修改 main、合并 PR、打 tag 或发布 Release。本次验证不代表发行范围发生变化。

## 重现入口

```sh
python tools/check_godot_probe.py --godot /path/to/Godot_v4.3-stable_linux.x86_64 --import-only
python tools/check_godot_probe.py --godot /path/to/Godot_v4.3-stable_linux.x86_64 --script res://tests/training/crossover_smoke.gd --expect DRIVING_CROSSOVER_OK --fixed-fps 60
```
