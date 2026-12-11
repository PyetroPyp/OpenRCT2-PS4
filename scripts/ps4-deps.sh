#!/usr/bin/env bash
set -euo pipefail
s=${OO_PS4_TOOLCHAIN:?}; r=$(clang++ -print-resource-dir)
root=$PWD
mkdir -p dist objects prefix
report(){ echo "$1 $2" | tee -a dist/results.txt; }
rt=$(find "$r" -name 'libclang_rt.builtins-x86_64.a' -print -quit)
if [[ -z "$rt" ]] && command -v gcc >/dev/null; then rt=$(gcc -print-libgcc-file-name); fi
if [[ -n "$rt" && -f "$rt" ]]; then
  printf '%s\n' "$rt" > dist/compiler-runtime.txt
  extra=("$rt")
else extra=(); fi
flags=(-cc1 -triple x86_64-pc-freebsd-elf -munwind-tables -I/w/compat -I"$s/include" -I"$s/include/c++/v1" -I/w/engine/src -I/w/engine/src/thirdparty -I/w/icu/source/common -internal-isystem "$r/include" -fuse-init-array -emit-obj -std=c++20 -fno-char8_t -D_GNU_SOURCE -DOPENRCT2_PS4 -DU_STATIC_IMPLEMENTATION -fexceptions -fcxx-exceptions)
if [[ $1 == core ]]; then
  for n in Guard String UTF8 StringBuilder Console Diagnostics; do
    if clang++ "${flags[@]}" -o "objects/$n.o" "engine/src/openrct2/core/$n.cpp" >"dist/engine-$n.log" 2>&1; then report "engine $n" PASS; else report "engine $n" FAIL; fi
  done
  if clang++ "${flags[@]}" -o objects/filesystem.o probes/filesystem.cpp >dist/filesystem.log 2>&1 && ld.lld -m elf_x86_64 -pie --script "$s/link.x" --eh-frame-hdr -L"$s/lib" objects/filesystem.o -lc -lkernel -lc++ "$s/lib/crt1.o" "${extra[@]}" -o objects/filesystem.elf >>dist/filesystem.log 2>&1; then report 'link filesystem' PASS; else report 'link filesystem' FAIL; fi
  exit 0
fi
export OO_PS4_TOOLCHAIN="$s" PS4_RT="$rt"
mkdir -p wrappers
cat > wrappers/ps4-cc <<'WRAP'
#!/usr/bin/env bash
set -euo pipefail
s=$OO_PS4_TOOLCHAIN
cc=clang; inc=()
if [[ $0 == *c++ ]]; then cc=clang++; inc=(-I"$s/include/c++/v1"); fi
r=$($cc -print-resource-dir)
flags=(--target=x86_64-pc-freebsd-elf -nostdinc "${inc[@]}" -I"$s/include" -isystem "$r/include" -D_GNU_SOURCE -fPIC)
for arg in "$@"; do
  case "$arg" in -c|-E|-S|-M|-MM|-fsyntax-only) exec "$cc" "${flags[@]}" "$@";; esac
done
rt=(); if [[ -n $PS4_RT ]]; then rt=("$PS4_RT"); fi
exec "$cc" "${flags[@]}" -fuse-ld=lld -nostdlib -pie -Wl,--eh-frame-hdr,-T,"$s/link.x" -L"$s/lib" "$@" "$s/lib/crt1.o" -Wl,--start-group -lc++ -lc -lkernel "${rt[@]}" -Wl,--end-group
WRAP
chmod +x wrappers/ps4-cc
ln -sf ps4-cc wrappers/ps4-c++
cc=$root/wrappers/ps4-cc; cxx=$root/wrappers/ps4-c++
ar=$(command -v llvm-ar || command -v ar); ranlib=$(command -v llvm-ranlib || command -v ranlib)
export CC="$cc" CXX="$cxx" AR="$ar" RANLIB="$ranlib"
# Build static zlib using CMake; no executable try-run.
if (set -e; curl -fLsS --retry 3 -o zlib.tgz https://github.com/madler/zlib/releases/download/v1.3.2/zlib-1.3.2.tar.gz && echo 'bb329a0a2cd0274d05519d61c667c062e06990d72e125ee2dfa8de64f0119d16  zlib.tgz' | sha256sum -c - && tar -xzf zlib.tgz && cmake -S zlib-1.3.2 -B zbuild -DCMAKE_SYSTEM_NAME=FreeBSD -DCMAKE_SYSTEM_PROCESSOR=x86_64 -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY -DCMAKE_C_COMPILER="$cc" -DCMAKE_AR="$ar" -DCMAKE_RANLIB="$ranlib" -DZLIB_BUILD_SHARED=OFF -DZLIB_BUILD_TESTING=OFF -DCMAKE_INSTALL_PREFIX="$root/prefix" && cmake --build zbuild -j4 && cmake --install zbuild && test -f prefix/lib/libz.a) >dist/zlib.log 2>&1; then report 'dependency zlib' PASS; else report 'dependency zlib' FAIL; fi
# ICU configure/build lives in a separate script to keep each file below 4 KB.
if bash scripts/ps4-icu.sh >dist/icu.log 2>&1; then report 'dependency ICU' PASS; else report 'dependency ICU' FAIL; fi
# END ps4-deps.sh
