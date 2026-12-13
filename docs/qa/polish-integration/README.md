# 对局、驾驶训练与本机场地验证

本次从 `8e52685` 开始，在 `codex/rm-polish` 整合对局操作、驾驶训练、本机场地与车库、发布工具的分支提交。下表区分执行环境和可得结论。

| 范围 | 本次验证 |
| --- | --- |
| Godot 源码 | 官方 4.3 stable。无头回归覆盖两个场地、记分、对局输入、音效、驾驶和迁移探针。对局键盘 31 项、驾驶自由练习 83 项。 |
| Linux Godot 独立包 | 从 Linux 压缩包解出程序，在 X11／Mesa llvmpipe 运行八组原生图形检查。其中简报、手柄、紧凑驾驶流程、图册和成绩簿共 265 项，三组额外检查覆盖比赛进行、暂停和训练场景关窗。 |
| Android ARM64 预览 | 签名、权限、横屏入口和资源通过检查。Android 14 Google APIs x86-64 模拟器使用 ARM64 翻译和软件 ANGLE（GLES 3.1），通过安装、1280×720 的首个 3D 简报画面、同签名覆盖和私有测试文件保留。 |
| 旧 SwiftShader | 同类模拟器的 GLES 3.0 后端出现 Godot 4.3 的片元着色器 uniform 上限错误。2D 界面可出现，场地的 3D 背景缺失。详见 [Android 运行验收](../android-runtime/README.md)。 |
| Windows | 导出 x86-64 EXE，确认 ZIP 内的 EXE 与同次导出的原始 EXE 逐字节一致。提供[可手动运行的无头检查](../windows-headless/README.md)，本轮还没有原生 Windows 运行结果。 |
| 本机浏览器工具 | C++ 的 31 个测试程序、Python 的 35 组测试及 Node 事件处理回归通过。Python 共报告 353 项，其中 1 项按条件跳过。用 Chromium 验证了场地驾驶和车库，也复跑了原沙盒、目标区和规则实验对局的实际页面。 |

Linux 图形运行使用注入的键盘、触摸和手柄事件。实体手柄、Android 真机、跨签名 APK 更新和 Windows 图形体验仍待验收。独立 Godot 平台包使用 `518a6f7` 的游戏资源。后续提交更新验收工具和说明。

## 原生画面

| 640×360 简报与输入 | 640×360 实际训练 |
| --- | --- |
| ![连接手柄后，中文简报显示启用提示](controller-briefing-640-zh.webp) | ![中文成绩簿显示毫秒级个人最佳、奖牌和下一目标](training-logbook-640-zh.webp) |
| ![右摇杆控制的原生瞄准标记](controller-aim-640.webp) | ![中文图册显示向指定赛段进入自由练习的动作](training-atlas-640-zh.webp) |

训练画面使用测试比赛和成绩，未读取玩家存档。[Android 整合包的 1280×720 首屏](android-integrated-briefing.webp)来自上述模拟器。

## 场地与本地存档的边界

官方参考 STEP 的原始文件已核对校验值，20 mm 分层地形、场地清单和抽样报告均可逐字节重建。模型按手册外廓裁切。碰撞、越障、检测和车辆动力学仍有工程近似。详见[场地说明](../../../field_sim/README.md)与[来源和许可说明](../../../field_sim/field/rmuc2027_v1/NOTICE.md)。

车辆在本机保存。场地页面只驱动虚拟车辆。驾驶试炼保留旧版存档，并独立保存各条赛道的最快成绩和影迹开关。双进程 Godot 4.3 Linux 探针已覆盖重叠写入、同毫秒并列和同时修改用户偏好。新格式兼容读取旧文件，旧版游戏无法读到新增成绩。

更新存档后重新导出 Linux 独立版，通过双进程存档探针的 44 项检查和九组训练图形检查的 396 项断言。无头和图形探针同时比对旧文件与新增数据目录，确认自由练习、驾驶入门、路线图册和成绩簿保持存档原样。

## 复验入口

- 在全新用户数据目录运行 [Godot 无头与图形探针](../../../godot/README.md#acceptance)。
- 下载同次构建产物，使用 [Linux 独立包检查](../main-integration/README.md#复跑-linux-独立包)。手柄探针为 `res://tests/gamepad.gd`，成功标记为 `GODOT_GAMEPAD_OK`，需传入 `--fixed-fps 60`。
- 使用[本地 Godot 打包器](../godot-packager/README.md)导出预览，或按[运行说明](../android-runtime/README.md)验证同一 APK。
- 运行[旧版工具回归](../../../field_sim/README.md#测试)，需要实际页面时启用 Chromium 选项。

## 源码与包校验

在 Git 工作区可以运行 `sha256sum -c MANIFEST.sha256` 检查当前源码和资源。`MANIFEST.sha256` 涵盖 Git 跟踪文件（除自身），以工作区字节计算，因此 Windows 批处理文件按仓库规则使用 CRLF。

维护此清单时，先将新增文件加入 Git，再在仓库根目录运行以下命令。

```sh
git ls-files -z -- . ':!MANIFEST.sha256' | xargs -0 sha256sum > MANIFEST.sha256
sha256sum -c MANIFEST.sha256
```

打包产物有各自校验清单，使用包所在目录下的清单即可。
