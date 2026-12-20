#!/system/bin/sh
GUARD_DST="/data/adb/service.d/hyperkiosk_guard.sh"
TARGET="com.android.internal.systemui.navbar.gestural"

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
