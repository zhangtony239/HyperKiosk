#!/system/bin/sh
STATE_DIR=/data/adb/hyperkiosk
ORIG_FILE="$STATE_DIR/orig_overlays.txt"
QS_PID="$STATE_DIR/quick_settings.pid"
GUARD_DST="/data/adb/service.d/hyperkiosk_guard.sh"
TARGET_OVERLAYS="com.android.internal.systemui.navbar.gestural"

stop_quick_settings() {
    [ -f "$QS_PID" ] || return 0
    pid=$(cat "$QS_PID" 2>/dev/null)
    if [ -n "$pid" ]; then
        pkill -P "$pid" >/dev/null 2>&1
        kill "$pid" >/dev/null 2>&1
    fi
    rm -f "$QS_PID"
}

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

stop_quick_settings
rm -f "$GUARD_DST"
rm -rf "$STATE_DIR"
