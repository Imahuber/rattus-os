#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ ! -f build/rattus-os.img ]]; then
  ./build.sh
fi
exec qemu-system-x86_64 \
  -drive format=raw,file=build/rattus-os.img,cache=writethrough \
  -nic user,model=rtl8139 \
  -display gtk \
  -name "Rattus OS 5.0 (Blood x86-64 + HTTP/Shield)" \
  -serial stdio
