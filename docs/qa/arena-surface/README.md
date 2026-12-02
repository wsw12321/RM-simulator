# 竞技场地面 · 同帧画面对照

只重做原有地面网格上的两套材质。截图左／右分别是完整预览 #32 的旧材质和新材质；每组是同一个 Godot 视口、相同棋局状态、镜头、灯光与标线，仅替换地面材质。小屏是 **640 × 360** 实际视口，并非桌面截图裁剪；证据图以无损 WebP 保存。

## 标准赛场：减少高频格线

用更宽的错缝板、大块中央涂装和哑光深色肩带替代密集棋盘格。回合中的两色计分圈、单位和遮挡物仍是最醒目的元素；中央涂装不是额外的得分区或保证通行的线路。

| 原地面 | 新地面 |
| --- | --- |
| ![标准赛场 640×360：原有密集棋盘格](pitwall-640-active-before.webp) | ![标准赛场 640×360：宽板、哑光中央区与深色肩带](pitwall-640-active-after.webp) |

## 潮汐闸：两侧通道有清晰边界

用低饱和暖铜／青绿区分既有两条旁通道；每条均保留自身轮廓、地面文字及方向标。显色区域与之前的通道箭头对齐，不是新增道路或碰撞。

| 原地面 | 新地面 |
| --- | --- |
| ![潮汐闸 640×360：旁通涂装与背景接近](tide_lock-640-active-before.webp) | ![潮汐闸 640×360：从原有箭头可直接读到沿边连贯通道](tide_lock-640-active-after.webp) |

![潮汐闸 1280×800：通过 E 键旋转之后的原生战斗画面](tide_lock-1280-orbit-after.webp)

## 边界和预算

- 官方 Godot **4.3 stable**，Linux Xorg / Mesa llvmpipe，GL Compatibility。开始和旋转通过实际键盘输入。A/B 仅冻结测试视口的同一时刻，不改变用户的游戏流程。
- 两张地图的开场、640×360 正在进行，以及 1280×800 旋转后的同帧对照，GPU 可见绘制调用和图元计数均相同。基线：Pitwall 小屏进行 181 / 9,240、Tide Lock 小屏进行 198 / 9,460。它们是整个视口的渲染器计数，不是设备性能基准。
- 无新模型、光源、贴图、纹理采样、粒子、时变参数、闪光或后处理；挤压或俯视时使用像素导数做边缘覆盖。原有碰撞与导航数据源不变。无渲染路径继续不构建图形地面。
- 图形专项 **60/60**、无渲染专项 **8/8**。这是软件 OpenGL 的可复现结果，未验证物理 Android 或 Windows 图形。

## 复现

在项目根目录提取 #32 的原始材质，在可用图形显示中运行脚本。不提供基线目录也能运行功能检查，仅跳过 A/B。测试无渲染路径时传 `--headless` 并省略截图环境变量。

```sh
before=$(mktemp -d)
captures=$(mktemp -d)
base=ff70ceeafc97e800471a1c6f88609ba3e77f0638
for material in court_surface tide_lock_surface; do
  git show "$base:godot/visual/$material.gdshader" > "$before/$material.gdshader"
done
RM_ARENA_SURFACE_BASELINE="$before" \
RM_ARENA_SURFACE_CAPTURES="$captures" \
godot --path godot --rendering-method gl_compatibility --audio-driver Dummy \
  --fixed-fps 60 --script res://tests/arena_surface_render.gd
```
