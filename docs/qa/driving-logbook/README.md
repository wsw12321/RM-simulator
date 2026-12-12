# 训练进度总览

从主界面进驾驶试炼，在发车前点「训练进度」。同一页列出四条赛道的门数和本机个人最佳；明确区分没有有效成绩的赛道，不显示模拟时间或排行榜。点「选择」回到对应赛道的待发车画面，不会自动发车；「保留」、关闭或 Esc 回到当前赛道。当前赛道有文字和描边两种提示。可用 Tab 或上下方向键在各行间移动，Enter 确认。

发车前用尚属多余的「重开」位置展示「训练进度」，保留现有「开始」「路线图」，进入运行时恢复「重开」。自由练习也可以查已有计时成绩，但本次练习不记时、不产生新成绩；选道保留自由练习模式。教学保持原控件。

| Godot 4.3，640×360，中文 | 640×360 English |
| --- | --- |
| ![训练进度，真实本机合成记录](compact-zh.webp) | ![Training progress, four course rows](compact-en.webp) |

![Same scene at 1280×800](desktop-en.webp)

截图来自原生 Godot Linux/Mesa 软件渲染，无损转存。两条有效成绩与两条空项来自隔离 QA 合成文件，不是用户记录，不会随产品写入。未验证安卓真机或 Windows 图形。

## 验收

- Native graphical test **43/43**：从真实中文主界面触屏进入，在 640×360 并列验证四条赛道，目标控件 ≥44px；空档案、两条有效/两条无效成绩、方向键焦点和回绕、读表后选择赛道仍待发车、保持自由练习、英文 640×360 和 1280×800。记录文件逐字节未修改。
- 原九组训练 CI probe 继续运行；既有键盘焦点 probe 增加了 3 个检查，确认训练进度键盘开启、切道及无记录写入。
- 现有路线图、十门小屏自由练习及计时/HUD 继续按原生窗口验收。没有更改物理、赛道数据、记录格式、发布或 CI 工作流。

```sh
python tools/check_godot_probe.py --godot /path/to/godot4.3 --import-only
mkdir -p captures
RM_PRACTICE_CAPTURES="$PWD/captures" /path/to/godot4.3 --path godot \
  --audio-driver Dummy --script res://tests/training/logbook_render.gd
python tools/check_godot_probe.py --godot /path/to/godot4.3 \
  --script res://tests/training/keyboard_focus_smoke.gd \
  --expect DRIVING_KEYBOARD_FOCUS_OK --fixed-fps 60
```

请用隔离的 HOME 和 XDG 目录，避免读到本地真实成绩。
