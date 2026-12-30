#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build

# 1. Assemble Stage 2 + HAL
nasm -f elf64 boot/stage2.asm -o build/stage2.o
nasm -f elf64 boot/hal.asm -o build/hal.o

# 2. Compile Blood 0.0.28 kernel -> LLVM IR -> minsize/optsize baseline freestanding x86-64
rm -rf build/ir
(cd kernel && blood build --emit ir -o ../build/ir >/dev/null)
KFILE=$(grep -l "define.*rattus_kernel.main" build/ir/*.ll | head -n 1)
# Strip host CPU features (no BMI2/AVX/SSE), remove frame-pointer & stack probes, inject minsize+optsize
sed -E \
  's/"target-cpu"="[^"]*"/"target-cpu"="x86-64"/g;
   s/"target-features"="[^"]*"/"target-features"="-mmx,-sse,-sse2,-avx,-avx2,-bmi,-bmi2"/g;
   s/attributes #0 = \{ nounwind /attributes #0 = { minsize optsize nounwind /g;
   s/"frame-pointer"="non-leaf"/"frame-pointer"="none"/g;
   s/"probe-stack"="inline-asm" //g' \
  "$KFILE" > build/kernel_clean.ll

clang -Oz -fomit-frame-pointer -march=x86-64 -mno-mmx -mno-sse -mno-sse2 -mno-avx -mno-bmi -mno-bmi2 \
  -ffreestanding -mno-red-zone -fno-stack-protector -fno-pic \
  -ffunction-sections -fdata-sections -target x86_64-unknown-none-elf \
  -c build/kernel_clean.ll -o build/kernel.o 2>/dev/null

BLOOD_MAIN=$(nm build/kernel.o | awk '/rattus_kernel\.main\$/ {print $3; exit}')

# 3. Link Stage 2 + HAL + Blood kernel with aggressive dead-code stripping & ICF
ld.lld --omagic --gc-sections --icf=all -T kernel/linker.ld \
  --defsym="rattus_blood_main=${BLOOD_MAIN}" \
  build/stage2.o build/hal.o build/kernel.o -o build/kernel.elf

objcopy -O binary build/kernel.elf build/kernel.bin

# 4. Compute exact kernel sectors and assemble 512-byte MBR
KSIZE=$(stat -c%s build/kernel.bin)
KSECTORS=$(( (KSIZE + 511) / 512 ))
nasm -f bin -DKERNEL_SECTORS="${KSECTORS}" boot/mbr.asm -o build/mbr.bin

# 5. Assemble final bootable disk image
cat build/mbr.bin build/kernel.bin > build/rattus-os.img
RAW_SIZE=$(stat -c%s build/rattus-os.img)
PADDED_SIZE=$(( ((RAW_SIZE + 511) / 512) * 512 ))
truncate -s "$PADDED_SIZE" build/rattus-os.img

echo "=== RATTUS OS M2 BYTE BUDGET ==="
echo "MBR boot sector:  $(stat -c%s build/mbr.bin) bytes"
echo "Stage2+HAL+Blood: ${KSIZE} bytes (${KSECTORS} sectors)"
echo "Raw combined:     ${RAW_SIZE} bytes"
echo "Final .img size:  $(stat -c%s build/rattus-os.img) bytes ($(($(stat -c%s build/rattus-os.img) / 512)) sectors)"
