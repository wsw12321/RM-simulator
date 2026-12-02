# Crossover 交叉回环：开发与验证记录

## 范围

- 基于 PR #26 的 `75b621e025071ac0eb8aca5227e7840d2b7a6760`，追加第 4 条纯虚拟、非战斗驾驶路线，不修改前三条路线 ID 或布置。
- 新 ID `crossover-v1`，10 道有序 `Area3D` 检查点，双岛 figure-eight，延续 `CharacterBody3D.move_and_slide`、原生实体碰撞、暂停、复位、最佳成绩、影迹和赛后复盘。
- 岛台与路面绘制由独立原生静态景观网格与一个当前路线 MeshInstance 呈现。每段引导几何在加载时预先生成，只随既有 state.changed 切换，结束时隐藏；装饰不创建物理体、额外灯光、贴图或逐帧计算，几何布局只读取同一份 course 数据。
- 界面可以使用中文或英文；键鼠和触屏都复用既有入口，不增加权限、网络请求、外部设备连接或真实机器人控制。
- 新课程金牌 15 秒、银牌 21 秒；这些是设计目标，不是伪造的玩家纪录。

## 已执行：官方 Godot 4.3 stable / 77dcf97d8

集成游戏逻辑及美术后执行了现有 Godot CI 中 34 个脚本探针，全部退出 0 并匹配各自成功标记，包括驾驶、镜头、暂停、触控、手柄、复盘、声音、配色与现有迁移探针。这里不等同于运行完整的跨平台导出/签名工作流。

驾驶专项 8 套探针覆盖：

- `smoke.gd`：84 checks，四条路线实际逐关移动完成，零碰撞。
- `ghost_smoke.gd`：65 checks，四条路线的最佳成绩/影迹/分段读写与回放。
- `debrief_smoke.gd`：140 checks，实际跑完第四路线后逐一核对十个原生检查点时间与本路线奖牌阈值。
- `debrief_ui.gd`：45 checks。
- `touch_buttons_smoke.gd`：31 checks，含四路线循环选择与返回主菜单。
- `keyboard_focus_smoke.gd`：4 checks。
- `tutorial_smoke.gd`：25 checks。
- `crossover_smoke.gd`：完整主菜单→课程选择→原生输入驾驶→复盘→返回→触屏第二次完整驾驶；不使用直接触发检查点或瞬移的测试捷径。

固定 60 Hz 物理步长下，实际模拟输入累计驾驶时间为：WASD 12.883 秒、触屏摇杆 11.467 秒，均无碰撞/复位；这是引擎仿真计时，不是现实墙钟性能或人工通关测试。起点位于终点触发区之外，乱序终点测试实际驶入 Area 并检查 overlaps_body，不能提前领取成绩。

另外以临时容量探针验证了四条路线各保存 180 秒、1801 个姿态采样与完整分段的情形：ConfigFile 实写 251242 字节，低于现有 524288 字节上限；重载后四条记录及新路线的 7204 个 float 全部保留。未提高文件上限。该合成验证用于存储边界，不是玩家成绩。

最初的内收弯道在八方向键盘驾驶时发生碰撞，已将外侧检查点移到 x=±9 留出转弯空间；没有降低碰撞范围或修改计分来掩盖它。

## 实际图形回归

在集成美术引导的 `824e2e56a2d0a53be4961f6ef8d2c19fad443079` 源码上，官方 Godot 4.3 / OpenGL 4.5 / Mesa llvmpipe / Xorg 完成了 `crossover_smoke.gd` 的 32 项检查。该次**没有使用 `--fixed-fps`**，使用引擎通常的帧计时；原生键盘驾驶 12.883 秒、合成触摸事件驾驶 11.533 秒，均通过全部 10 个检查点且零碰撞/复位。只出现软件显示驱动不支持改变 VSync 的警告，没有引擎或脚本错误。

实际 640×360 渲染复核发现交叉处两条路线同时突出会令人误读，因而加入仅当前一段高亮、已过门暗化的引导。该图形测试使用桌面软件渲染与合成触摸事件，不是真机 Android 验收。

独立的 `crossover_render.gd` 图形探针随后通过 27 项检查：在 640×360 原始视口用同一物理像素位置比较两次路口高亮，两个方向的绿色差值均为 0.514（阈值 0.24），并检查无新增碰撞、无逐帧回调、结束隐藏、重试恢复、切换教程清理和真实旋转。原始三张截图、生成方式和限制见 [赛道画面与方向验收](GODOT_CROSSOVER_ART.md)。本次没有解决既有紧凑 HUD 文字/按钮偏小问题，不能把路线辨识度测试等同于全部手机可用性通过。

## GitHub Actions 验证

初版集成提交 `37b41fd553af08b347b087812dd8f9c993440639` 的 [run 46898972980](https://github.com/wsw12321/RM-simulator/actions/runs/46898972980) 全部通过，包含桌面/Android 导出、打包、校验和及预览产物上传。该产物是 Actions 预览，不是已发布 Release。后续独立审核补充了复盘专项对第四条路线十个真实分段时间的覆盖；该补充需以对应新提交的 CI 结论为准。

## 尚不能据此保证

- 头显/真机 Android 的触屏和性能没有验收；这里只验证了 Godot 原生屏幕触摸事件及软件环境。
- Windows 图形启动、Android 签名/覆盖安装、跨平台发行包仍需各自运行验证。
- 没有修改 main、合并 PR、打 tag 或发布 Release。本次验证不代表发行范围发生变化。

## 重现入口

```sh
python tools/check_godot_probe.py --godot /path/to/Godot_v4.3-stable_linux.x86_64 --import-only
python tools/check_godot_probe.py --godot /path/to/Godot_v4.3-stable_linux.x86_64 --script res://tests/training/crossover_smoke.gd --expect DRIVING_CROSSOVER_OK --fixed-fps 60
```
