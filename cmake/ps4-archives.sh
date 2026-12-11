#!/usr/bin/env bash
set -euo pipefail
root=$PWD
s=${OO_PS4_TOOLCHAIN:?}
export PS4_RT="$(cat dist/compiler-runtime.txt)"
report(){ echo "$1 $2" | tee -a dist/results.txt; }
common=(-DCMAKE_SYSTEM_NAME=FreeBSD -DCMAKE_SYSTEM_PROCESSOR=x86_64
  -DCMAKE_C_COMPILER="$root/wrappers/ps4-cc" -DCMAKE_CXX_COMPILER="$root/wrappers/ps4-c++"
  -DCMAKE_EXE_LINKER_FLAGS=-lSceLibcInternal
  "-DCMAKE_FIND_ROOT_PATH=$root/prefix;$s"
  -DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY -DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY
  -DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY -DCMAKE_FIND_ROOT_PATH_MODE_PROGRAM=NEVER
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$root/prefix"
  -DCMAKE_PREFIX_PATH="$root/prefix" -DBUILD_SHARED_LIBS=OFF -DBUILD_TESTING=OFF)
if (cmake -S vendor-xz -B xz-target "${common[@]}" -DXZ_NLS=OFF -DXZ_DOC=OFF -DXZ_TOOL_XZ=OFF -DXZ_TOOL_XZDEC=OFF -DXZ_TOOL_LZMADEC=OFF -DXZ_TOOL_LZMAINFO=OFF &&
    cmake --build xz-target --target liblzma --parallel 4 &&
    cmake --install xz-target --component liblzma_Development &&
    test -s prefix/lib/liblzma.a && test -f prefix/include/lzma.h) >dist/lzma.log 2>&1; then report 'dependency lzma' PASS; else report 'dependency lzma' FAIL; fi
# Export the already-tested static zstd archive for libzip's package lookup.
mkdir -p prefix/lib/cmake/zstd
cat >prefix/lib/cmake/zstd/zstdConfig.cmake <<'CMAKE'
get_filename_component(_prefix "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)
if(NOT TARGET zstd::libzstd_static)
  add_library(zstd::libzstd_static STATIC IMPORTED)
  set_target_properties(zstd::libzstd_static PROPERTIES IMPORTED_LOCATION "${_prefix}/lib/libzstd.a" INTERFACE_INCLUDE_DIRECTORIES "${_prefix}/include")
endif()
CMAKE
cat >prefix/lib/cmake/zstd/zstdConfigVersion.cmake <<'CMAKE'
set(PACKAGE_VERSION "1.5.7")
if(PACKAGE_FIND_VERSION VERSION_LESS_EQUAL PACKAGE_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
endif()
if(PACKAGE_FIND_VERSION VERSION_EQUAL PACKAGE_VERSION)
  set(PACKAGE_VERSION_EXACT TRUE)
endif()
CMAKE
if (cmake -S vendor-zip -B zip-target "${common[@]}" -DBUILD_TOOLS=OFF -DBUILD_REGRESS=OFF -DBUILD_OSSFUZZ=OFF -DBUILD_EXAMPLES=OFF -DBUILD_DOC=OFF -DENABLE_BZIP2=OFF -DENABLE_LZMA=ON -DENABLE_ZSTD=ON -DENABLE_COMMONCRYPTO=OFF -DENABLE_GNUTLS=OFF -DENABLE_MBEDTLS=OFF -DENABLE_OPENSSL=OFF -DENABLE_WINDOWS_CRYPTO=OFF -DZLIB_LIBRARY="$root/prefix/lib/libz.a" -DZLIB_INCLUDE_DIR="$root/prefix/include" -DLIBLZMA_LIBRARY="$root/prefix/lib/liblzma.a" -DLIBLZMA_INCLUDE_DIR="$root/prefix/include" -Dzstd_DIR="$root/prefix/lib/cmake/zstd" &&
    cmake --build zip-target --parallel 4 &&
    cmake --install zip-target &&
    test -s prefix/lib/libzip.a && test -f prefix/include/zip.h) >dist/zip.log 2>&1; then report 'dependency zip' PASS; else report 'dependency zip' FAIL; fi
cat >probes/lzma-link.c <<'C'
#include <lzma.h>
int main(void) {
  lzma_stream s = LZMA_STREAM_INIT;
  lzma_ret r = lzma_stream_decoder(&s, UINT64_MAX, 0);
  lzma_end(&s);
  return r != LZMA_OK;
}
C
cat >probes/zip-link.c <<'C'
#include <zip.h>
int main(void) {
  int err = 0;
  zip_t *z = zip_open("/app0/test.zip", ZIP_RDONLY, &err);
  if(z) zip_discard(z);
  return !(zip_compression_method_supported(ZIP_CM_LZMA, 0) &&
           zip_compression_method_supported(ZIP_CM_ZSTD, 0));
}
C
link_probe(){
  local name=$1; shift
  if "$root/wrappers/ps4-cc" -I"$root/prefix/include" "probes/$name-link.c" -Wl,--start-group "$@" -lSceLibcInternal -Wl,--end-group -o "objects/$name-link.elf" >"dist/$name-link.log" 2>&1 && readelf -h "objects/$name-link.elf" >>"dist/$name-link.log" 2>&1; then report "link $name" PASS; else report "link $name" FAIL; fi
}
link_probe lzma "$root/prefix/lib/liblzma.a"
link_probe zip "$root/prefix/lib/libzip.a" "$root/prefix/lib/liblzma.a" "$root/prefix/lib/libzstd.a" "$root/prefix/lib/libz.a"
# END v0.0.6e
