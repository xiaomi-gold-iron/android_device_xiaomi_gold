#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TOP_DIR="${ANDROID_BUILD_TOP:-$(cd "$DT_DIR/../../.." && pwd)}"

KERNEL_SRC="${GILT_KERNEL_SRC:-$TOP_DIR/kernel/xiaomi/gold}"
KERNEL_OUT="${GILT_KERNEL_OUT:-$TOP_DIR/out/target/product/gold/obj/GILT_KERNEL_OBJ}"
DIST_DIR="${GILT_KERNEL_DIST:-$TOP_DIR/device/xiaomi/gold-kernel}"

if [ ! -f "$KERNEL_SRC/arch/arm64/configs/gilt_defconfig" ]; then
  echo "ERROR: Gilt kernel source not found at $KERNEL_SRC" >&2
  echo "Clone https://github.com/xiaomi-gold-iron/gilt_kernel_xiaomi_gold (branch a16-6.12) there or set GILT_KERNEL_SRC." >&2
  exit 1
fi

for cmd in clang ld.lld llvm-strip rustc bindgen pahole dtc mkdtboimg mkbootimg; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "ERROR: Missing required host tool in PATH: $cmd" >&2
    exit 1
  fi
done

JOBS="${GILT_JOBS:-$(nproc)}"
PAHOLE_BIN="${PAHOLE_BIN:-$(command -v pahole)}"

MAKE_ARGS=(
  -C "$KERNEL_SRC"
  O="$KERNEL_OUT"
  ARCH=arm64
  LLVM=1
  LLVM_IAS=1
  CC="clang"
  HOSTCC=clang
  CROSS_COMPILE=aarch64-linux-gnu-
  LOCALVERSION=""
  KBUILD_GENDWARFKSYMS_STABLE=1
  KCFLAGS=-D__ANDROID_COMMON_KERNEL__
  PAHOLE="$PAHOLE_BIN"
)

rm -rf "$DIST_DIR"
mkdir -p "$KERNEL_OUT" "$DIST_DIR"

cp "$KERNEL_SRC/arch/arm64/configs/gilt_defconfig" "$KERNEL_OUT/.config"
make "${MAKE_ARGS[@]}" olddefconfig
make "${MAKE_ARGS[@]}" rustavailable
make "${MAKE_ARGS[@]}" prepare
make -j"$JOBS" "${MAKE_ARGS[@]}" Image.gz modules

cp "$KERNEL_OUT/arch/arm64/boot/Image.gz" "$DIST_DIR/Image.gz"
cp "$KERNEL_OUT/modules.order" "$DIST_DIR/modules.order" 2>/dev/null || true
: > "$DIST_DIR/system_dlkm.modules.load"

D="$KERNEL_SRC/arch/arm64/boot/dts/mediatek"
DI="$KERNEL_SRC/scripts/dtc/include-prefixes $D/mtk $KERNEL_SRC/include/mtk $KERNEL_SRC/include $KERNEL_SRC/arch/arm64/boot/dts $D"
DTB_OUT="$KERNEL_OUT/gilt_dtb"
mkdir -p "$DTB_OUT"

build_dt() {
  local src="$1" out="$2" img="$3"
  clang -E -nostdinc $(printf -- '-I%s ' $DI) -undef -D__DTS__ -x assembler-with-cpp -o "$DTB_OUT/$src.tmp" "$D/$src"
  "$KERNEL_OUT/scripts/dtc/dtc" -q -O dtb -o "$DTB_OUT/$out" -b 0 $(printf -- '-i%s ' "$D" $DI) -@ "$DTB_OUT/$src.tmp"
  mkdtboimg create "$DTB_OUT/$img" --page_size=2048 "$DTB_OUT/$out"
}

build_dt mt6833.dts mt6833.dtb gold.dtb
build_dt gold.dtso gold.dtbo dtbo.img
cp "$DTB_OUT/gold.dtb" "$DIST_DIR/mt6833.dtb"
cp "$DTB_OUT/dtbo.img" "$DIST_DIR/dtbo.img"

for c in mgk_64_k66.config mt6833_overlay.config gold.config; do
  (cd "$KERNEL_OUT" && ARCH=arm64 SRCARCH=arm64 \
    "$KERNEL_SRC/scripts/kconfig/merge_config.sh" -m -O "$KERNEL_OUT" "$KERNEL_OUT/.config" "$KERNEL_SRC/kernel/configs/$c")
  make "${MAKE_ARGS[@]}" olddefconfig
done
make "${MAKE_ARGS[@]}" modules_prepare
make -j"$JOBS" "${MAKE_ARGS[@]}" SKIP_BTF_MODULES=1 CONFIG_MODULE_SCMVERSION= modules

HDR_TMP="$KERNEL_OUT/uapi_hdrs"
rm -rf "$HDR_TMP"
mkdir -p "$HDR_TMP"
make "${MAKE_ARGS[@]}" INSTALL_HDR_PATH="$HDR_TMP" headers_install
tar -czf "$DIST_DIR/kernel-uapi-headers.tar.gz" -C "$HDR_TMP" include
rm -rf "$HDR_TMP"

find -H "$KERNEL_OUT" -name '*.ko' -print0 | while IFS= read -r -d '' ko; do
  llvm-strip --strip-debug -o "$DIST_DIR/$(basename "$ko")" "$ko"
done
if [ -f "$DIST_DIR/timer-mediatek-mtk.ko" ] && [ ! -f "$DIST_DIR/timer-mediatek.ko" ]; then
  cp "$DIST_DIR/timer-mediatek-mtk.ko" "$DIST_DIR/timer-mediatek.ko"
fi

mkbootimg --header_version 4 --pagesize 4096 --kernel "$DIST_DIR/Image.gz" --output "$DIST_DIR/boot.img"

echo "Staged Gilt 6.12 kernel, DTB, DTBO, UAPI headers, and $(ls "$DIST_DIR"/*.ko | wc -l) modules into $DIST_DIR"
