#!/usr/bin/env bash
set -euo pipefail
s=${OO_PS4_TOOLCHAIN:?}
root=$PWD
r=$(clang++ -print-resource-dir)
export PS4_RT="$(cat dist/compiler-runtime.txt 2>/dev/null || true)"
report(){ echo "$1 $2" | tee -a dist/results.txt; }
flags=(-cc1 -triple x86_64-pc-freebsd-elf -munwind-tables -I/w/compat -I"$s/include" -I"$s/include/c++/v1" -I/w/engine/src -I/w/engine/src/thirdparty -I/w/prefix/include -internal-isystem "$r/include" -fuse-init-array -emit-obj -std=c++20 -fno-char8_t -D_GNU_SOURCE -DOPENRCT2_PS4 -DU_STATIC_IMPLEMENTATION -DU_PLATFORM=U_PF_BSD -DU_IS_BIG_ENDIAN=0 -fexceptions -fcxx-exceptions)
for n in FileStream MemoryStream; do
  if clang++ "${flags[@]}" -o "objects/$n.o" "engine/src/openrct2/core/$n.cpp" >"dist/engine-$n.log" 2>&1; then report "engine $n" PASS; else report "engine $n" FAIL; fi
done
cat > probes/zlib-link.c <<'C'
#include <zlib.h>
#include <string.h>
int main(void) {
    const unsigned char src[] = "OpenRCT2 PS4";
    unsigned char packed[128], out[128];
    uLongf n = sizeof packed, m = sizeof out;
    if (compress(packed, &n, src, sizeof src) != Z_OK) return 1;
    if (uncompress(out, &m, packed, n) != Z_OK) return 2;
    return m != sizeof src || memcmp(out, src, m);
}
C
cat > probes/icu-common.cpp <<'CPP'
#include <unicode/ucnv.h>
#include <unicode/ustring.h>
int main() {
    UErrorCode e = U_ZERO_ERROR;
    UConverter* c = ucnv_open("UTF-8", &e);
    if (U_FAILURE(e)) return 1;
    UChar buf[32]; int32_t len = 0;
    u_strFromUTF8(buf, 32, &len, "OpenRCT2", -1, &e);
    ucnv_close(c);
    return U_FAILURE(e) || len != 8;
}
CPP
cat > probes/icu-i18n.cpp <<'CPP'
#include <unicode/ucol.h>
int main() {
    UErrorCode e = U_ZERO_ERROR;
    UCollator* c = ucol_open("pt_BR", &e);
    if (U_FAILURE(e)) return 1;
    const UChar a[] = {97, 0}, b[] = {98, 0};
    const auto order = ucol_strcoll(c, a, 1, b, 1);
    ucol_close(c);
    return order != UCOL_LESS;
}
CPP
link_probe(){
  local name=$1 compiler=$2 source=$3
  shift 3
  if "$compiler" -I"$root/prefix/include" "$source" -Wl,--start-group "$@" -Wl,--end-group -o "objects/$name.elf" >"dist/$name.log" 2>&1 && readelf -h "objects/$name.elf" >>"dist/$name.log" 2>&1; then
    report "link $name" PASS
  else
    report "link $name" FAIL
  fi
}
link_probe zlib-link "$root/wrappers/ps4-cc" probes/zlib-link.c "$root/prefix/lib/libz.a"
link_probe icu-common "$root/wrappers/ps4-c++" probes/icu-common.cpp -std=c++17 -DU_STATIC_IMPLEMENTATION -DU_PLATFORM=U_PF_BSD -DU_IS_BIG_ENDIAN=0 "$root/prefix/lib/libicuuc.a" "$root/prefix/lib/libicudata.a"
link_probe icu-i18n "$root/wrappers/ps4-c++" probes/icu-i18n.cpp -std=c++17 -DU_STATIC_IMPLEMENTATION -DU_PLATFORM=U_PF_BSD -DU_IS_BIG_ENDIAN=0 "$root/prefix/lib/libicui18n.a" "$root/prefix/lib/libicuuc.a" "$root/prefix/lib/libicudata.a"
# END v0.0.6a
