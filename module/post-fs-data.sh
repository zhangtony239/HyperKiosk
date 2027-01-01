#!/system/bin/sh
# Fallback tmpfs-backed overlayfs mount for KernelSU / KernelSU-Next without a metamodule.
# Using a tmpfs staging dir avoids f2fs casefolding/inlinecrypt restrictions on /data.
# Copies any module overlay APK not already visible under /product/overlay.

MODDIR=${0%/*}
OVERLAY_SRC="$MODDIR/product/overlay"
TARGET_DIR="/product/overlay"
STAGE_DIR="/dev/hyperkiosk_overlay"

# Support both KernelSU-normalized (product/overlay) and unnormalized (system/product/overlay)
if [ ! -d "$OVERLAY_SRC" ] && [ -d "$MODDIR/system/product/overlay" ]; then
    OVERLAY_SRC="$MODDIR/system/product/overlay"
fi

[ ! -d "$OVERLAY_SRC" ] && exit 0

need_stage=0
for apk in "$OVERLAY_SRC"/*.apk; do
    [ -f "$apk" ] || continue
    name=${apk##*/}
    if [ ! -f "$TARGET_DIR/$name" ]; then
        need_stage=1
        break
    fi
done
[ "$need_stage" = "0" ] && exit 0

mkdir -p "$STAGE_DIR"
mount -t tmpfs -o mode=0755,size=2m tmpfs "$STAGE_DIR" 2>/dev/null || exit 0

staged=0
for apk in "$OVERLAY_SRC"/*.apk; do
    [ -f "$apk" ] || continue
    name=${apk##*/}
    [ -f "$TARGET_DIR/$name" ] && continue
    if cp -f "$apk" "$STAGE_DIR/$name"; then
        chmod 0644 "$STAGE_DIR/$name" 2>/dev/null
        chcon u:object_r:system_file:s0 "$STAGE_DIR/$name" 2>/dev/null
        staged=1
    fi
done
chcon u:object_r:system_file:s0 "$STAGE_DIR" 2>/dev/null

[ "$staged" = "0" ] && exit 0

# Stack our tmpfs staging dir on top of the existing /product/overlay mount.
mount -t overlay overlay -o "ro,lowerdir=$STAGE_DIR:$TARGET_DIR" "$TARGET_DIR" 2>/dev/null
exit 0
