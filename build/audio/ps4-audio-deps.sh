#!/usr/bin/env bash
set -euo pipefail
root=$PWD
export PS4_RT="$(cat dist/compiler-runtime.txt)"
cc="$root/wrappers/ps4-cc"
report(){ echo "$1 $2" | tee -a dist/results.txt; }
mkdir -p prefix/include/{ogg,vorbis} objects/audio
build_ogg(){
  sed -e 's/@INCLUDE_INTTYPES_H@/1/g' -e 's/@INCLUDE_STDINT_H@/1/g' -e 's/@INCLUDE_SYS_TYPES_H@/1/g' -e 's/@SIZE16@/int16_t/g' -e 's/@USIZE16@/uint16_t/g' -e 's/@SIZE32@/int32_t/g' -e 's/@USIZE32@/uint32_t/g' -e 's/@SIZE64@/int64_t/g' -e 's/@USIZE64@/uint64_t/g' vendor-ogg/include/ogg/config_types.h.in >prefix/include/ogg/config_types.h
  cp vendor-ogg/include/ogg/{ogg.h,os_types.h} prefix/include/ogg/
  for n in bitwise framing; do
    "$cc" -O2 -I"$root/prefix/include" -c "vendor-ogg/src/$n.c" -o "objects/audio/ogg-$n.o" || return 1
  done
  ar rcs prefix/lib/libogg.a objects/audio/ogg-*.o
}
if (build_ogg && test -s prefix/lib/libogg.a) >dist/ogg.log 2>&1; then report 'dependency ogg' PASS; else report 'dependency ogg' FAIL; fi
build_vorbis(){
  cp vendor-vorbis/include/vorbis/*.h prefix/include/vorbis/
  local n
  for n in mdct smallft block envelope window lsp lpc analysis synthesis psy info floor1 floor0 res0 mapping0 registry codebook sharedbook lookup bitrate vorbisfile vorbisenc; do
    "$cc" -O2 -DHAVE_ALLOCA_H -I"$root/prefix/include" -I"$root/vendor-vorbis/lib" -c "vendor-vorbis/lib/$n.c" -o "objects/audio/v-$n.o" || return 1
  done
  local objs=()
  for n in mdct smallft block envelope window lsp lpc analysis synthesis psy info floor1 floor0 res0 mapping0 registry codebook sharedbook lookup bitrate; do objs+=("objects/audio/v-$n.o"); done
  ar rcs prefix/lib/libvorbis.a "${objs[@]}" &&
  ar rcs prefix/lib/libvorbisfile.a objects/audio/v-vorbisfile.o &&
  ar rcs prefix/lib/libvorbisenc.a objects/audio/v-vorbisenc.o
}
if (build_vorbis && test -s prefix/lib/libvorbis.a && test -s prefix/lib/libvorbisfile.a && test -s prefix/lib/libvorbisenc.a) >dist/vorbis.log 2>&1; then report 'dependency vorbis' PASS; else report 'dependency vorbis' FAIL; fi
cat >probes/ogg-link.c <<'C'
#include <ogg/ogg.h>
int main(void) {
  ogg_stream_state s;
  if (ogg_stream_init(&s, 1)) return 1;
  return ogg_stream_clear(&s);
}
C
cat >probes/vorbis-link.c <<'C'
#include <vorbis/vorbisenc.h>
#include <vorbis/vorbisfile.h>
int main(void) {
  vorbis_info info;
  vorbis_info_init(&info);
  int rc = vorbis_encode_init_vbr(&info, 2, 44100, 0.3f);
  vorbis_info_clear(&info);
  if (rc) return 1;
  OggVorbis_File vf;
  if (ov_fopen("/app0/test.ogg", &vf) == 0) ov_clear(&vf);
  return 0;
}
C
link_probe(){
  local name=$1; shift
  if "$cc" -I"$root/prefix/include" "probes/$name-link.c" -Wl,--start-group "$@" -lSceLibcInternal -Wl,--end-group -o "objects/$name-link.elf" >"dist/$name-link.log" 2>&1 && readelf -h "objects/$name-link.elf" >>"dist/$name-link.log" 2>&1; then report "link $name" PASS; else report "link $name" FAIL; fi
}
link_probe ogg "$root/prefix/lib/libogg.a"
link_probe vorbis "$root/prefix/lib/libvorbisfile.a" "$root/prefix/lib/libvorbisenc.a" "$root/prefix/lib/libvorbis.a" "$root/prefix/lib/libogg.a"
# END v0.0.6c
