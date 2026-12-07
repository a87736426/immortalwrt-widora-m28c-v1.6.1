#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/immortalwrt}"
VARIANT="${VARIANT:-lite}"
OUT_DIR="${OUT_DIR:-$ROOT_DIR/release_assets/$VARIANT}"
DATE_STAMP="${DATE_STAMP:-$(date -u '+%Y%m%d')}"

TARGET_DIR="$WORK_DIR/bin/targets/rockchip/armv8"
IMG_GZ="$TARGET_DIR/immortalwrt-rockchip-armv8-widora_mangopi-m28c-squashfs-sysupgrade.img.gz"
MANIFEST="$TARGET_DIR/immortalwrt-rockchip-armv8-widora_mangopi-m28c.manifest"

echo "==> Verifying artifacts for variant: $VARIANT"

for f in "$IMG_GZ" "$MANIFEST"; do
  if [ ! -s "$f" ]; then
    echo "VERIFY FAIL: Missing or empty artifact: $f" >&2
    exit 1
  fi
done

# 1. Verify manifest guardrails
check_manifest_has() {
  local pkg="$1"
  if ! grep -Eq "^${pkg} - " "$MANIFEST"; then
    echo "VERIFY FAIL: Required package '${pkg}' missing from manifest" >&2
    exit 1
  fi
}

check_manifest_lacks() {
  local pkg="$1"
  if grep -Eq "^${pkg} - " "$MANIFEST"; then
    echo "VERIFY FAIL: Forbidden package '${pkg}' found in manifest" >&2
    exit 1
  fi
}

check_manifest_has "qmodem"
check_manifest_has "kmod-qmi_wwan_q"
check_manifest_has "kmod-aic8800-sdio"
check_manifest_has "aic8800-sdio-firmware"
check_manifest_has "kmod-tcp-bbr"
check_manifest_lacks "wwan"
check_manifest_lacks "uqmi"
check_manifest_lacks "luci-proto-qmi"

if [ "$VARIANT" = "full" ]; then
  check_manifest_has "luci-app-openclash"
  check_manifest_has "uugamebooster"
  check_manifest_has "luci-app-uugamebooster"
fi

# 2. Verify gzip payload integrity and inspect SquashFS contents
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

RAW_IMG="$TMP_DIR/firmware.img"
GZIP_ERR="$TMP_DIR/gzip.err"
set +e
gzip -dc "$IMG_GZ" > "$RAW_IMG" 2> "$GZIP_ERR"
GZIP_RC=$?
set -e

# OpenWrt sysupgrade images append JSON metadata after the gzip stream, so gzip
# exits 2 with "trailing garbage ignored" — that is expected; any other error fails.
if [ "$GZIP_RC" -ne 0 ] && [ "$GZIP_RC" -ne 2 ]; then
  echo "VERIFY FAIL: gzip decompression failed (rc=$GZIP_RC):" >&2
  cat "$GZIP_ERR" >&2
  exit 1
fi
if [ "$GZIP_RC" -eq 2 ] && ! grep -qi "trailing garbage" "$GZIP_ERR"; then
  echo "VERIFY FAIL: unexpected gzip warning/error:" >&2
  cat "$GZIP_ERR" >&2
  exit 1
fi

# Verify MBR partition layout (64 MiB boot partition) and locate SquashFS superblock ("hsqs")
SQFS_OFFSET="$(python3 - "$RAW_IMG" <<'PY'
import struct, sys

path = sys.argv[1]
with open(path, "rb") as f:
    mbr = f.read(512)
    if len(mbr) < 512 or mbr[510:512] != b"\x55\xaa":
        print("ERROR: Invalid MBR signature", file=sys.stderr)
        sys.exit(1)
    # MBR partition entries start at offset 446 (16 bytes each)
    p1_lba, p1_sectors = struct.unpack("<II", mbr[446 + 8 : 446 + 16])
    p2_lba, p2_sectors = struct.unpack("<II", mbr[462 + 8 : 462 + 16])
    p1_mib = (p1_sectors * 512) // (1024 * 1024)
    if p1_mib != 64:
        print(f"ERROR: Expected 64 MiB boot partition, got {p1_mib} MiB (sectors={p1_sectors})", file=sys.stderr)
        sys.exit(1)
    p2_offset = p2_lba * 512
    f.seek(p2_offset)
    if f.read(4) != b"hsqs":
        print(f"ERROR: Partition 2 at offset {p2_offset} does not start with SquashFS magic (hsqs)", file=sys.stderr)
        sys.exit(1)
    print(p2_offset)
