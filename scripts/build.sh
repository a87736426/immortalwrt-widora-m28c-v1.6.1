#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/immortalwrt}"
VARIANT="${VARIANT:-lite}"
EXTRA_PACKAGES="${EXTRA_PACKAGES:-}"
DRY_RUN="${DRY_RUN:-false}"
ENABLE_CCACHE="${ENABLE_CCACHE:-false}"
OUT_DIR="${OUT_DIR:-$ROOT_DIR/release_assets/$VARIANT}"

case "$VARIANT" in
  lite|full) ;;
  *)
    echo "ERROR: Unsupported VARIANT='$VARIANT' (expected: lite or full)" >&2
    exit 1
    ;;
esac

cd "$WORK_DIR"

echo "==> Generating .config for variant: $VARIANT"
rm -f .config .config.old

# Assemble layered config fragments
cat "$ROOT_DIR/configs/base.config" > .config
printf '\n' >> .config
cat "$ROOT_DIR/configs/lite.config" >> .config
if [ "$VARIANT" = "full" ]; then
  printf '\n' >> .config
  cat "$ROOT_DIR/configs/full.config" >> .config
fi
if [ -f "$ROOT_DIR/configs/local.config" ]; then
  echo "==> Applying local override: configs/local.config"
  printf '\n' >> .config
  cat "$ROOT_DIR/configs/local.config" >> .config
fi

# Optional extra package toggles from workflow_dispatch or environment.
# Accepts newline/space-separated items:
#   pkg-name            -> CONFIG_PACKAGE_pkg-name=y
#   -pkg-name           -> # CONFIG_PACKAGE_pkg-name is not set
#   CONFIG_FOO=y / #... -> passed through verbatim
if [ -n "$EXTRA_PACKAGES" ]; then
  echo "==> Applying EXTRA_PACKAGES"
  printf '\n# --- User Extra Packages ---\n' >> .config
  while IFS= read -r raw_line; do
    line="$(echo "$raw_line" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    [ -z "$line" ] && continue
    case "$line" in
      CONFIG_*|\#\ CONFIG_*)
        echo "$line" >> .config
        ;;
      -*)
        pkg="${line#-}"
        echo "# CONFIG_PACKAGE_${pkg} is not set" >> .config
        ;;
      *)
        for token in $line; do
          case "$token" in
            -*) echo "# CONFIG_PACKAGE_${token#-} is not set" >> .config ;;
            *)  echo "CONFIG_PACKAGE_${token}=y" >> .config ;;
          esac
        done
        ;;
    esac
  done <<< "$EXTRA_PACKAGES"
fi

if [ "$ENABLE_CCACHE" = "true" ]; then
  echo "CONFIG_DEVEL=y" >> .config
  echo "CONFIG_CCACHE=y" >> .config
fi

make defconfig

# --- Hard Guardrail Verification ---
echo "==> Verifying configuration guardrails"

require_enabled() {
  local sym="$1"
  if ! grep -Fxq "${sym}=y" .config; then
    echo "GUARDRAIL FAIL: Expected ${sym}=y in .config" >&2
    exit 1
  fi
}

require_disabled() {
  local sym="$1"
  if grep -Fxq "${sym}=y" .config; then
    echo "GUARDRAIL FAIL: Forbidden symbol ${sym}=y found in .config" >&2
    exit 1
  fi
}

require_enabled "CONFIG_TARGET_rockchip_armv8_DEVICE_widora_mangopi-m28c"
if ! grep -Fxq "CONFIG_TARGET_KERNEL_PARTSIZE=64" .config; then
  echo "GUARDRAIL FAIL: Expected CONFIG_TARGET_KERNEL_PARTSIZE=64 in .config" >&2
  exit 1
fi
require_enabled "CONFIG_PACKAGE_kmod-aic8800-sdio"
require_enabled "CONFIG_PACKAGE_aic8800-sdio-firmware"
require_enabled "CONFIG_PACKAGE_qmodem"
require_enabled "CONFIG_PACKAGE_qmodem_INCLUDE_vendor-qmi-wwan"
require_enabled "CONFIG_PACKAGE_kmod-qmi_wwan_q"
# FM350-GL AT-port polling fix (sms_tool_q; at_tool=1 is set in uci-defaults)
require_enabled "CONFIG_PACKAGE_sms-tool_q"
# OAF / application-aware behavior management
require_enabled "CONFIG_PACKAGE_luci-app-oaf"
require_enabled "CONFIG_PACKAGE_appfilter"
require_enabled "CONFIG_PACKAGE_kmod-oaf"
# LuCI themes: Argon (default) + Vantage + 3 newly added
require_enabled "CONFIG_PACKAGE_luci-theme-argon"
require_enabled "CONFIG_PACKAGE_luci-theme-vantage"
require_enabled "CONFIG_PACKAGE_luci-app-vantage"
require_enabled "CONFIG_PACKAGE_luci-theme-material"
require_enabled "CONFIG_PACKAGE_luci-theme-bootstrap"
require_enabled "CONFIG_PACKAGE_luci-theme-footstrap"

if [ "$VARIANT" = "full" ]; then
  require_enabled "CONFIG_PACKAGE_luci-app-openclash"
  require_enabled "CONFIG_PACKAGE_uugamebooster"
  require_enabled "CONFIG_PACKAGE_luci-app-uugamebooster"
fi

# Never allow wwan/uqmi/luci-proto-qmi (they fight QModem for AT ports)
require_disabled "CONFIG_PACKAGE_wwan"
require_disabled "CONFIG_PACKAGE_uqmi"
require_disabled "CONFIG_PACKAGE_luci-proto-qmi"

# Never allow Ruby YJIT to drag host rustc compilation into OpenClash builds
require_disabled "CONFIG_RUBY_ENABLE_YJIT"

echo "==> All guardrails PASSED"

if [ "$DRY_RUN" = "true" ]; then
  mkdir -p "$OUT_DIR"
  cp .config "$OUT_DIR/m28c-${VARIANT}.config"
  ./scripts/diffconfig.sh > "$OUT_DIR/m28c-${VARIANT}.diffconfig"
  echo "==> DRY_RUN=true: exported resolved config to $OUT_DIR"
  exit 0
fi

# Prevent stale overlay cache on incremental rebuilds
rm -f build_dir/target-aarch64_generic_musl/linux-rockchip_armv8/root.squashfs

echo "==> Downloading source tarballs"
make download -j8
# Only purge tiny/corrupt top-level tarballs; never recurse into dl/go-mod-cache!
find dl -maxdepth 1 -type f -size -1024c -exec ls -l {} \; -exec rm -f {} \;

JOBS="$(nproc)"
echo "==> Compiling firmware with -j${JOBS}"
if ! make -j"$JOBS"; then
  echo "==> Parallel build failed; retrying single-threaded with V=s for diagnostics"
  make -j1 V=s
fi

echo "==> Build succeeded for variant: $VARIANT"
