#!/system/bin/sh
# HyperKiosk - HyperOS Settings Quick Switch daemon
# Trigger: Hold POWER + double-click VOLUME_DOWN
# Behavior:
#   - If foreground app is NOT com.android.settings -> launch System Settings
#   - If foreground app IS com.android.settings     -> force-stop System Settings to return

MODDIR=/data/adb/modules/hyperkiosk
STATE_DIR=/data/adb/hyperkiosk
FLAG_FILE="$STATE_DIR/quick_settings_enabled"
PID_FILE="$STATE_DIR/quick_settings.pid"
DOUBLE_CLICK_MS=600
COOLDOWN_MS=800

wait_for_boot() {
    while [ "$(getprop sys.boot_completed)" != "1" ]; do
        sleep 2
    done
    sleep 2
}

is_enabled() {
    [ -d "$MODDIR" ] || return 1
    [ -f "$MODDIR/remove" ] && return 1
    [ -f "$MODDIR/disable" ] && return 1
    [ -f "$FLAG_FILE" ] || return 1
    [ "$(cat "$FLAG_FILE" 2>/dev/null)" = "1" ] || return 1
    return 0
}

ensure_single_instance() {
    mkdir -p "$STATE_DIR"
    if [ -f "$PID_FILE" ]; then
        old_pid=$(cat "$PID_FILE" 2>/dev/null)
        if [ -n "$old_pid" ] && [ "$old_pid" != "$$" ] && kill -0 "$old_pid" 2>/dev/null; then
            exit 0
        fi
    fi
    echo "$$" > "$PID_FILE"
}

cleanup() {
    if [ -f "$PID_FILE" ] && [ "$(cat "$PID_FILE" 2>/dev/null)" = "$$" ]; then
        rm -f "$PID_FILE"
    fi
    exit 0
}

parse_timestamp_ms() {
    # Input: getevent -tl line, e.g. "[  12345.678901] /dev/input/event2: EV_KEY KEY_VOLUMEDOWN DOWN"
    ts="${1#\[}"
    ts="${ts%%\]*}"
    # Trim leading spaces
    ts="${ts#"${ts%%[![:space:]]*}"}"
    sec="${ts%%.*}"
    frac="${ts#*.}"
    case "$sec" in
        ''|*[!0-9]*) echo ""; return 1 ;;
    esac
    case "$frac" in
        ''|*[!0-9]*) frac="000" ;;
    esac
    # Keep first 3 fractional digits as milliseconds (avoid octal parsing in mksh/ash)
    frac="${frac}000"
    ms=$(printf '%.3s' "$frac")
    ms="${ms#0}"
    ms="${ms#0}"
    [ -z "$ms" ] && ms=0
    echo $((sec * 1000 + ms))
}

toggle_settings() {
    fg=$(dumpsys activity activities 2>/dev/null | grep -m 1 -E "topResumedActivity=|mResumedActivity:|ResumedActivity:")
    if [ -z "$fg" ]; then
        fg=$(dumpsys window 2>/dev/null | grep -m 1 -E "mCurrentFocus=|mFocusedApp=")
    fi

    case "$fg" in
        *com.android.settings/*|*com.android.settings\}*)
            am force-stop com.android.settings >/dev/null 2>&1
            ;;
        *)
            am start -a android.settings.SETTINGS >/dev/null 2>&1
            ;;
    esac
}

trap cleanup EXIT INT TERM

if [ "${HYPERKIOSK_NOWAIT:-0}" != "1" ]; then
    wait_for_boot
fi

if ! is_enabled; then
    exit 0
fi

ensure_single_instance

power_down=0
last_voldown_ms=0
last_trigger_ms=0

# Re-open getevent if it ever exits unexpectedly while the module remains enabled.
while is_enabled; do
    getevent -tl 2>/dev/null | while IFS= read -r line; do
        case "$line" in
            *KEY_POWER*DOWN*)
                power_down=1
                ;;
            *KEY_POWER*UP*)
                power_down=0
                last_voldown_ms=0
                ;;
            *KEY_VOLUMEDOWN*DOWN*)
                if [ "$power_down" = "1" ]; then
                    now_ms=$(parse_timestamp_ms "$line")
                    [ -z "$now_ms" ] && continue

                    if [ "$last_trigger_ms" -gt 0 ] && [ $((now_ms - last_trigger_ms)) -lt "$COOLDOWN_MS" ]; then
                        last_voldown_ms=0
                        continue
                    fi

                    if [ "$last_voldown_ms" -gt 0 ]; then
                        diff=$((now_ms - last_voldown_ms))
                        if [ "$diff" -ge 0 ] && [ "$diff" -le "$DOUBLE_CLICK_MS" ]; then
                            last_voldown_ms=0
                            last_trigger_ms="$now_ms"
                            if ! is_enabled; then
                                exit 0
                            fi
                            toggle_settings &
                            continue
                        fi
                    fi
                    last_voldown_ms="$now_ms"
                fi
                ;;
        esac
    done
    sleep 2
done

exit 0
