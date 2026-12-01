# 涂装车库 / Livery garage

从**赛前简报 → 涂装车库**进入。比赛进行中不能切换，以免退出车库时丢失本局。此场景只预览红方 01 号机器人的外观，不是现实车辆的配置工具。

| 涂装 | 可辨识的造型 |
| --- | --- |
| 原厂钢灰 / Factory steel | 钢灰车身，两道标记 |
| 象牙白线 / Ivory line | 暖白车身，一道标记 |
| 石墨三线 / Graphite three | 深灰车身，三道琥珀色标记 |

**先预览，再应用。** 点击样本仅更新转台里的实际 3D 模型。点击「应用到红方 01 号」才保存到本机；「预览原厂涂装」不写入存档。「放弃预览并返回」会保留上次应用的外观。保存失败会明确提示，不会假装已经生效。蓝方身份色、双方 HP、碰撞、移动、比赛规则均不受影响。

- 鼠标或一根手指拖动模型可旋转视角。Q/E 或视角按钮分步旋转。鼠标滚轮缩放；Home / 复位视角恢复初始视角。
- 小屏侧栏可以滚动，样本同时带名称、编号式条纹和颜色，不要求玩家仅靠色觉选择。车库沿用两种游戏模式的界面语言。
- 预览与赛场使用同一个 `RMUCRobotVisual`。模型的红色识别灯和车号保持不变；车身、轮毂内衬与条纹组成涂装。展台的独立相机不会影响比赛相机。

## Verification

The profile, match binding and interactive garage have distinct tests. The UI probe enters through the real match briefing, sends mouse/touch drags and button clicks, checks that preview/reset/back don't persist a change, and checks an explicit save error. It uses a private temporary profile instead of editing a player's livery. `RM_GARAGE_CAPTURES` can point to an existing directory when running the same probe on a real display.

```sh
python tools/check_godot_probe.py --godot godot --script res://tests/livery_profile.gd --expect GODOT_LIVERY_PROFILE_OK --fixed-fps 60
python tools/check_godot_probe.py --godot godot --script res://tests/livery_match.gd --expect GODOT_LIVERY_MATCH_OK --fixed-fps 60
python tools/check_godot_probe.py --godot godot --script res://tests/livery_studio.gd --expect GODOT_LIVERY_STUDIO_OK --fixed-fps 60
```
