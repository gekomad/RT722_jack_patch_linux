#!/usr/bin/env bash
set -euo pipefail

fail() { printf '%s\n' "$*" >&2; exit 1; }

[[ $# == 2 ]] || fail 'Usage: sudo ./module.sh install|remove KERNEL_RELEASE'
operation=$1
kernel=$2
[[ "$kernel" =~ ^[0-9][A-Za-z0-9._+-]*$ ]] || fail "Invalid kernel version: $kernel"
(( EUID == 0 )) || fail 'Run this script with sudo.'
kit=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
name=snd_soc_rt722_sdca
destination="/lib/modules/$kernel/updates/rt722-jack/snd-soc-rt722-sdca.ko"
[[ -d "/lib/modules/$kernel/kernel" ]] || fail "The modules for $kernel are not installed."

case "$operation" in
    install)
        module="$kit/build/$kernel/snd-soc-rt722-sdca.ko"
        [[ -f "$module" ]] || fail "Build the module for $kernel first."
        [[ ! -e "$destination" && ! -L "$destination" ]] ||
            fail "A fix already exists at $destination."
        original=$(modinfo -k "$kernel" -n "$name") || fail "The kernel does not provide the $name driver as a module."
        [[ -f "$original" ]] || fail 'The driver is built into the kernel. The kernel must be rebuilt.'
        read -r release _ <<< "$(modinfo -F vermagic "$module")"
        [[ "$release" == "$kernel" && $(modinfo -F name "$module") == "$name" ]] ||
            fail 'The compiled file does not match the requested driver or kernel.'
        install -D -m 0644 -- "$module" "$destination"
        if ! depmod -a "$kernel" || [[ $(modinfo -k "$kernel" -n "$name") != "$destination" ]]; then
            unlink -- "$destination"
            depmod -a "$kernel"
            fail 'The system did not select the fix. The previous driver was restored.'
        fi
        printf 'Module selected for %s: %s\n' "$kernel" "$destination"
        ;;
    remove)
        [[ -f "$destination" && ! -L "$destination" ]] || fail "No fix found at $destination."
        backup=$(mktemp "${destination%/*}/.rt722-removal.XXXXXXXX")
        mv -- "$destination" "$backup"
        if ! depmod -a "$kernel"; then
            mv -- "$backup" "$destination"
            depmod -a "$kernel"
            fail 'Removal failed. The patched module was restored.'
        fi
        unlink -- "$backup"
        modinfo -k "$kernel" -n "$name"
        ;;
    *) fail 'Use install or remove.' ;;
esac
