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

# Locate SquashFS superblock ("hsqs") dynamically without hardcoding partition offset
SQFS_OFFSET="$(python3 - "$RAW_IMG" <<'PY'
import sys

path = sys.argv[1]
magic = b"hsqs"
chunk_size = 1024 * 1024
offset = 0
with open(path, "rb") as f:
    while True:
        chunk = f.read(chunk_size)
        if not chunk:
            break
        # Align checks to 4 KiB boundaries to avoid false hits inside compressed kernel data
        for pos in range(0, len(chunk), 4096):
            if chunk[pos:pos+4] == magic:
                print(offset + pos)
                sys.exit(0)
        offset += len(chunk)
sys.exit(1)
PY
)"

if [ -z "$SQFS_OFFSET" ]; then
  echo "VERIFY FAIL: Could not locate SquashFS superblock (hsqs) in raw image" >&2
  exit 1
fi
echo "==> Found SquashFS at byte offset: $SQFS_OFFSET"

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
check_sqfs_has 'etc/sysctl\.d/99-m28c-wwan0\.conf$'
check_sqfs_has 'etc/hotplug\.d/usb/20-m28c-usb-wakeup$'
check_sqfs_has 'etc/m28c-build-info$'

if [ "$VARIANT" = "full" ]; then
  check_sqfs_has 'usr/bin/uugamebooster$'
  check_sqfs_has 'etc/openclash/core/clash_meta$'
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
