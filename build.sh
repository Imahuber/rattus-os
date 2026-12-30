#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build

# 1. Assemble 512-byte MBR
nasm -f bin boot/mbr.asm -o build/mbr.bin

# 2. Assemble Stage 2 + HAL
nasm -f elf64 boot/stage2.asm -o build/stage2.o
nasm -f elf64 boot/hal.asm -o build/hal.o

# 3. Compile Blood 0.0.28 kernel -> LLVM IR -> freestanding bare-metal x86-64 object (-Oz)
rm -rf build/ir
(cd kernel && blood build --emit ir -o ../build/ir >/dev/null)
KFILE=$(grep -l "define.*rattus_kernel.main" build/ir/*.ll | head -n 1)
clang -Oz -ffreestanding -mno-red-zone -fno-stack-protector -fno-pic \
  -ffunction-sections -fdata-sections -target x86_64-unknown-none-elf \
  -c "$KFILE" -o build/kernel.o 2>/dev/null

# Resolve Blood's mangled main symbol automatically
BLOOD_MAIN=$(nm build/kernel.o | awk '/rattus_kernel\.main\$/ {print $3; exit}')

# 4. Link Stage 2 + HAL + Blood kernel with aggressive dead-code stripping & ICF
ld.lld --gc-sections --icf=all -T kernel/linker.ld \
  --defsym="rattus_blood_main=${BLOOD_MAIN}" \
  build/stage2.o build/hal.o build/kernel.o -o build/kernel.elf

objcopy -O binary build/kernel.elf build/kernel.bin

# 5. Assemble final bootable disk image (MBR + kernel, padded to 512B sector boundary)
cat build/mbr.bin build/kernel.bin > build/rattus-os.img
RAW_SIZE=$(stat -c%s build/rattus-os.img)
PADDED_SIZE=$(( ((RAW_SIZE + 511) / 512) * 512 ))
truncate -s "$PADDED_SIZE" build/rattus-os.img

echo "=== RATTUS OS M1 BYTE BUDGET ==="
echo "MBR boot sector:  $(stat -c%s build/mbr.bin) bytes"
echo "Stage2+HAL+Blood: $(stat -c%s build/kernel.bin) bytes"
echo "Raw combined:     ${RAW_SIZE} bytes"
echo "Final .img size:  $(stat -c%s build/rattus-os.img) bytes ($(($(stat -c%s build/rattus-os.img) / 512)) sectors)"
