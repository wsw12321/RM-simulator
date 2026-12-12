# 出发前读路线

在驾驶试炼选择赛道，发车前点 **路线图**。图纸按当前赛道的出生点、每一道门和障碍物的真实 X/Z 坐标绘制，没有单独维护的赛道图。路线图只在可起跑时占用原先不能使用的「回点」位置；不会挤走「开始」。开始后恢复驾驶控件，教学模式不显示路线图。

菱形 S 是出生点，方形编号是终点。有两种读法：用「上一段 / 下一段」或左右方向键按顺序翻页；也可以直接点一道门，查看通往它的路段。橙色路线、白色方向箭头和起止门号共同标示所选路段。示意图固定俯视，不跟着镜头转，不是推荐的最速行驶轨迹。Esc 或「关闭」回到原 READY 页面并恢复焦点；只有另行点「开始」才会发车。

| 640×360，中文：第三门到第四门 | 同一路口，第八门到第九门 |
| --- | --- |
| ![03 至 04，箭头向右下](compact-zh-leg04.webp) | ![08 至 09，箭头向左下](compact-zh-leg09.webp) |

![1280×800 English, route atlas in free practice](desktop-en.webp)

以上是 Godot 4.3 正常窗口拉伸、Linux Mesa llvmpipe 的原生渲染，WebP 为无损转存。不是场景原画或安卓真机照片。

## 验收

- 四条赛道从真实主菜单点入、选道、开图；640×360 所有动作按钮至少 44px，点击/关闭、左右键、Tab、Esc、场景返回和桌面窗口缩放通过。点击第 09 门可直接检查第二次交叉。跨两条斜线读取实际帧缓冲像素，验证高亮确实翻转，不只比较标签。
- 专用带截图图形流程 **63/63**，无额外的比赛启动、计时或记录写入。既有完整小屏触控十门自由练习 **25/25**、普通速度的驾驶 HUD 流程 **84/84**（两者不额外写截图）；四条旧计时纪录不变。
- 工作流里本来就运行的九个训练 probe 合计 **480 项检查**。既有 keyboard-focus probe 已增加打开、翻页、退出并还原焦点的检查，因此 CI 会实际执行新增交互的无窗口回归。完整像素/截图检查需按下列命令使用图形显示。
- 未验证 Windows 图形、安卓真机或已安装版本覆盖更新。只读预读，不修改判定、赛道资料、运动、计时、记录或发布配置。

可复现（Godot 4.3、独立的 HOME / XDG，以及可用的 Linux 图形显示）：

```sh
python tools/check_godot_probe.py --godot /path/to/godot4.3 --import-only
mkdir -p captures
RM_PRACTICE_CAPTURES="$PWD/captures" /path/to/godot4.3 --path godot \
  --audio-driver Dummy --script res://tests/training/route_atlas_render.gd
python tools/check_godot_probe.py --godot /path/to/godot4.3 \
  --script res://tests/training/keyboard_focus_smoke.gd \
  --expect DRIVING_KEYBOARD_FOCUS_OK --fixed-fps 60
```
