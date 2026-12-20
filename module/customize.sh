#!/system/bin/sh
SKIPUNZIP=0

GUARD_SRC="$MODPATH/common/hyperkiosk_guard.sh"
GUARD_DST="/data/adb/service.d/hyperkiosk_guard.sh"

ui_print "- Installing HyperKiosk guard script..."
mkdir -p /data/adb/service.d
cp -f "$GUARD_SRC" "$GUARD_DST"
chmod 0755 "$GUARD_DST"

# Ensure module scripts are executable
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
set_perm "$GUARD_SRC" 0 0 0755

if [ -f "$MODPATH/system/product/overlay/HyperKioskStatusBar.apk" ]; then
    chcon u:object_r:system_file:s0 "$MODPATH/system/product/overlay/HyperKioskStatusBar.apk" 2>/dev/null
fi

ui_print "- Installed guard to $GUARD_DST"
ui_print "- Note: reboot required to activate qemu.hw.mainkeys=1 and overlay changes."
