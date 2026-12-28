#!/system/bin/sh
MODDIR=${0%/*}
STATE_DIR=/data/adb/hyperkiosk
GUARD_SRC="$MODDIR/common/hyperkiosk_guard.sh"
GUARD_DST="/data/adb/service.d/hyperkiosk_guard.sh"
QS_SCRIPT="$MODDIR/common/hyperkiosk_quick_settings.sh"
QS_FLAG="$STATE_DIR/quick_settings_enabled"

# Re-deploy guard in case /data/adb/service.d was cleared.
if [ ! -f "$GUARD_DST" ] && [ -f "$GUARD_SRC" ]; then
    mkdir -p /data/adb/service.d
    cp -f "$GUARD_SRC" "$GUARD_DST"
    chmod 0755 "$GUARD_DST"
fi

# Start HyperOS Settings Quick Switch daemon if opted in during install.
if [ -f "$QS_FLAG" ] && [ "$(cat "$QS_FLAG" 2>/dev/null)" = "1" ] && [ -f "$QS_SCRIPT" ]; then
    if [ ! -f "$MODDIR/disable" ] && [ ! -f "$MODDIR/remove" ]; then
        sh "$QS_SCRIPT" >/dev/null 2>&1 &
    fi
fi

# Guard script handles enabling overlays on boot.
exit 0
