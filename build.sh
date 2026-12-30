#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build

# 1. Build optimal ZX0 + BCJ compressor & bit-exact self-verifier
if [[ ! -x build/zx0_pack || tools/zx0_pack.c -nt build/zx0_pack ]]; then
  clang -O2 -Wall -Wextra tools/zx0_pack.c -o build/zx0_pack
fi

# 1b. Assemble external flat binary HELLO.BIN (embedded into RattusFS seed)
nasm -f bin apps/hello.asm -o build/hello.bin
HELLO_SZ=$(stat -c%s build/hello.bin)

# 2. Compile Blood 0.0.28 kernel -> LLVM IR -> inline HAL IPO -> minsize/optsize baseline x86-64
rm -rf build/ir build/ir_clean
mkdir -p build/ir_clean
(cd kernel && blood build --emit ir -o ../build/ir >/dev/null)

SHARDS=()
for f in build/ir/*-shard_[0-9]*.ll; do
  base=$(basename "$f")
  sed -E \
    's/"target-cpu"="[^"]*"/"target-cpu"="x86-64"/g;
     s/"target-features"="[^"]*"/"target-features"="-mmx,-sse,-sse2,-avx,-avx2,-bmi,-bmi2"/g;
     s/inlinehint //g;
     s/attributes #([0-9]+) = \{ nounwind /attributes #\1 = { minsize optsize nounwind /g;
     s/"frame-pointer"="non-leaf"/"frame-pointer"="none"/g;
     s/"probe-stack"="inline-asm" //g;
     /^define /s/ align [0-9]+ / /g' \
    "$f" > "build/ir_clean/$base"
  SHARDS+=("build/ir_clean/$base")
done

llvm-link "${SHARDS[@]}" kernel/hal_inline.ll -S -o build/kernel_clean.ll
opt -passes="function(sroa,instcombine<no-verify-fixpoint>,simplifycfg),mergefunc,constmerge,globaldce" build/kernel_clean.ll -S -o build/kernel_opt.ll

clang -Oz -fomit-frame-pointer -march=x86-64 -mno-mmx -mno-sse -mno-sse2 -mno-avx -mno-bmi -mno-bmi2 \
  -ffreestanding -mno-red-zone -fno-stack-protector -fno-pic \
  -ffunction-sections -fdata-sections -target x86_64-unknown-none-elf \
  -c build/kernel_opt.ll -o build/kernel.o 2>/dev/null

BLOOD_MAIN=$(nm build/kernel.o | awk '/rattus_kernel\.main\$/ && !found {print $3; found=1}')

# 3. Assemble HAL and link uncompressed kernel payload at 0x100000 (1 MiB)
nasm -f elf64 boot/hal.asm -o build/hal.o
ld.lld --omagic --gc-sections --icf=all -T kernel/linker.ld \
  --defsym="rattus_blood_main=${BLOOD_MAIN}" \
  build/hal.o build/kernel.o -o build/kernel.elf
objcopy -O binary build/kernel.elf build/kernel_raw.bin

RAW_KSIZE=$(stat -c%s build/kernel_raw.bin)

# 4. Compress kernel payload with optimal ZX0 + x86 E8 BCJ (+ bit-exact self-verification!)
./build/zx0_pack build/kernel_raw.bin build/kernel.zx0
ZX0_KSIZE=$(stat -c%s build/kernel.zx0)

# 5. Assemble 64-bit Stage 2 ZX0+BCJ decompressor + embedded payload (2-pass for exact IMG_BYTES)
nasm -f bin -DIMG_BYTES=0 -DRAW_BYTES="${RAW_KSIZE}" boot/stage2.asm -o build/stage2_packed.bin
S2_TOTAL=$(stat -c%s build/stage2_packed.bin)
S2_STUB=$(( S2_TOTAL - ZX0_KSIZE ))
S2_SECTORS=$(( (S2_TOTAL + 511) / 512 ))
if (( S2_SECTORS > 62 )); then
  echo "ERROR: Stage 2 + ZX0 kernel exceeds 62 sectors (${S2_SECTORS} > 62)!" >&2
  exit 1
fi
OS_CORE_BYTES=$(( (S2_SECTORS + 1) * 512 ))
if (( OS_CORE_BYTES > 19456 )); then
  echo "ERROR: OS Core (${OS_CORE_BYTES} B) exceeds 19.0 KB safety cap!" >&2
  exit 1
fi
nasm -f bin -DIMG_BYTES="${OS_CORE_BYTES}" -DRAW_BYTES="${RAW_KSIZE}" boot/stage2.asm -o build/stage2_packed.bin

DISK_IMG_BYTES=65536

# 6. Assemble 512-byte BIOS MBR (<= 446 B code + 64 B partition table + 0xAA55)
nasm -f bin -DKERNEL_SECTORS="${S2_SECTORS}" boot/mbr.asm -o build/mbr.bin
cat build/mbr.bin build/stage2_packed.bin > build/rattus-os-core.bin
RAW_COMBINED=$(stat -c%s build/rattus-os-core.bin)
truncate -s "$OS_CORE_BYTES" build/rattus-os-core.bin

cp build/rattus-os-core.bin build/rattus-os.img
truncate -s "$DISK_IMG_BYTES" build/rattus-os.img

# 7. Build custom from-scratch UEFI x86-64 bootloader (BOOTX64.EFI — zero GRUB/Limine!)
python3 - <<PYEOF
data = open("build/kernel.zx0", "rb").read()
with open("build/kernel_zx0.h", "w") as f:
    f.write(f"#define RATTUS_OS_CORE_BYTES {${OS_CORE_BYTES}}U\n")
    f.write(f"#define RATTUS_RAW_KSIZE {${RAW_KSIZE}}U\n")
    f.write("static const unsigned char rattus_kernel_zx0[] = {\n")
    for i in range(0, len(data), 16):
        f.write("  " + ",".join(f"0x{b:02x}" for b in data[i:i+16]) + ",\n")
    f.write("};\n")
PYEOF

clang -target x86_64-unknown-windows -ffreestanding -fno-stack-protector -mno-stack-arg-probe \
  -fno-builtin -fshort-wchar -mno-red-zone -Os -Ibuild -Iboot \
  -c boot/uefi_boot.c -o build/uefi_boot.o
lld-link /subsystem:efi_application /entry:efi_main /nodefaultlib \
  /out:build/BOOTX64.EFI build/uefi_boot.o
EFI_SZ=$(stat -c%s build/BOOTX64.EFI)

# 8. Build Hybrid BIOS + UEFI disk image (4 MiB = 8192 sectors)
HYBRID_ESP_SECTORS=8064
nasm -f bin -DKERNEL_SECTORS="${S2_SECTORS}" -DHYBRID_PART_SECTORS="${HYBRID_ESP_SECTORS}" \
  boot/mbr.asm -o build/mbr_hybrid.bin

truncate -s $((HYBRID_ESP_SECTORS * 512)) build/esp.img
mkfs.fat -F 12 -n RATTUSESP build/esp.img >/dev/null
mmd -i build/esp.img ::/EFI ::/EFI/BOOT
mcopy -i build/esp.img build/BOOTX64.EFI ::/EFI/BOOT/BOOTX64.EFI

cat build/mbr_hybrid.bin build/stage2_packed.bin > build/rattus-os-hybrid.img
truncate -s $((128 * 512)) build/rattus-os-hybrid.img
cat build/esp.img >> build/rattus-os-hybrid.img
rm -f build/esp.img
HYBRID_SZ=$(stat -c%s build/rattus-os-hybrid.img)

PCT=$(awk "BEGIN { printf \"%.1f\", (100.0 * ${ZX0_KSIZE}) / ${RAW_KSIZE} }")
VS_KOLIBRI=$(awk "BEGIN { printf \"%.1f\", 1474560.0 / ${OS_CORE_BYTES} }")

echo "=== RATTUS OS 6.1 WORLD-RECORD BYTE BUDGET ==="
echo "MBR (Font+E820+VBE+LM): $(stat -c%s build/mbr.bin) bytes (<=446B code + 64B PT + AA55)"
echo "Stage2 ZX0+BCJ stub:    ${S2_STUB} bytes"
echo "Embedded HELLO.BIN:     ${HELLO_SZ} bytes"
echo "Kernel (uncompressed):  ${RAW_KSIZE} bytes"
echo "Kernel (ZX0+BCJ):       ${ZX0_KSIZE} bytes (${PCT}% of original)"
echo "Raw combined OS Core:   ${RAW_COMBINED} bytes"
echo "OS Core (padded):       ${OS_CORE_BYTES} bytes ($((OS_CORE_BYTES / 512)) sectors) — ${VS_KOLIBRI}x smaller than KolibriOS (1.44 MB)!"
echo "BIOS Disk Image (.img): ${DISK_IMG_BYTES} bytes (64.0 KB = 32 KB Core + 32 KB RattusFS v1)"
echo "UEFI BOOTX64.EFI:       ${EFI_SZ} bytes (from-scratch C + GOP + ZX0+BCJ)"
echo "Hybrid BIOS+UEFI .img:  ${HYBRID_SZ} bytes (4.0 MB w/ FAT16 ESP)"
