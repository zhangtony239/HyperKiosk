#!/system/bin/sh
GUARD_DST="/data/adb/service.d/hyperkiosk_guard.sh"
TARGET="com.android.internal.systemui.navbar.gestural"
VOL_FLAG="/data/adb/hyperkiosk/hide_volume_ui_enabled"
VOL_APK="/product/overlay/HyperKioskVolumeUI.apk"

echo "=== HyperKiosk Status ==="
echo "qemu.hw.mainkeys = $(getprop qemu.hw.mainkeys)"
echo "overlay state:"
cmd overlay list 2>/dev/null | grep "$TARGET" || echo "  (not found in cmd overlay list)"

if [ -f "$GUARD_DST" ]; then
    echo "guard script: present ($GUARD_DST)"
    echo "syncing overlay state now..."
    HYPERKIOSK_NOWAIT=1 sh "$GUARD_DST"
    echo "done."
else
    echo "guard script: MISSING ($GUARD_DST)"
fi

if [ -f "$VOL_FLAG" ] && [ "$(cat "$VOL_FLAG" 2>/dev/null)" = "1" ]; then
    echo "hide volume UI: enabled"
else
    echo "hide volume UI: disabled (skipped during install)"
fi
if [ -f "$VOL_APK" ]; then
    echo "  overlay file: present ($VOL_APK)"
else
    echo "  overlay file: not mounted"
fi
echo "  enable_volume_ui = $(cmd overlay lookup com.android.systemui com.android.systemui:bool/enable_volume_ui 2>/dev/null)"
