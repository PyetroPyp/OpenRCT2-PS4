#!/usr/bin/env bash
set -euo pipefail
root=$PWD
s=${OO_PS4_TOOLCHAIN:?}
export PS4_RT="$(cat dist/compiler-runtime.txt)"
report(){ echo "$1 $2" | tee -a dist/results.txt; }
mkdir -p prefix/lib/pkgconfig
# SDL is supplied by the pinned OpenOrbis SDK, not the Linux host.
if [[ -f "$s/include/SDL2/SDL.h" ]]; then
  find "$s/lib" -maxdepth 1 -iname '*sdl*' >dist/sdl-libraries.log
  cat "$s/include/SDL2/SDL_version.h" >dist/sdl-version.log
fi
cat >probes/sdl-video.cpp <<'CPP'
#define SDL_MAIN_HANDLED
#include <SDL2/SDL.h>
int main() {
    if (SDL_Init(SDL_INIT_VIDEO) != 0) return 1;
    SDL_Window* w = SDL_CreateWindow("OpenRCT2", 0, 0, 1280, 720, 0);
    if (!w) { SDL_Quit(); return 2; }
    SDL_Renderer* r = SDL_CreateRenderer(w, -1, SDL_RENDERER_SOFTWARE);
    if (!r) { SDL_DestroyWindow(w); SDL_Quit(); return 3; }
    SDL_Texture* t = SDL_CreateTexture(r, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_STREAMING, 320, 240);
    if (t) SDL_DestroyTexture(t);
    SDL_DestroyRenderer(r); SDL_DestroyWindow(w); SDL_Quit();
    return t ? 0 : 4;
}
CPP
cat >probes/sdl-input.cpp <<'CPP'
#define SDL_MAIN_HANDLED
#include <SDL2/SDL.h>
int main() {
    if (SDL_Init(SDL_INIT_GAMECONTROLLER | SDL_INIT_EVENTS)) return 1;
    SDL_Event e; SDL_PollEvent(&e);
    SDL_GameController* c = SDL_GameControllerOpen(0);
    if (c) {
        SDL_GameControllerGetAxis(c, SDL_CONTROLLER_AXIS_LEFTX);
        SDL_GameControllerGetButton(c, SDL_CONTROLLER_BUTTON_A);
        SDL_GameControllerClose(c);
    }
    SDL_Quit(); return 0;
}
CPP
cat >probes/sdl-audio.cpp <<'CPP'
#define SDL_MAIN_HANDLED
#include <SDL2/SDL.h>
int main() {
    if (SDL_Init(SDL_INIT_AUDIO)) return 1;
    SDL_AudioSpec wanted{}, obtained{};
    wanted.freq = 44100; wanted.format = AUDIO_S16SYS; wanted.channels = 2; wanted.samples = 1024;
    auto d = SDL_OpenAudioDevice(nullptr, 0, &wanted, &obtained, 0);
    if (!d) { SDL_Quit(); return 2; }
    Sint16 samples[128]{};
    int rc = SDL_QueueAudio(d, samples, sizeof samples);
    SDL_ClearQueuedAudio(d); SDL_CloseAudioDevice(d); SDL_Quit(); return rc != 0;
}
CPP
# Inspect actual SDK thread symbols.
nmtool=$(command -v llvm-nm || command -v nm)
{
  for archive in "$s"/lib/libc.a "$s"/lib/*pthread*.a "$s"/lib/*Pthread*.a; do
    [[ -f "$archive" ]] || continue
    echo "--- $archive ---"
    "$nmtool" -A --defined-only "$archive" | grep -E '[[:space:]](__pthread_setcancelstate|pthread_setcancelstate)$' || true
  done
} >dist/sdl-thread-symbols.log 2>&1
# Forward the missing internal libc entry point to the real platform pthread API.
cat >probes/sdl-thread-compat.cpp <<'CPP'
#include <pthread.h>
extern "C" int __pthread_setcancelstate(int state, int* oldstate) {
    return pthread_setcancelstate(state, oldstate);
}
CPP
for name in video input audio; do
  if "$root/wrappers/ps4-c++" -std=c++17 "probes/sdl-$name.cpp" probes/sdl-thread-compat.cpp -Wl,--trace-symbol=__pthread_setcancelstate,--trace-symbol=pthread_setcancelstate -Wl,--start-group -lSDL2 -lSceLibcInternal -lScePad -lSceVideoOut -lSceAudioOut -lSceUserService -lSceSysmodule -Wl,--end-group -o "objects/sdl-$name.elf" >"dist/sdl-$name.log" 2>&1 && readelf -h "objects/sdl-$name.elf" >>"dist/sdl-$name.log" 2>&1; then report "link SDL2-$name" PASS; else report "link SDL2-$name" FAIL; fi
done
# END v0.0.6f3

# v0.0.7a: validate the reusable toolchain with an actual cross-linked executable.
mkdir -p probes/cmake-smoke
cat >probes/cmake-smoke/CMakeLists.txt <<'CMAKE'
cmake_minimum_required(VERSION 3.16)
project(PS4Smoke LANGUAGES C CXX)
add_executable(ps4-smoke ../sdl-video.cpp ../sdl-thread-compat.cpp)
target_compile_features(ps4-smoke PRIVATE cxx_std_20)
# Compile original engine translation units through CMake, independently of the legacy cc1 probes.
add_library(ps4-engine-core OBJECT
  "${PS4_PROJECT_ROOT}/engine/src/openrct2/core/Guard.cpp"
  "${PS4_PROJECT_ROOT}/engine/src/openrct2/core/String.cpp"
  "${PS4_PROJECT_ROOT}/engine/src/openrct2/core/UTF8.cpp"
  "${PS4_PROJECT_ROOT}/engine/src/openrct2/core/StringBuilder.cpp"
  "${PS4_PROJECT_ROOT}/engine/src/openrct2/core/Console.cpp"
  "${PS4_PROJECT_ROOT}/engine/src/openrct2/core/Diagnostics.cpp")
target_compile_features(ps4-engine-core PRIVATE cxx_std_20)
target_compile_definitions(ps4-engine-core PRIVATE U_STATIC_IMPLEMENTATION)
target_include_directories(ps4-engine-core PRIVATE
  "${PS4_PROJECT_ROOT}/compat"
  "${PS4_PROJECT_ROOT}/engine/src"
  "${PS4_PROJECT_ROOT}/engine/src/thirdparty"
  "${PS4_PROJECT_ROOT}/prefix/include")
add_dependencies(ps4-smoke ps4-engine-core)
# Resolve dependencies from the target prefix, not the host.
foreach(lib IN ITEMS z zstd png16 ogg vorbis vorbisfile FLAC lzma zip icuuc icui18n icudata)
  find_library(PS4_${lib}_LIBRARY NAMES ${lib} PATHS "${PS4_PROJECT_ROOT}/prefix/lib" NO_DEFAULT_PATH REQUIRED)
  add_library(PS4::${lib} STATIC IMPORTED)
  set_target_properties(PS4::${lib} PROPERTIES IMPORTED_LOCATION "${PS4_${lib}_LIBRARY}" INTERFACE_INCLUDE_DIRECTORIES "${PS4_PROJECT_ROOT}/prefix/include")
endforeach()
target_sources(ps4-smoke PRIVATE ../cmake-deps.cpp)
target_link_libraries(ps4-smoke PRIVATE -Wl,--start-group SDL2 PS4::zip PS4::lzma PS4::zstd PS4::png16 PS4::FLAC PS4::vorbisfile PS4::vorbis PS4::ogg PS4::icui18n PS4::icuuc PS4::icudata PS4::z SceLibcInternal ScePad SceVideoOut SceAudioOut SceUserService SceSysmodule -Wl,--end-group)
CMAKE
cat >probes/cmake-deps.cpp <<'CPP'
#include <zlib.h>
#include <zstd.h>
#include <png.h>
#include <ogg/ogg.h>
#include <vorbis/codec.h>
#include <vorbis/vorbisfile.h>
#include <FLAC/stream_decoder.h>
#include <lzma.h>
#include <zip.h>
#include <unicode/ucol.h>
// A global initializer forces actual symbol resolution in the linked executable.
volatile unsigned long ps4_dependency_versions = zlibVersion()[0] + ZSTD_versionNumber() + png_access_version_number() + lzma_version_number() + zip_libzip_version()[0];
struct DependencyProbe {
  DependencyProbe() {
    ogg_sync_state o; ogg_sync_init(&o); ogg_sync_clear(&o);
    vorbis_info v; vorbis_info_init(&v); vorbis_info_clear(&v);
    OggVorbis_File vf{}; ov_clear(&vf);
    auto f=FLAC__stream_decoder_new(); if(f) FLAC__stream_decoder_delete(f);
    UErrorCode e=U_ZERO_ERROR; auto c=ucol_open("en",&e); if(c) ucol_close(c);
  }
};
DependencyProbe ps4_dependency_probe;
CPP
if (cmake -S probes/cmake-smoke -B cmake-smoke-build -DCMAKE_TOOLCHAIN_FILE="$root/cmake/PS4Toolchain.cmake" &&
    cmake --build cmake-smoke-build --parallel 4 &&
    test "$(find cmake-smoke-build/CMakeFiles/ps4-engine-core.dir -name '*.o' -type f -size +0c | wc -l)" -eq 6 &&
    mkdir -p objects/cmake-engine &&
    find cmake-smoke-build/CMakeFiles/ps4-engine-core.dir -name '*.o' -type f -exec cp {} objects/cmake-engine/ \; &&
    readelf -h cmake-smoke-build/ps4-smoke &&
    cp cmake-smoke-build/ps4-smoke objects/cmake-smoke.elf) >dist/cmake-smoke.log 2>&1; then report 'cmake toolchain' PASS; else report 'cmake toolchain' FAIL; fi
