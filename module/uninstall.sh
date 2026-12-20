#!/system/bin/sh
STATE_DIR=/data/adb/hyperkiosk
ORIG_FILE="$STATE_DIR/orig_overlays.txt"
GUARD_DST="/data/adb/service.d/hyperkiosk_guard.sh"
TARGET_OVERLAYS="com.android.internal.systemui.navbar.gestural"

for pkg in $TARGET_OVERLAYS; do
    orig=""
    if [ -f "$ORIG_FILE" ]; then
        orig=$(grep "^${pkg}=" "$ORIG_FILE" 2>/dev/null | head -n 1 | cut -d= -f2)
    fi
    if [ "$orig" = "1" ]; then
        cmd overlay enable "$pkg" >/dev/null 2>&1
    else
        cmd overlay disable "$pkg" >/dev/null 2>&1
    fi
done

rm -f "$GUARD_DST"
rm -rf "$STATE_DIR"
