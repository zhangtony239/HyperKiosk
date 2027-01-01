#!/system/bin/sh
SKIPUNZIP=0

STATE_DIR="/data/adb/hyperkiosk"
GUARD_SRC="$MODPATH/common/hyperkiosk_guard.sh"
GUARD_DST="/data/adb/service.d/hyperkiosk_guard.sh"
VOL_OVERLAY_SRC="$MODPATH/common/HyperKioskVolumeUI.apk"
VOL_OVERLAY_FLAG="$STATE_DIR/hide_volume_ui_enabled"

choose_hide_volume_ui() {
    # Returns 0 for Volume+ (inject), 1 for Volume- (skip)
    if [ ! -f "$VOL_OVERLAY_SRC" ]; then
        ui_print "! HyperKioskVolumeUI.apk not found, skipping."
        return 1
    fi
    if ! command -v getevent >/dev/null 2>&1; then
        ui_print "! getevent not found, skipping volume UI overlay."
        return 1
    fi

    ui_print "- 是否注入「屏蔽系统音量UI」覆盖层？"
    ui_print "  屏蔽音量键弹窗（保留音量调节、控制中心音量条与安全音量提示）"
    ui_print "  [音量+] 注入   [音量-] 不注入"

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

if choose_hide_volume_ui; then
    if [ -d "$MODPATH/product/overlay" ]; then
        VOL_OVERLAY_DST="$MODPATH/product/overlay/HyperKioskVolumeUI.apk"
    else
        mkdir -p "$MODPATH/system/product/overlay"
        VOL_OVERLAY_DST="$MODPATH/system/product/overlay/HyperKioskVolumeUI.apk"
    fi
    cp -f "$VOL_OVERLAY_SRC" "$VOL_OVERLAY_DST"
    echo "1" > "$VOL_OVERLAY_FLAG"
    ui_print "- 已选择：注入「屏蔽系统音量UI」"
else
    rm -f "$MODPATH/system/product/overlay/HyperKioskVolumeUI.apk" "$MODPATH/product/overlay/HyperKioskVolumeUI.apk"
    echo "0" > "$VOL_OVERLAY_FLAG"
    ui_print "- 已选择：不注入「屏蔽系统音量UI」"
fi

# Ensure module scripts are executable
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
set_perm "$GUARD_SRC" 0 0 0755

for apk in \
    "$MODPATH/system/product/overlay/HyperKioskStatusBar.apk" \
    "$MODPATH/product/overlay/HyperKioskStatusBar.apk" \
    "$MODPATH/system/product/overlay/HyperKioskVolumeUI.apk" \
    "$MODPATH/product/overlay/HyperKioskVolumeUI.apk"; do
    if [ -f "$apk" ]; then
        chcon u:object_r:system_file:s0 "$apk" 2>/dev/null
    fi
done

ui_print "- Installed guard to $GUARD_DST"
ui_print "- Note: reboot required to activate qemu.hw.mainkeys=1 and overlay changes."
