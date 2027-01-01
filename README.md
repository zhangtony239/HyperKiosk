# HyperKiosk

**English** | [简体中文](README_zh.md)

A **true-fullscreen (kiosk-style)** Magisk / KernelSU module for **HyperOS**: completely removes the navigation bar and collapses both the status bar height and display cutout inset, with **all changes reversible via the module toggle**.

**Tested On**: Xiaomi 13 (`fuxi`) / Android 16 / **HyperOS OS3.0** / **KernelSU-Next** (no metamodule required)

> **Bonus Finding**: HyperOS 3's **Dynamic Island** is implemented independently, so collapsing the status bar and clearing the display cutout inset does not affect it.

### Installation
1. Download the module zip from [Releases](https://github.com/zhangtony239/HyperKiosk/releases/latest) (e.g. `HyperKiosk-v0.5.0.zip`) and install it in KernelSU / KernelSU-Next / Magisk.
2. During installation, press **Volume+** to inject the optional **Hide System Volume UI** overlay (`com.hyperkiosk.overlay.volumeui`), or **Volume-** to skip it.
3. **Reboot**.
4. If you previously installed other navbar/status-bar mods or manually modified `qemu.hw.mainkeys`, clean them up first to avoid conflicts.

### Compatibility Notes
- The bundled overlay targets `compileSdkVersion="36"` (Android 16) and covers density qualifiers: `values`, `values-440dpi`, `values-xhdpi`, `values-xxhdpi`, `values-xxxhdpi`.
- On **KernelSU / KernelSU-Next without a metamodule**, the module automatically mounts the overlay onto `/product/overlay` using a `tmpfs`-backed `overlayfs` mount (bypassing f2fs restrictions on `/data`). On **Magisk** or setups with a metamodule, the fallback mount is skipped automatically to avoid double mounting.
- Original overlay partition and `priority` may vary across devices. See the debugging commands below if it does not take effect on another model.

### How It Works

| Target | Implementation | Reversibility |
| --- | --- | --- |
| Seal navigation bar | `qemu.hw.mainkeys=1` in `system.prop` | Automatically dropped after disabling the module and rebooting |
| Force AOSP dead navbar state | `cmd overlay enable com.android.internal.systemui.navbar.gestural` | `/data/adb/service.d/hyperkiosk_guard.sh` checks module presence & `disable` flag on boot, saving/restoring the original state |
| Zero status bar height | Static RRO `com.hyperkiosk.overlay.statusbar` (`priority=1001`, `targetPackage=android`) overrides `status_bar_height_default/portrait/landscape` to `0.0px` | Static mount only exists while the module is enabled; disabling and rebooting restores default |
| Zero cutout inset | Same RRO overrides `config_mainBuiltInDisplayCutout` to an empty string (Android computes `max(status_bar_height, cutout.safeInsetTop)`) | Same as above |
| Hide system volume UI (optional) | Static RRO `com.hyperkiosk.overlay.volumeui` (`priority=1001`, `targetPackage=com.android.systemui`) overrides `bool/enable_volume_ui` to `false` (keeps volume adjustment, Control Center slider, and `enable_safety_warning`) | Stored in `module/common/` and only copied into the overlay dir on **Volume+** during install; disabling and rebooting restores default |
| Mount without metamodule | `post-fs-data.sh` copies any module overlay APKs not yet visible under `/product/overlay` to `/dev/hyperkiosk_overlay` (`tmpfs`, label `u:object_r:system_file:s0`) and stacks it onto `/product/overlay` via `mount -t overlay` | `post-fs-data.sh` only runs while the module is enabled |

### Project Structure

```text
HyperKiosk/
├── pyproject.toml                  # uv project, exposes `hk` / `hyperkiosk` CLI
├── src/hyperkiosk/                 # APK toolchain wrappers
│   ├── cli.py                      # doctor / bootstrap / decompile / inspect / build-overlay / pack-module
│   ├── toolchain.py                # Portable Temurin JRE 21 / apktool / uber-apk-signer / jadx manager
│   ├── overlay_inspect.py          # Decoded Manifest & res/values*/ parser
│   └── module_pack.py              # Magisk zip packager (enforces LF line endings + Unix permissions)
├── overlays/
│   ├── HyperKioskStatusBar/        # Status bar + cutout RRO overlay source
│   └── HyperKioskVolumeUI/         # Optional volume UI suppression RRO overlay source
├── module/                         # Magisk / KernelSU module source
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
├── samples/                        # [gitignored] Pulled stock overlay APKs
├── work/                           # [gitignored] Decoded/built artifacts & apktool framework cache
├── tools/                          # [gitignored] Portable Java / apktool / uber-apk-signer
└── dist/                           # [gitignored] Output module zip packages
```

### Setup & Common Commands

Requires [`uv`](https://docs.astral.sh/uv/). Java, `apktool`, and `uber-apk-signer` can be downloaded locally into `tools/` via `hk bootstrap` without polluting system environment variables.

```powershell
# 1. Check local and tools/ toolchain status
uv run hk doctor

# 2. Download portable Temurin JRE 21 + apktool + uber-apk-signer
uv run hk bootstrap

# Optionally include jadx
uv run hk bootstrap --with-jadx

# 3. Batch decompile overlay APKs in samples/ (skips dex by default)
uv run hk decompile samples/

# 4. Inspect manifest metadata and status bar / navbar / cutout resources
uv run hk inspect work/decoded/

# 5. Rebuild, zipalign, and debug-sign an overlay APK
uv run hk build-overlay overlays/HyperKioskStatusBar

# 6. Copy the signed APKs into the module and package (enforces LF + Unix permissions)
Copy-Item -Force work\built\signed\HyperKioskStatusBar-aligned-debugSigned.apk module\system\product\overlay\HyperKioskStatusBar.apk
Copy-Item -Force work\built\signed\HyperKioskVolumeUI-aligned-debugSigned.apk module\common\HyperKioskVolumeUI.apk
uv run hk pack-module
```

### On-Device Debugging

```sh
# Verify overlay mount & SELinux label
ls -lZ /product/overlay/HyperKioskStatusBar.apk /product/overlay/HyperKioskVolumeUI.apk

# Check overlay state & priority
cmd overlay dump com.hyperkiosk.overlay.statusbar
cmd overlay lookup --verbose android android:dimen/status_bar_height_portrait
cmd overlay dump com.hyperkiosk.overlay.volumeui
cmd overlay lookup --verbose com.android.systemui com.android.systemui:bool/enable_volume_ui

# Check navbar property & overlay list
getprop qemu.hw.mainkeys
cmd overlay list android

# Inspect effective DisplayCutout and StatusBar insets
dumpsys window displays
```
