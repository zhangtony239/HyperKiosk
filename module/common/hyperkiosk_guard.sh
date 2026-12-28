#!/system/bin/sh
# HyperKiosk guard script installed to /data/adb/service.d/hyperkiosk_guard.sh
# Ensures persistent `cmd overlay` changes follow the module's enabled/disabled/removed state.

MODDIR=/data/adb/modules/hyperkiosk
STATE_DIR=/data/adb/hyperkiosk
ORIG_FILE="$STATE_DIR/orig_overlays.txt"
QS_PID="$STATE_DIR/quick_settings.pid"

stop_quick_settings() {
    [ -f "$QS_PID" ] || return 0
    pid=$(cat "$QS_PID" 2>/dev/null)
    if [ -n "$pid" ]; then
        pkill -P "$pid" >/dev/null 2>&1
        kill "$pid" >/dev/null 2>&1
    fi
    rm -f "$QS_PID"
}

# Space-separated overlay packages managed by HyperKiosk.
# (Add status bar overlay package(s) here if handled via `cmd overlay`.)
TARGET_OVERLAYS="com.android.internal.systemui.navbar.gestural"

wait_for_boot() {
    while [ "$(getprop sys.boot_completed)" != "1" ]; do
        sleep 2
    done
    # Give OverlayManagerService a brief moment to settle.
    sleep 2
}

is_overlay_enabled() {
    pkg="$1"
    cmd overlay list 2>/dev/null | grep -q "^\[x\] ${pkg}$"
}

save_original_state_once() {
    [ -f "$ORIG_FILE" ] && return 0
    mkdir -p "$STATE_DIR"
    : > "$ORIG_FILE"
    for pkg in $TARGET_OVERLAYS; do
        if is_overlay_enabled "$pkg"; then
            echo "${pkg}=1" >> "$ORIG_FILE"
        else
            echo "${pkg}=0" >> "$ORIG_FILE"
        fi
    done
}

restore_original_state() {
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
}

apply_enabled_state() {
    save_original_state_once
    for pkg in $TARGET_OVERLAYS; do
        cmd overlay enable "$pkg" >/dev/null 2>&1
    done
}

# Only wait on boot when executed automatically by service.d
if [ "${HYPERKIOSK_NOWAIT:-0}" != "1" ]; then
    wait_for_boot
fi

if [ ! -d "$MODDIR" ] || [ -f "$MODDIR/remove" ]; then
    stop_quick_settings
    restore_original_state
    rm -rf "$STATE_DIR"
    rm -f "$0"
    exit 0
fi

if [ -f "$MODDIR/disable" ]; then
    stop_quick_settings
    restore_original_state
    exit 0
fi

apply_enabled_state
exit 0
