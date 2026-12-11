#!/usr/bin/env bash
set -euo pipefail
root=$PWD
s=${OO_PS4_TOOLCHAIN:?}
export PS4_RT="$(cat dist/compiler-runtime.txt)"
cc="$root/wrappers/ps4-cc"
cxx="$root/wrappers/ps4-c++"
report(){ echo "$1 $2" | tee -a dist/results.txt; }
# Build static archives only; no execution of target binaries on the host.
if (make -C vendor-zstd/lib -j4 libzstd.a CC="$cc" AR=ar CFLAGS='-O2 -fPIC -DZSTD_DISABLE_ASM' ZSTD_LEGACY_SUPPORT=0 && cp vendor-zstd/lib/libzstd.a prefix/lib/ && cp vendor-zstd/lib/zstd.h vendor-zstd/lib/zstd_errors.h vendor-zstd/lib/zdict.h prefix/include/ && test -s prefix/lib/libzstd.a) >dist/zstd.log 2>&1; then report 'dependency zstd' PASS; else report 'dependency zstd' FAIL; fi
if (make -C vendor-png -f scripts/makefile.linux -j4 libpng.a CC="$cc" AR=ar RANLIB=ranlib CPPFLAGS="-I$root/prefix/include" CFLAGS='-O2 -fPIC' && cp vendor-png/libpng.a prefix/lib/libpng.a && cp vendor-png/libpng.a prefix/lib/libpng16.a && cp vendor-png/png.h vendor-png/pngconf.h vendor-png/pnglibconf.h prefix/include/ && test -s prefix/lib/libpng.a) >dist/png.log 2>&1; then report 'dependency png' PASS; else report 'dependency png' FAIL; fi
cat > probes/zstd-link.c <<'C'
#include <zstd.h>
#include <string.h>
int main(void) {
    const char input[] = "OpenRCT2 PS4";
    char packed[128], output[128];
    size_t n = ZSTD_compress(packed, sizeof packed, input, sizeof input, 1);
    if (ZSTD_isError(n)) return 1;
    size_t m = ZSTD_decompress(output, sizeof output, packed, n);
    return ZSTD_isError(m) || m != sizeof input || memcmp(input, output, m);
}
C
cat > probes/png-link.c <<'C'
#include <png.h>
#include <string.h>
int main(void) {
    png_image image;
    memset(&image, 0, sizeof image);
    image.version = PNG_IMAGE_VERSION;
    image.width = 1; image.height = 1; image.format = PNG_FORMAT_RGBA;
    png_alloc_size_t length = 0;
    unsigned char pixel[4] = {255, 0, 0, 255};
    return !png_image_write_to_memory(&image, 0, &length, 0, pixel, 0, 0) || !length;
}
C
for name in zstd png; do
  libs=("$root/prefix/lib/lib$name.a")
  if [[ $name == png ]]; then
    libs+=("$root/prefix/lib/libz.a")
    # Inspect SDK exports and try its native C runtime rather than disabling libpng error recovery.
    {
      for lib in "$s"/lib/libc.a "$s"/lib/libSceLibcInternal.* "$s"/lib/libkernel.*; do
        [[ -f "$lib" ]] || continue
        echo "--- $lib ---"
        nm -A --defined-only "$lib" 2>/dev/null | grep -E '[[:space:]](_?setjmp|_?longjmp)
  if "$cc" -I"$root/prefix/include" "probes/$name-link.c" -Wl,--start-group "${libs[@]}" -Wl,--end-group -o "objects/$name-link.elf" >"dist/$name-link.log" 2>&1 && readelf -h "objects/$name-link.elf" >>"dist/$name-link.log" 2>&1; then report "link $name" PASS; else report "link $name" FAIL; fi
done
r=$(clang++ -print-resource-dir)
if clang++ -cc1 -triple x86_64-pc-freebsd-elf -munwind-tables -I/w/compat -I"$s/include" -I"$s/include/c++/v1" -I/w/engine/src -I/w/engine/src/thirdparty -I/w/prefix/include -internal-isystem "$r/include" -fuse-init-array -emit-obj -std=c++20 -fno-char8_t -D_GNU_SOURCE -DOPENRCT2_PS4 -fexceptions -fcxx-exceptions -o objects/Compression.o engine/src/openrct2/core/Compression.cpp >dist/engine-Compression.log 2>&1; then report 'engine Compression' PASS; else report 'engine Compression' FAIL; fi
# END v0.0.6b1
 || true
        nm -D -A --defined-only "$lib" 2>/dev/null | grep -E '[[:space:]](_?setjmp|_?longjmp)
  if "$cc" -I"$root/prefix/include" "probes/$name-link.c" -Wl,--start-group "${libs[@]}" -Wl,--end-group -o "objects/$name-link.elf" >"dist/$name-link.log" 2>&1 && readelf -h "objects/$name-link.elf" >>"dist/$name-link.log" 2>&1; then report "link $name" PASS; else report "link $name" FAIL; fi
done
r=$(clang++ -print-resource-dir)
if clang++ -cc1 -triple x86_64-pc-freebsd-elf -munwind-tables -I/w/compat -I"$s/include" -I"$s/include/c++/v1" -I/w/engine/src -I/w/engine/src/thirdparty -I/w/prefix/include -internal-isystem "$r/include" -fuse-init-array -emit-obj -std=c++20 -fno-char8_t -D_GNU_SOURCE -DOPENRCT2_PS4 -fexceptions -fcxx-exceptions -o objects/Compression.o engine/src/openrct2/core/Compression.cpp >dist/engine-Compression.log 2>&1; then report 'engine Compression' PASS; else report 'engine Compression' FAIL; fi
# END v0.0.6b
 || true
      done
    } >dist/png-runtime-symbols.log
    libs+=(-lSceLibcInternal)
  fi
  if "$cc" -I"$root/prefix/include" "probes/$name-link.c" -Wl,--start-group "${libs[@]}" -Wl,--end-group -o "objects/$name-link.elf" >"dist/$name-link.log" 2>&1 && readelf -h "objects/$name-link.elf" >>"dist/$name-link.log" 2>&1; then report "link $name" PASS; else report "link $name" FAIL; fi
done
r=$(clang++ -print-resource-dir)
if clang++ -cc1 -triple x86_64-pc-freebsd-elf -munwind-tables -I/w/compat -I"$s/include" -I"$s/include/c++/v1" -I/w/engine/src -I/w/engine/src/thirdparty -I/w/prefix/include -internal-isystem "$r/include" -fuse-init-array -emit-obj -std=c++20 -fno-char8_t -D_GNU_SOURCE -DOPENRCT2_PS4 -fexceptions -fcxx-exceptions -o objects/Compression.o engine/src/openrct2/core/Compression.cpp >dist/engine-Compression.log 2>&1; then report 'engine Compression' PASS; else report 'engine Compression' FAIL; fi
# END v0.0.6b
