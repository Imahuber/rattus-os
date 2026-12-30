#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ ! -f build/rattus-os.img ]]; then
  ./build.sh
fi
# Native Wayland/SDL window (never falls back to headless VNC)
exec env SDL_VIDEODRIVER=wayland qemu-system-x86_64 \
  -drive format=raw,file=build/rattus-os.img \
  -display sdl \
  -name "Rattus OS 0.2 (3 KB Blood x86-64)" \
  -serial stdio
