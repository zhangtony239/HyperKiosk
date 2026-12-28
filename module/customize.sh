#!/system/bin/sh
SKIPUNZIP=0

STATE_DIR="/data/adb/hyperkiosk"
GUARD_SRC="$MODPATH/common/hyperkiosk_guard.sh"
GUARD_DST="/data/adb/service.d/hyperkiosk_guard.sh"
QS_SRC="$MODPATH/common/hyperkiosk_quick_settings.sh"
QS_FLAG="$STATE_DIR/quick_settings_enabled"

choose_quick_settings() {
    # Returns 0 for Volume+ (install), 1 for Volume- (skip)
    if ! command -v getevent >/dev/null 2>&1; then
        ui_print "! 未找到 getevent，已默认跳过。"
        return 1
    fi

    ui_print "- 是否加装「HyperOS设置快捷切换」功能？"
    ui_print "  按住电源键并双击音量下：进入/杀进程退出系统设置"
    ui_print "  [音量+] 加装   [音量-] 跳过"

    ev=$(getevent -ql 2>/dev/null | grep -m 1 -E "KEY_VOLUME(UP|DOWN).*DOWN")
    case "$ev" in
        *KEY_VOLUMEUP*DOWN*)
            return 0
            ;;
        *KEY_VOLUMEDOWN*DOWN*)
            return 1
            ;;
        *)
            return 1
            ;;
    esac
}

ui_print "- Installing HyperKiosk guard script..."
mkdir -p /data/adb/service.d
mkdir -p "$STATE_DIR"
cp -f "$GUARD_SRC" "$GUARD_DST"
chmod 0755 "$GUARD_DST"

if choose_quick_settings; then
    echo "1" > "$QS_FLAG"
    ui_print "- 已选择：加装「HyperOS设置快捷切换」"
else
    echo "0" > "$QS_FLAG"
    ui_print "- 已选择：跳过「HyperOS设置快捷切换」"
fi

# Ensure module scripts are executable
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
set_perm "$GUARD_SRC" 0 0 0755
set_perm "$QS_SRC" 0 0 0755

if [ -f "$MODPATH/system/product/overlay/HyperKioskStatusBar.apk" ]; then
    chcon u:object_r:system_file:s0 "$MODPATH/system/product/overlay/HyperKioskStatusBar.apk" 2>/dev/null
fi

ui_print "- Installed guard to $GUARD_DST"
ui_print "- Note: reboot required to activate qemu.hw.mainkeys=1 and overlay changes."
