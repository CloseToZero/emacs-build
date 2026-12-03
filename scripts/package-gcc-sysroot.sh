#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Chen Zhexuan
# SPDX-License-Identifier: MIT
# Give a bundled MSYS2 GCC its own installation root, regardless of the ZIP's name on disk.
set -euo pipefail

archive=$(realpath "$1")
entries=$(unzip -Z1 "$archive")
# Slim and compiler-free packages must not acquire a partial toolchain.
grep -Fxq 'bin/gcc.exe' <<< "$entries" || exit 0
grep -Eq '^lib/gcc/[^/]+/[^/]+/cc1\.exe$' <<< "$entries" || exit 0

cc="${MINGW_PREFIX:?Run from the matching MSYS2 environment}/bin/gcc.exe"
sysroot=$("$cc" -print-sysroot)
# Older GCCs have no sysroot. Do not alter a toolchain targeting a different root either.
[[ ${sysroot%$'\r'} -ef "$MINGW_PREFIX" ]] || exit 0
machine=$("$cc" -dumpmachine)
specs="lib/gcc/${machine%$'\r'}/specs"
if grep -Fxq "$specs" <<< "$entries"; then
    echo "Refusing to replace existing GCC target specs: $specs" >&2
    exit 1
fi

stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
cd "$stage"
mkdir -p "${specs%/*}"
# GCC itself sets GCC_EXEC_PREFIX to the relocated lib/gcc/ directory. Its getenv spec
# function quotes the path, including spaces. Preserve version specs and an explicit --sysroot.
cat > "$specs" <<'EOF'
*self_spec:
+ %{!-sysroot=*:--sysroot=%:getenv(GCC_EXEC_PREFIX ../..)}

EOF
zip -q "$archive" "$specs"
