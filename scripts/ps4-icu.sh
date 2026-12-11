#!/usr/bin/env bash
set -euo pipefail
root=$PWD
mkdir -p icu-host icu-target
find "$root/icu/source/data/in" -name "*.dat" -print | tee dist/icu-data-check.txt
test -s dist/icu-data-check.txt
# ICU needs host tools to generate the target's data. Build both in the same container.
opts=(--disable-shared --enable-static --disable-tests --disable-samples --disable-extras --disable-icuio --disable-layoutex)
(
  cd icu-host
  env CC=clang CXX=clang++ AR=ar RANLIB=ranlib "$root/icu/source/configure" --with-data-packaging=static "${opts[@]}" &&
  make -j4
) >dist/icu-host.log 2>&1 || { tail -60 dist/icu-host.log; exit 1; }
# PS4 libc++ lacks these std math overloads; use Clang's equivalent builtins.
# Apply after host tools are built, so only the target compilation changes.
src="$root/icu/source/i18n/decimfmt.cpp"
grep -q 'std::isnan(input)' "$src"
grep -q 'std::signbit(input)' "$src"
sed -i 's/std::isnan(input)/__builtin_isnan(input)/g; s/std::signbit(input)/__builtin_signbit(input)/g' "$src"
(
  cd icu-target
  export CFLAGS='-O2 -DU_STATIC_IMPLEMENTATION -DU_CHARSET_IS_UTF8=1 -DU_HAVE_NL_LANGINFO_CODESET=0 -DU_PLATFORM=U_PF_BSD -DU_IS_BIG_ENDIAN=0'
  export CXXFLAGS="$CFLAGS -std=c++17"
  "$root/icu/source/configure" --host=x86_64-unknown-freebsd --build=x86_64-pc-linux-gnu --with-cross-build="$root/icu-host" --prefix="$root/prefix" --with-data-packaging=static --disable-tools "${opts[@]}" &&
  make -j4 &&
  make install
) >dist/icu-target.log 2>&1 || { tail -60 dist/icu-target.log; exit 1; }
for lib in icuuc icudata icui18n; do test -f "prefix/lib/lib$lib.a"; done
# END ps4-icu.sh v0.0.5c
