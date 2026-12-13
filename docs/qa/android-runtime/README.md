# Android ARM64 预览包运行验收

Android 预览包使用 Godot 4.3 的 Android 调试模板。运行检查从原始、未重打包的 APK 安装，逐项确认 Android 实际装入的 `base.apk` SHA-256、ARM64 ABI、游戏的前台 Activity 与 SurfaceView。只有 Godot 的实际赛前简报绘制后才会输出启动成功标记。检查同时拒绝崩溃、Godot 脚本或引擎错误、着色器链接失败，以及竖屏截图。报告保留运行环境、进程日志、横屏截图和包哈希。

## GitHub Actions

在 [Godot desktop and Android](https://github.com/wsw12321/RM-simulator/actions/workflows/godot.yml) 手动运行工作流时勾选 **android_emulator**。测试按同次运行的 artifact ID 下载已构建并校验的包，不会重签名，不需要发行标签。运行同一个 APK 的全新安装和覆盖安装，期间在模拟器内创建一个应用私有文件并确认覆盖后仍在。原始 ZIP/APK 和诊断报告使用不同的 Actions artifacts。失败也会保留已收集的报告。

这项检查目前是手动选项。GitHub 托管运行器尚未实跑，默认发布仍沿用原构建验证。手动检查依赖托管运行器的 KVM、Google SDK 下载与驱动可用性，留有 20 分钟工作流超时。计划先核实托管环境的成功运行和耗时，再评估是否常态化。

## 本地复验

下列命令适用于可访问 `/dev/kvm` 的 Linux x86-64 主机。准备 Android SDK Platform Tools、支持 `swangle` 的 Emulator（本次为 37.4.3）和 `system-images;android-34;google_apis;x86_64` 系统镜像。Google APIs 镜像 revision 14 的设备 ABI 列表有 `arm64-v8a`，由 Android 的 `libndk_translation.so` 执行 ARM64 程序。见 [Android 模拟器的图形与虚拟机加速说明](https://developer.android.com/studio/run/emulator-acceleration)。

```sh
# 指向含 emulator、platform-tools 和 system-images 的目录。
export ANDROID_HOME=/path/to/android-sdk
sdkmanager 'platform-tools' 'emulator' 'system-images;android-34;google_apis;x86_64'
# digest 从可信的同次构建 SHA256SUMS.txt 取得。
bash tools/run_android_emulator_probe.sh /path/to/preview.apk "$digest" /tmp/new-rm-android-report
```

脚本使用一次性的 AVD 和独立 adb 端口。已有模拟器或 adb 占用端口时，可设置 `RM_ANDROID_EMULATOR_PORT` 和 `RM_ANDROID_ADB_PORT`。也可在明确选定的 adb 设备上复用检查：

```sh
python3 tools/check_android_runtime.py --serial emulator-5554 \
  --apk /path/to/preview.apk --sha256 "$digest" --output /tmp/new-rm-device-report
```

若已经安装游戏，必须显式加 `--replace` 才允许覆盖。脚本不会卸载、清空或回退设备上的游戏。只有相同签名且允许升级的 APK 才能覆盖。各次 CI 调试包独立生成签名密钥，因此无法承诺跨构建覆盖。遇到签名不兼容请先保留已有存档，报告会记录 Android 返回的拒绝原因。

## 本次实测与边界

| 环境 | 观察结果 |
| --- | --- |
| 本机 KVM，API 34 Google APIs x86_64 rev 14，ARM64 翻译，软件 ANGLE（GLES 3.1） | 通过全新安装、横屏赛前简报绘制、同一 APK 覆盖重装及测试文件保留。人工 adb 轻触开始后也确认了 3D 场地、计分板和触控控件。 |
| 同一模拟器和 APK，旧 `swiftshader_indirect` 后端（GLES 3.0） | Android 可启动并显示 2D 界面。Godot 4.3 的 3D 着色器链接报告 `GL_MAX_FRAGMENT_UNIFORM_VECTORS` 超限，场地背景消失，检查失败。启动对照没有改变游戏视觉设置。 |
| 同一设备，另一临时密钥签名的 APK | 覆盖请求返回 `INSTALL_FAILED_UPDATE_INCOMPATIBLE`。游戏的私有测试文件仍在。 |

| 旧 SwiftShader 的赛前简报 | ANGLE 的赛前简报 |
| --- | --- |
| ![旧 SwiftShader 中可见 2D 简报，场地背景缺失](swiftshader-briefing.webp) | ![软件 ANGLE 中的横屏简报及 3D 场地](angle-briefing.webp) |

[同一模拟器进入对局后的实际画面](angle-match.webp)

自动化覆盖 APK 安装、首次绘制和同签名重装。本地模拟器结论不代表手机原生 ARM64、手机 GPU、触屏设备体验、长时间运行或跨发版更新表现。
