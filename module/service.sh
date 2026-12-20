#!/system/bin/sh
MODDIR=${0%/*}
GUARD_SRC="$MODDIR/common/hyperkiosk_guard.sh"
GUARD_DST="/data/adb/service.d/hyperkiosk_guard.sh"

# Re-deploy guard in case /data/adb/service.d was cleared.
if [ ! -f "$GUARD_DST" ] && [ -f "$GUARD_SRC" ]; then
    mkdir -p /data/adb/service.d
    cp -f "$GUARD_SRC" "$GUARD_DST"
    chmod 0755 "$GUARD_DST"
fi

# Guard script handles enabling overlays on boot.
# Nothing else needed here.
exit 0
