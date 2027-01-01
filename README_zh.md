# HyperKiosk

[English](README.md) | **简体中文**

为 **HyperOS** 打造的“真全屏”（Kiosk 风格）Magisk / KernelSU 模块：**完全移除导航栏与顶部状态栏/挖孔安全区占位，且所有改动均随模块开关可逆。**

**测试环境**：Xiaomi 13 (`fuxi`) / Android 16 / **HyperOS OS3.0** / **KernelSU-Next**（无需 metamodule）

> **实测彩蛋**：HyperOS 3 的**灵动岛是独立实现的**，压扁状态栏与清空挖孔 inset 后灵动岛功能不受影响。

### 安装步骤
1. 从 [Releases](https://github.com/zhangtony239/HyperKiosk/releases/latest) 下载模块包，在 KernelSU / KernelSU-Next / Magisk 中安装。
2. 安装过程中按 **音量+** 注入可选的「屏蔽系统音量UI」覆盖层（`com.hyperkiosk.overlay.volumeui`），按 **音量-** 则不注入。
3. **重启设备**。
4. 若此前装过其他改导航栏/状态栏高度的模块或手动改过 `qemu.hw.mainkeys`，建议先清理以免冲突。

### 兼容性说明
- 目前的 overlay 针对 `compileSdkVersion="36"`（Android 16）打包，覆盖密度限定符：`values`、`values-440dpi`、`values-xhdpi`、`values-xxhdpi`、`values-xxxhdpi`。
- 在 **KernelSU / KernelSU-Next 未安装 metamodule** 时，模块会自动启用 `tmpfs` 中转的 `overlayfs` 叠挂到 `/product/overlay`（绕过 `/data` f2fs 限制）；在 **Magisk** 或已装 metamodule 的环境下会自动跳过回退挂载，避免重复挂载。
- 不同机型的原厂 overlay 分区或 `priority` 可能不同；如果其他机型上没有生效，请参考下方“开发者调试命令”核对。

### 模块原理

| 目标 | 实现方式 | 可逆机制 |
| --- | --- | --- |
| 导航栏封印 | `system.prop` 设置 `qemu.hw.mainkeys=1` | 模块禁用重启后自动失效 |
| 导航栏切入 AOSP 失效模式 | `cmd overlay enable com.android.internal.systemui.navbar.gestural` | `/data/adb/service.d/hyperkiosk_guard.sh` 开机检测模块存在性与 `disable` 文件，自动记录/还原 |
| 状态栏高度归零 | 静态 RRO `com.hyperkiosk.overlay.statusbar`（`priority=1001`，`targetPackage=android`）覆盖 `status_bar_height_default/portrait/landscape` 为 `0.0px` | 静态挂载仅在模块启用时存在，禁用重启即失效 |
| 挖孔 inset 归零 | 同一个 RRO 覆盖 `config_mainBuiltInDisplayCutout` 为空字符串（因为 Android 计算状态栏高度取 `max(status_bar_height, cutout.safeInsetTop)`） | 同上 |
| 屏蔽系统音量UI（可选） | 静态 RRO `com.hyperkiosk.overlay.volumeui`（`priority=1001`，`targetPackage=com.android.systemui`）覆盖 `bool/enable_volume_ui` 为 `false`（保留音量调节、控制中心音量条与安全音量提示） | APK 存放在 `module/common/`，仅在安装时按 **音量+** 才复制到 overlay 目录；禁用重启即失效 |
| 无 metamodule 挂载兼容 | `post-fs-data.sh` 复制模块下尚未出现在 `/product/overlay` 的 APK 到 `/dev/hyperkiosk_overlay`（`tmpfs`，标签 `u:object_r:system_file:s0`）再 `mount -t overlay` 叠挂到 `/product/overlay` | 仅模块启用时执行 `post-fs-data.sh` |

### 目录结构

```text
HyperKiosk/
├── pyproject.toml                  # uv 管理，CLI 入口 `hk` / `hyperkiosk`
├── src/hyperkiosk/                 # APK 工具链封装
│   ├── cli.py                      # doctor / bootstrap / decompile / inspect / build-overlay / pack-module
│   ├── toolchain.py                # 便携版 Temurin JRE 21 / apktool / uber-apk-signer / jadx 管理
│   ├── overlay_inspect.py          # 解析反编译后的 Manifest 与 res/values*/
│   └── module_pack.py              # 打包 Magisk zip（强制 LF 换行 + Unix 权限位）
├── overlays/
│   ├── HyperKioskStatusBar/        # 状态栏 + 挖孔 RRO overlay 源码
│   └── HyperKioskVolumeUI/         # 可选屏蔽系统音量UI RRO overlay 源码
├── module/                         # Magisk / KernelSU 模块源码
│   ├── module.prop
│   ├── system.prop
│   ├── customize.sh
│   ├── post-fs-data.sh
│   ├── service.sh
│   ├── action.sh
│   ├── uninstall.sh
│   ├── common/
│   │   ├── hyperkiosk_guard.sh
│   │   └── HyperKioskVolumeUI.apk
│   └── system/product/overlay/HyperKioskStatusBar.apk
├── samples/                        # [gitignore] 从设备导出的原始 overlay.apk
├── work/                           # [gitignore] 反编译/构建中间产物与 apktool framework 缓存
├── tools/                          # [gitignore] 便携版 Java / apktool / uber-apk-signer
└── dist/                           # [gitignore] 输出的模块 zip 包
```

### 环境准备与常用命令

需要 [`uv`](https://docs.astral.sh/uv/)；Java、apktool、uber-apk-signer 可由 `hk bootstrap` 自动下载到 `tools/`（不污染系统环境变量）。

```powershell
# 1. 检查本地与 tools/ 工具链状态
uv run hk doctor

# 2. 自动下载便携版 Temurin JRE 21 + apktool + uber-apk-signer
uv run hk bootstrap

# 如需同时下载 jadx
uv run hk bootstrap --with-jadx

# 3. 批量反编译 samples/ 下的 overlay APK（默认跳过 dex）
uv run hk decompile samples/

# 4. 汇总检查 manifest 元数据与状态栏/导航栏/挖孔相关资源
uv run hk inspect work/decoded/

# 5. 回编并自动 zipalign + debug 签名
uv run hk build-overlay overlays/HyperKioskStatusBar

# 6. 复制签名后的 APK 到模块目录并打包（自动规范 LF 换行与脚本权限）
Copy-Item -Force work\built\signed\HyperKioskStatusBar-aligned-debugSigned.apk module\system\product\overlay\HyperKioskStatusBar.apk
Copy-Item -Force work\built\signed\HyperKioskVolumeUI-aligned-debugSigned.apk module\common\HyperKioskVolumeUI.apk
uv run hk pack-module
```

### 实机调试命令

```sh
# 确认 overlay 是否挂载与 SELinux 标签
ls -lZ /product/overlay/HyperKioskStatusBar.apk /product/overlay/HyperKioskVolumeUI.apk

# 查看 overlay 状态与优先级
cmd overlay dump com.hyperkiosk.overlay.statusbar
cmd overlay lookup --verbose android android:dimen/status_bar_height_portrait
cmd overlay dump com.hyperkiosk.overlay.volumeui
cmd overlay lookup --verbose com.android.systemui com.android.systemui:bool/enable_volume_ui

# 查看当前导航栏属性与 overlay 列表
getprop qemu.hw.mainkeys
cmd overlay list android

# 查看实际 DisplayCutout 与 StatusBar insets
dumpsys window displays
```
