#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/immortalwrt}"
IMMORTALWRT_REPO="${IMMORTALWRT_REPO:-https://github.com/immortalwrt/immortalwrt.git}"
IMMORTALWRT_BRANCH="${IMMORTALWRT_BRANCH:-openwrt-25.12}"
QMODEM_REPO="${QMODEM_REPO:-https://github.com/FUjr/QModem.git}"
QMODEM_REF="${QMODEM_REF:-main}"
VARIANT="${VARIANT:-lite}"

echo "==> Preparing ImmortalWrt ($IMMORTALWRT_BRANCH) + QModem ($QMODEM_REF) in $WORK_DIR"

if [ -d "$WORK_DIR/.git" ]; then
  git -C "$WORK_DIR" fetch origin "$IMMORTALWRT_BRANCH" --depth=1
  git -C "$WORK_DIR" checkout -B "$IMMORTALWRT_BRANCH" FETCH_HEAD
  git -C "$WORK_DIR" reset --hard FETCH_HEAD
  git -C "$WORK_DIR" clean -fd -e .ccache
elif [ -d "$WORK_DIR" ] && [ -n "$(ls -A "$WORK_DIR" 2>/dev/null)" ]; then
  # Directory already exists with pre-populated cache (e.g. .ccache); checkout in place.
  git -C "$WORK_DIR" init
  git -C "$WORK_DIR" remote add origin "$IMMORTALWRT_REPO"
  git -C "$WORK_DIR" fetch origin "$IMMORTALWRT_BRANCH" --depth=1
  git -C "$WORK_DIR" checkout -B "$IMMORTALWRT_BRANCH" FETCH_HEAD
else
  mkdir -p "$(dirname "$WORK_DIR")"
  git clone --depth=1 --single-branch --branch "$IMMORTALWRT_BRANCH" "$IMMORTALWRT_REPO" "$WORK_DIR"
fi

cd "$WORK_DIR"

# On GitHub Actions runners (outside China), drop China mirrors to avoid download stalls.
if [ "${GITHUB_ACTIONS:-false}" = "true" ] && [ -f scripts/projectsmirrors.json ]; then
  jq 'walk(if type == "array" then map(select(test("cn|china|tuna|ustc|aliyun|tencent|bfsu|nju"; "i") | not)) else . end)' \
    scripts/projectsmirrors.json > scripts/projectsmirrors.json.tmp \
    && mv scripts/projectsmirrors.json.tmp scripts/projectsmirrors.json
fi

# Configure feeds: official defaults + FUjr/QModem only.
cp feeds.conf.default feeds.conf
printf '\nsrc-git qmodem %s;%s\n' "$QMODEM_REPO" "$QMODEM_REF" >> feeds.conf

./scripts/feeds update -a
./scripts/feeds install -a
./scripts/feeds install -a -f -p qmodem

# Install latest upstream LuCI themes cleanly under package/custom-themes.
# Default: Argon. Extra selectable themes: Vantage, Material, Bootstrap, Footstrap.
rm -rf package/feeds/luci/luci-theme-argon package/custom-themes
mkdir -p package/custom-themes
git clone --depth=1 https://github.com/jerrykuku/luci-theme-argon.git package/custom-themes/luci-theme-argon
git clone --depth=1 https://github.com/anothaDev/luci-theme-vantage.git package/custom-themes/vantage
# Extra official LuCI themes (pinned to the 25.12 branch so they build against this tree).
for theme in material bootstrap footstrap; do
  git clone --depth=1 --branch openwrt-25.12 --single-branch \
    "https://github.com/immortalwrt/luci.git" "package/custom-themes/luci-src-${theme}" >/dev/null 2>&1 || \
  git clone --depth=1 "https://github.com/immortalwrt/luci.git" "package/custom-themes/luci-src-${theme}"
  mkdir -p "package/custom-themes/luci-theme-${theme}"
  cp -a "package/custom-themes/luci-src-${theme}/themes/luci-theme-${theme}/." "package/custom-themes/luci-theme-${theme}/"
  rm -rf "package/custom-themes/luci-src-${theme}"
done

# OAF / OpenAppFilter (application-aware behavior management).
# Clone the three source packages directly so they do not depend on a remote apk feed.
rm -rf package/custom-packages/OpenAppFilter
git clone --depth=1 https://github.com/destan19/OpenAppFilter.git package/custom-packages/OpenAppFilter
# Move OAF packages to the top level of custom-packages so feeds/make can see them.
for p in oaf open-app-filter luci-app-oaf; do
  [ -d "package/custom-packages/OpenAppFilter/$p" ] && \
    cp -a "package/custom-packages/OpenAppFilter/$p" "package/custom-packages/$p"
done
rm -rf package/custom-packages/OpenAppFilter

