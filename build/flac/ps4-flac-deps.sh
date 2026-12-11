#!/usr/bin/env bash
set -euo pipefail
root=$PWD
s=${OO_PS4_TOOLCHAIN:?}
export PS4_RT="$(cat dist/compiler-runtime.txt)"
report(){ echo "$1 $2" | tee -a dist/results.txt; }
# Use upstream CMake configuration and explicitly select target Ogg.
# No host libraries may satisfy target dependencies.
build_flac(){
  command -v cmake &&
  cmake -S vendor-flac -B flac-target \
    -DCMAKE_SYSTEM_NAME=FreeBSD -DCMAKE_SYSTEM_PROCESSOR=x86_64 \
    -DCMAKE_C_COMPILER="$root/wrappers/ps4-cc" \
    -DCMAKE_CXX_COMPILER="$root/wrappers/ps4-c++" \
    -DCMAKE_EXE_LINKER_FLAGS=-lSceLibcInternal \
    -DCMAKE_FIND_ROOT_PATH="$root/prefix;$s" \
    -DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY -DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY \
    -DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY -DCMAKE_FIND_ROOT_PATH_MODE_PROGRAM=NEVER \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$root/prefix" \
    -DOGG_INCLUDE_DIR="$root/prefix/include" -DOGG_LIBRARY="$root/prefix/lib/libogg.a" \
    -DBUILD_CXXLIBS=OFF -DBUILD_PROGRAMS=OFF -DBUILD_EXAMPLES=OFF \
    -DBUILD_TESTING=OFF -DBUILD_DOCS=OFF -DINSTALL_MANPAGES=OFF \
    -DBUILD_SHARED_LIBS=OFF -DWITH_OGG=ON -DWITH_ASM=OFF &&
  cmake --build flac-target --target FLAC --parallel 4 &&
  cp flac-target/src/libFLAC/libFLAC.a prefix/lib/ &&
  mkdir -p prefix/include/FLAC &&
  cp vendor-flac/include/FLAC/*.h prefix/include/FLAC/ &&
  test -s prefix/lib/libFLAC.a
}
if build_flac >dist/flac.log 2>&1; then report 'dependency FLAC' PASS; else report 'dependency FLAC' FAIL; fi
cat >probes/flac-link.c <<'C'
#include <FLAC/stream_decoder.h>
int main(void) {
  FLAC__StreamDecoder *d = FLAC__stream_decoder_new();
  if (!d) return 1;
  FLAC__stream_decoder_delete(d);
  return 0;
}
C
if "$root/wrappers/ps4-cc" -I"$root/prefix/include" probes/flac-link.c -Wl,--start-group "$root/prefix/lib/libFLAC.a" "$root/prefix/lib/libogg.a" -lSceLibcInternal -Wl,--end-group -o objects/flac-link.elf >dist/flac-link.log 2>&1 && readelf -h objects/flac-link.elf >>dist/flac-link.log 2>&1; then report 'link FLAC' PASS; else report 'link FLAC' FAIL; fi
# END v0.0.6d