PY
)" || SQFS_OFFSET=""

if [ -z "$SQFS_OFFSET" ]; then
  echo "VERIFY FAIL: Invalid MBR layout or SquashFS superblock (hsqs) not found at partition 2" >&2
  exit 1
fi
echo "==> Verified 64 MiB boot partition and SquashFS at byte offset: $SQFS_OFFSET"

SQFS_LIST="$TMP_DIR/sqfs.list"
unsquashfs -o "$SQFS_OFFSET" -l "$RAW_IMG" > "$SQFS_LIST"

check_sqfs_has() {
  local pattern="$1"
  if ! grep -Eq "$pattern" "$SQFS_LIST"; then
    echo "VERIFY FAIL: Expected file matching '${pattern}' not found inside SquashFS" >&2
    exit 1
  fi
}

check_sqfs_has 'lib/modules/.+/qmi_wwan_q\.ko$'
check_sqfs_has 'lib/modules/.+/aic8800_fdrv\.ko$'
check_sqfs_has 'lib/firmware/aic8800'
check_sqfs_has 'etc/board\.d/99-m28c$'
check_sqfs_has 'etc/uci-defaults/99-m28c-defaults$'
check_sqfs_has 'etc/uci-defaults/zz-m28c-sysupgrade$'
check_sqfs_has 'lib/upgrade/keep\.d/tailscale$'
check_sqfs_has 'etc/sysctl\.d/99-m28c-wwan0\.conf$'
check_sqfs_has 'etc/hotplug\.d/usb/20-m28c-usb-wakeup$'
check_sqfs_has 'etc/m28c-build-info$'

if [ "$VARIANT" = "full" ]; then
  check_sqfs_has 'usr/bin/uugamebooster$'
  check_sqfs_has 'etc/openclash/core/clash_meta$'
  check_sqfs_has 'usr/lib/lua/luci/controller/openclash\.lua$'
  check_sqfs_has 'usr/share/rpcd/acl\.d/luci-app-openclash\.json$'
  check_sqfs_has 'usr/share/openclash/YAML\.rb$'
fi

echo "==> SquashFS content inspection PASSED ($(wc -l < "$SQFS_LIST") entries, $(wc -l < "$MANIFEST") packages)"

# 3. Stage clean release assets with deterministic naming & SHA256
mkdir -p "$OUT_DIR"
PREFIX="immortalwrt-m28c-${VARIANT}-${DATE_STAMP}"

cp "$IMG_GZ" "$OUT_DIR/${PREFIX}-squashfs-sysupgrade.img.gz"
cp "$MANIFEST" "$OUT_DIR/${PREFIX}.manifest"
cp "$TARGET_DIR/version.buildinfo" "$OUT_DIR/${PREFIX}.version.buildinfo" 2>/dev/null || true
cp "$TARGET_DIR/feeds.buildinfo" "$OUT_DIR/${PREFIX}.feeds.buildinfo" 2>/dev/null || true
cp "$WORK_DIR/files/etc/m28c-build-info" "$OUT_DIR/${PREFIX}.build-info"
(cd "$WORK_DIR" && git log -n 20 --oneline) > "$OUT_DIR/${PREFIX}.immortalwrt-git.log"

(
  cd "$OUT_DIR"
  sha256sum "${PREFIX}-squashfs-sysupgrade.img.gz" "${PREFIX}.manifest" > "${PREFIX}.sha256"
)

echo "==> Staged verified release assets in $OUT_DIR:"
ls -lh "$OUT_DIR"
