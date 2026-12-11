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
# Record actual SDK definitions before attempting to extract the cancellation object.
nmtool=$(command -v llvm-nm || command -v nm)
{
  for archive in "$s"/lib/libc.a "$s"/lib/*pthread*.a "$s"/lib/*Pthread*.a; do
    [[ -f "$archive" ]] || continue
    echo "--- $archive ---"
    "$nmtool" -A --defined-only "$archive" | grep -E '[[:space:]](__pthread_setcancelstate|pthread_setcancelstate)
  if "$root/wrappers/ps4-c++" -std=c++17 "probes/sdl-$name.cpp" -Wl,--undefined=pthread_setcancelstate,--trace-symbol=__pthread_setcancelstate -Wl,--start-group -lSDL2 -lSceLibcInternal -lScePad -lSceVideoOut -lSceAudioOut -lSceUserService -lSceSysmodule -Wl,--end-group -o "objects/sdl-$name.elf" >"dist/sdl-$name.log" 2>&1 && readelf -h "objects/sdl-$name.elf" >>"dist/sdl-$name.log" 2>&1; then report "link SDL2-$name" PASS; else report "link SDL2-$name" FAIL; fi
done
# END v0.0.6f1
 || true
  done
} >dist/sdl-thread-symbols.log 2>&1
for name in video input audio; do
  if "$root/wrappers/ps4-c++" -std=c++17 "probes/sdl-$name.cpp" -Wl,--start-group -lSDL2 -lSceLibcInternal -lScePad -lSceVideoOut -lSceAudioOut -lSceUserService -lSceSysmodule -Wl,--end-group -o "objects/sdl-$name.elf" >"dist/sdl-$name.log" 2>&1 && readelf -h "objects/sdl-$name.elf" >>"dist/sdl-$name.log" 2>&1; then report "link SDL2-$name" PASS; else report "link SDL2-$name" FAIL; fi
done
# END v0.0.6f
