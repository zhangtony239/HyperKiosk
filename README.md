# HyperKiosk

HyperOS “真全屏” Magisk 模块开发仓库，内置基于 `uv` 的 APK overlay 反编译 / 检查 / 回编 / 签名 / 模块打包套件。

## 目录结构

- `src/hyperkiosk/` — CLI 与工具实现（`uv run hk`）
- `samples/` — 放从设备导出的可疑 `overlay.apk`（gitignore）
- `work/` — `apktool` 反编译与回编中间产物（gitignore）
- `tools/` — 便携版 JRE / `apktool` / `uber-apk-signer`（gitignore）
- `overlays/` — 自建或修改的 RRO overlay 源码
- `module/` — Magisk 模块源码
- `dist/` — 打包后的 Magisk 模块 zip（gitignore）

## 常用命令

```powershell
# 1. 检查本地与 tools/ 工具链状态
uv run hk doctor

# 2. 自动下载便携版 Temurin JRE 21 + apktool.jar + uber-apk-signer.jar 到 tools/
uv run hk bootstrap

# 如需同时下载 jadx
uv run hk bootstrap --with-jadx

# 3. 批量反编译 samples/ 下的 overlay APK（默认跳过 dex）
uv run hk decompile samples/

# 4. 汇总检查 manifest 元数据与状态栏/导航栏/挖孔相关资源
uv run hk inspect work/decoded/

# 显示全部资源
uv run hk inspect work/decoded/ --all

# 5. 回编并自动 zipalign + debug 签名
uv run hk build-overlay overlays/my_overlay

# 6. 打包 Magisk 模块（自动规范 LF 换行与脚本权限）
uv run hk pack-module
```

## 当前模块进度

- **导航栏（已集成）**：
  - `system.prop` 设置 `qemu.hw.mainkeys=1`（随模块禁用自动失效）。
  - `/data/adb/service.d/hyperkiosk_guard.sh` 在开机后检查模块状态：
    - 启用：首次记录原始状态，执行 `cmd overlay enable com.android.internal.systemui.navbar.gestural`。
    - 禁用：还原原始状态（通常为 `disable`）。
    - 卸载：还原原始状态并清理守护脚本与状态目录。
- **状态栏（待分析）**：
  - 请将导出的可疑 `overlay.apk` 放入 `samples/` 后再拆解分析。
