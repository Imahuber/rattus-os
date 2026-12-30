#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ ! -f build/rattus-os.img ]]; then
  ./build.sh
fi
exec qemu-system-x86_64 \
  -drive format=raw,file=build/rattus-os.img \
  -display gtk \
  -name "Rattus OS 1.0 (8.0 KB Blood x86-64)" \
  -serial stdio