# Sparse-checkout NetEase UU Game Booster packages (fw4/nftables compatible)
# without pulling the entire third-party feed.
rm -rf package/custom-packages /tmp/m28c-uu-src
git clone --depth=1 --filter=blob:none --sparse https://github.com/kiddin9/op-packages.git /tmp/m28c-uu-src
git -C /tmp/m28c-uu-src sparse-checkout set uugamebooster luci-app-uugamebooster
mkdir -p package/custom-packages
cp -a /tmp/m28c-uu-src/uugamebooster /tmp/m28c-uu-src/luci-app-uugamebooster package/custom-packages/
rm -rf /tmp/m28c-uu-src

# Safety net: disable Rust CI LLVM prebuilt download if any custom package pulls rust/host.
if [ -f feeds/packages/lang/rust/Makefile ]; then
  sed -i 's/download-ci-llvm=true/download-ci-llvm=false/g' feeds/packages/lang/rust/Makefile
fi

# Fix OpenClash 0.48.002 + Ruby 3.4 AST compatibility (vernesong/OpenClash#5354):
# Ruby 3.4 emits INTEGER nodes for integer literals instead of LIT, causing custom
# overwrite rules with numeric values (e.g. interval) to be rejected as unsafe.
OC_YAML_RB="feeds/luci/applications/luci-app-openclash/root/usr/share/openclash/YAML.rb"
if [ -f "$OC_YAML_RB" ] && grep -q 'OVERWRITE_NODES = %i\[' "$OC_YAML_RB" && ! grep -q '\bINTEGER\b' "$OC_YAML_RB"; then
  sed -i 's/LIST LIT LVAR/INTEGER LIST LIT LVAR/' "$OC_YAML_RB"
  if grep -q '\bINTEGER\b' "$OC_YAML_RB"; then
    echo "==> Patched OpenClash YAML.rb OVERWRITE_NODES with INTEGER for Ruby 3.4"
  else
    echo "WARN: Could not patch OpenClash YAML.rb OVERWRITE_NODES (layout changed upstream)" >&2
  fi
fi

# Bump Tailscale package to latest official stable release when newer and compatible
# with ImmortalWrt's bundled Go toolchain (avoids "outdated version" warnings in Admin Console).
TAILSCALE_VERSION="unknown"
TS_MAKEFILE="feeds/packages/net/tailscale/Makefile"
if [ -f "$TS_MAKEFILE" ]; then
  CUR_TS_VER="$(awk -F':=' '/^PKG_VERSION:=/ && !found {print $2; found=1}' "$TS_MAKEFILE")"
  TAILSCALE_VERSION="${CUR_TS_VER:-unknown}"
  TS_STABLE_VER="$(curl -fsSL --max-time 15 "https://pkgs.tailscale.com/stable/?mode=json" 2>/dev/null | jq -r '.Version // empty' || true)"
  if [ -n "$TS_STABLE_VER" ] && [ -n "$CUR_TS_VER" ] && [ "$TS_STABLE_VER" != "$CUR_TS_VER" ] \
    && [ "$(printf '%s\n%s\n' "$CUR_TS_VER" "$TS_STABLE_VER" | sort -V | tail -n1)" = "$TS_STABLE_VER" ]; then
    GO_DEP="$(awk -F':=' '/^PKG_BUILD_DEPENDS:=golang/ && !found {sub(/\/.*/, "", $2); print $2; found=1}' "$TS_MAKEFILE")"
    GO_MAKEFILE="feeds/packages/lang/golang/${GO_DEP:-golang}/Makefile"
    HOST_GO_VER=""
    if [ -f "$GO_MAKEFILE" ]; then
      GO_MM="$(awk -F':=' '/^GO_VERSION_MAJOR_MINOR:=/ && !found {print $2; found=1}' "$GO_MAKEFILE")"
      GO_PATCH="$(awk -F':=' '/^GO_VERSION_PATCH:=/ && !found {print $2; found=1}' "$GO_MAKEFILE")"
      [ -n "$GO_MM" ] && HOST_GO_VER="${GO_MM}.${GO_PATCH:-0}"
    fi
    TS_GOMOD="$(curl -fsSL --max-time 15 "https://raw.githubusercontent.com/tailscale/tailscale/v${TS_STABLE_VER}/go.mod" 2>/dev/null || true)"
    REQ_GO_VER="$(printf '%s\n' "$TS_GOMOD" | awk '/^go [0-9]/ && !found {print $2; found=1}')"
    if [ -n "$HOST_GO_VER" ] && [ -n "$REQ_GO_VER" ] \
      && [ "$(printf '%s\n%s\n' "$REQ_GO_VER" "$HOST_GO_VER" | sort -V | tail -n1)" = "$HOST_GO_VER" ]; then
      echo "==> Bumping Tailscale ${CUR_TS_VER} -> ${TS_STABLE_VER} (requires Go ${REQ_GO_VER}, host has Go ${HOST_GO_VER})"
      TS_TMP="/tmp/tailscale-${TS_STABLE_VER}.tar.gz"
      if curl -fsSL --max-time 60 "https://codeload.github.com/tailscale/tailscale/tar.gz/v${TS_STABLE_VER}?" -o "$TS_TMP"; then
        TS_HASH="$(sha256sum "$TS_TMP" | awk '{print $1}')"
        rm -f "$TS_TMP"
        if [ "${#TS_HASH}" -eq 64 ]; then
          sed -i "s/^PKG_VERSION:=.*/PKG_VERSION:=${TS_STABLE_VER}/" "$TS_MAKEFILE"
          sed -i "s/^PKG_HASH:=.*/PKG_HASH:=${TS_HASH}/" "$TS_MAKEFILE"
          TAILSCALE_VERSION="$TS_STABLE_VER"
          echo "==> Updated Tailscale Makefile to v${TS_STABLE_VER} (sha256: ${TS_HASH})"
        fi
      else
        rm -f "$TS_TMP"
        echo "WARN: Failed to fetch Tailscale v${TS_STABLE_VER} tarball; keeping feed version ${CUR_TS_VER}" >&2
      fi
    else
      echo "==> Keeping feed Tailscale ${CUR_TS_VER} (v${TS_STABLE_VER} requires Go ${REQ_GO_VER:-unknown}, host has ${HOST_GO_VER:-unknown})"
    fi
  fi
