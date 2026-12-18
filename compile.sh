#!/usr/bin/env bash
set -euo pipefail

fail() { printf '%s\n' "$*" >&2; exit 1; }

[[ $# == 1 || $# == 2 ]] || fail 'Usage: ./compile.sh KERNEL_RELEASE [KERNEL_SOURCE_DIRECTORY]'
kernel=$1
[[ "$kernel" =~ ^[0-9][A-Za-z0-9._+-]*$ ]] || fail "Invalid kernel version: $kernel"
kit=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
headers="/lib/modules/$kernel/build"
[[ -r "$headers/include/config/kernel.release" && -r "$headers/Module.symvers" ]] ||
    fail "Kernel headers and Module.symvers are required for $kernel."
[[ $(<"$headers/include/config/kernel.release") == "$kernel" ]] ||
    fail "The headers in $headers belong to a different kernel."
if (( $# == 2 )); then
    source_files="$2/sound/soc/codecs"
elif [[ "$kernel" == 7.0.0-48-generic ]]; then
    source_files="$kit/source-generic/sound/soc/codecs"
else
    fail "Specify the source directory of the package that provides $kernel."
fi

work=$(mktemp -d /tmp/rt722-build.XXXXXXXX)
trap 'rm -r -- "$work"' EXIT
codecs="$work/sound/soc/codecs"
mkdir -p "$codecs"
for file in rt722-sdca.c rt722-sdca.h rt722-sdca-sdw.c rt722-sdca-sdw.h; do
    [[ -r "$source_files/$file" ]] || fail "Missing file: $source_files/$file"
    cp -- "$source_files/$file" "$codecs/$file"
done
cp -- "$kit/Kbuild" "$codecs/"
patch_options=(--fuzz=0 -p1 -d "$work" -i "$kit/rt722-jack.patch")
if patch "${patch_options[@]}" --dry-run --force -R >/dev/null 2>&1; then
    fail 'The source files already contain this patch. Try the driver included in the kernel.'
fi
patch "${patch_options[@]}" --dry-run --batch --forward ||
    fail 'The driver has changed. Check whether the problem is already fixed or adapt the patch.'
patch "${patch_options[@]}" --batch --forward

compiler=()
if [[ -n ${CC:-} ]]; then
    compiler=("CC=$CC")
elif [[ -r "$headers/.config" ]]; then
    configured_cc=$(sed -n 's/^CONFIG_CC_VERSION_TEXT="\([^ "]*\).*/\1/p' "$headers/.config")
    if [[ -n "$configured_cc" ]] && command -v "$configured_cc" >/dev/null; then
        compiler=("CC=$configured_cc")
    fi
fi
make -C "$headers" M="$codecs" "${compiler[@]}" modules

module="$codecs/snd-soc-rt722-sdca.ko"
read -r release _ <<< "$(modinfo -F vermagic "$module")"
[[ "$release" == "$kernel" ]] || fail "The module is for $release. A module for $kernel is required."
output="$kit/build/$kernel"
mkdir -p "$output"
install -m 0644 "$module" "$output/"
printf 'Module built: %s\n' "$output/snd-soc-rt722-sdca.ko"
