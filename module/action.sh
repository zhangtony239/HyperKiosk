#!/system/bin/sh
MODDIR=${0%/*}
STATE_DIR=/data/adb/hyperkiosk
GUARD_DST="/data/adb/service.d/hyperkiosk_guard.sh"
QS_SCRIPT="$MODDIR/common/hyperkiosk_quick_settings.sh"
QS_FLAG="$STATE_DIR/quick_settings_enabled"
QS_PID="$STATE_DIR/quick_settings.pid"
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

if [ -f "$QS_FLAG" ] && [ "$(cat "$QS_FLAG" 2>/dev/null)" = "1" ]; then
    pid=""
    [ -f "$QS_PID" ] && pid=$(cat "$QS_PID" 2>/dev/null)
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
        echo "quick settings: enabled (running, pid=$pid)"
    elif [ -f "$QS_SCRIPT" ]; then
        echo "quick settings: enabled (stopped), starting now..."
        HYPERKIOSK_NOWAIT=1 sh "$QS_SCRIPT" >/dev/null 2>&1 &
        echo "done."
    else
        echo "quick settings: enabled (script missing)"
    fi
else
    echo "quick settings: disabled (skipped during install)"
fi