fi

# Sync clean overlay files/ into build tree.
rm -rf files
cp -a "$ROOT_DIR/files" ./files
chmod 0755 files/etc/uci-defaults/* files/etc/hotplug.d/iface/* files/etc/hotplug.d/usb/* 2>/dev/null || true

# For full variant, pre-bundle latest stable MetaCubeX/mihomo ARM64 core for OpenClash.
MIHOMO_VERSION="none"
if [ "$VARIANT" = "full" ]; then
  if [ -n "${MIHOMO_VERSION_OVERRIDE:-}" ]; then
    MIHOMO_VERSION="$MIHOMO_VERSION_OVERRIDE"
  else
    MIHOMO_TAGS="$(git ls-remote --tags --sort=-v:refname https://github.com/MetaCubeX/mihomo.git 'v*')"
    MIHOMO_VERSION="$(printf '%s\n' "$MIHOMO_TAGS" | awk -F/ '!/\^\{\}/ && !/alpha|beta|rc/ && !found {print $NF; found=1}')"
  fi
  if [ -z "$MIHOMO_VERSION" ]; then
    echo "ERROR: Failed to resolve latest MetaCubeX/mihomo release tag" >&2
    exit 1
  fi
  echo "==> Downloading OpenClash Mihomo core (${MIHOMO_VERSION}, linux-arm64)"
  mkdir -p files/etc/openclash/core
  curl -fsSL "https://github.com/MetaCubeX/mihomo/releases/download/${MIHOMO_VERSION}/mihomo-linux-arm64-${MIHOMO_VERSION}.gz" \
    | gzip -dc > files/etc/openclash/core/clash_meta
  chmod 0755 files/etc/openclash/core/clash_meta
  MIHOMO_FILE_DESC="$(file files/etc/openclash/core/clash_meta)"
  case "$MIHOMO_FILE_DESC" in
    *"ARM aarch64"*)
      echo "==> Verified OpenClash Mihomo core: $MIHOMO_FILE_DESC"
      ;;
    *)
      echo "ERROR: Downloaded clash_meta is not an ARM64 ELF binary: $MIHOMO_FILE_DESC" >&2
      exit 1
      ;;
  esac
fi

# Record reproducible build provenance inside the image.
REPO_HASH="$(git -C "$ROOT_DIR" rev-parse --short HEAD 2>/dev/null || echo unknown)"
IMM_HASH="$(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
QMODEM_HASH="$(git -C feeds/qmodem rev-parse --short HEAD 2>/dev/null || echo unknown)"
ARGON_HASH="$(git -C package/custom-themes/luci-theme-argon rev-parse --short HEAD 2>/dev/null || echo unknown)"
VANTAGE_HASH="$(git -C package/custom-themes/vantage rev-parse --short HEAD 2>/dev/null || echo unknown)"
BUILD_DATE="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"

cat > files/etc/m28c-build-info <<EOF
BUILD_VARIANT='${VARIANT}'
BUILD_DATE='${BUILD_DATE}'
BUILDER_COMMIT='${REPO_HASH}'
IMMORTALWRT_BRANCH='${IMMORTALWRT_BRANCH}'
IMMORTALWRT_COMMIT='${IMM_HASH}'
QMODEM_REF='${QMODEM_REF}'
QMODEM_COMMIT='${QMODEM_HASH}'
THEME_ARGON_COMMIT='${ARGON_HASH}'
THEME_VANTAGE_COMMIT='${VANTAGE_HASH}'
TAILSCALE_VERSION='${TAILSCALE_VERSION}'
MIHOMO_VERSION='${MIHOMO_VERSION}'
EOF

echo "==> Prepare complete: ImmortalWrt=${IMM_HASH}, QModem=${QMODEM_HASH}"
