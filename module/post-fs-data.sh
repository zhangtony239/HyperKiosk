#!/system/bin/sh
# Fallback tmpfs-backed overlayfs mount for KernelSU / KernelSU-Next without a metamodule.
# Using a tmpfs staging dir avoids f2fs casefolding/inlinecrypt restrictions on /data.
# If Magisk or a metamodule already mounted HyperKioskStatusBar.apk, this is a no-op.

MODDIR=${0%/*}
OVERLAY_SRC="$MODDIR/product/overlay"
OVERLAY_APK="$OVERLAY_SRC/HyperKioskStatusBar.apk"
TARGET_DIR="/product/overlay"
TARGET_APK="$TARGET_DIR/HyperKioskStatusBar.apk"
STAGE_DIR="/dev/hyperkiosk_overlay"

# Support both KernelSU-normalized (product/overlay) and unnormalized (system/product/overlay)
if [ ! -f "$OVERLAY_APK" ] && [ -f "$MODDIR/system/product/overlay/HyperKioskStatusBar.apk" ]; then
    OVERLAY_SRC="$MODDIR/system/product/overlay"
    OVERLAY_APK="$OVERLAY_SRC/HyperKioskStatusBar.apk"
fi

[ ! -f "$OVERLAY_APK" ] && exit 0
[ -f "$TARGET_APK" ] && exit 0

mkdir -p "$STAGE_DIR"
mount -t tmpfs -o mode=0755,size=1m tmpfs "$STAGE_DIR" 2>/dev/null || exit 0
cp -f "$OVERLAY_APK" "$STAGE_DIR/HyperKioskStatusBar.apk" || exit 0
chmod 0644 "$STAGE_DIR/HyperKioskStatusBar.apk" 2>/dev/null
chcon u:object_r:system_file:s0 "$STAGE_DIR" 2>/dev/null
chcon u:object_r:system_file:s0 "$STAGE_DIR/HyperKioskStatusBar.apk" 2>/dev/null

# Stack our tmpfs staging dir on top of the existing /product/overlay mount.
mount -t overlay overlay -o "ro,lowerdir=$STAGE_DIR:$TARGET_DIR" "$TARGET_DIR" 2>/dev/null
exit 0
