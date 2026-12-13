# 本地 Godot 打包

使用 Godot 4.3 stable 编辑器与对应导出模板。在仓库根目录运行以下命令，生成 Linux 和 Windows ZIP。

```sh
python3 tools/package_godot_release.py --godot /path/to/godot --skip-android
```

若已配置 Android SDK 和调试签名，去掉 `--skip-android` 可另外生成 ARM64 调试预览 ZIP。默认目录为 `dist/godot-local`，可用 `--output` 指定其他目录。脚本先导入资源、执行已有冒烟探针，再导出并打包。只有全部平台导出成功后才写出归档和 `SHA256SUMS.txt`。输出目录内的其他文件会保留，同名归档及其校验清单会更新。建议给本地包单独使用一个输出目录。

脚本使用当前工作区源码，包括尚未提交的改动。GitHub Actions 的发布包仍走 [Godot 工作流](../../../.github/workflows/godot.yml)，本地脚本不创建标签或上传资产。

本地以 4.3 stable 完成 Linux、Windows 和 Android 三个实际导出。三组冒烟探针、全部 ZIP 的 SHA-256 检查与输出目录内无关文件保留检查均通过。导出 Windows 文件不等于在 Windows 上运行。
