/*
 * Rattus OS 4.0 — Clean-Room From-Scratch UEFI x86-64 Bootloader (BOOTX64.EFI)
 * Built by Gemini + Antigravity. Zero GRUB, zero Limine, zero gnu-efi, zero libc.
 * MIT Licensed.
 */
#include <stdint.h>
#include "kernel_zx0.h"

typedef uint64_t EFI_STATUS;
typedef uint64_t EFI_UINTN;
typedef void    *EFI_HANDLE;
typedef struct {
    uint32_t Data1;
    uint16_t Data2;
    uint16_t Data3;
    uint8_t  Data4[8];
} EFI_GUID;

typedef struct {
    uint64_t Signature;
    uint32_t Revision;
    uint32_t HeaderSize;
    uint32_t CRC32;
    uint32_t Reserved;
} EFI_TABLE_HEADER;

typedef struct {
    uint32_t Type;
    uint32_t Pad;
    uint64_t PhysicalStart;
    uint64_t VirtualStart;
    uint64_t NumberOfPages;
    uint64_t Attribute;
} EFI_MEMORY_DESCRIPTOR;

typedef struct {
    uint32_t Version;
    uint32_t HorizontalResolution;
    uint32_t VerticalResolution;
    uint32_t PixelFormat;
    uint32_t PixelInfo[4];
    uint32_t PixelsPerScanLine;
} EFI_GOP_MODE_INFO;

typedef struct {
    uint32_t           MaxMode;
    uint32_t           Mode;
    EFI_GOP_MODE_INFO *Info;
    EFI_UINTN          SizeOfInfo;
    uint64_t           FrameBufferBase;
    EFI_UINTN          FrameBufferSize;
} EFI_GOP_MODE;

typedef struct EFI_GOP {
    EFI_STATUS (__attribute__((ms_abi)) *QueryMode)(
        struct EFI_GOP *This, uint32_t ModeNumber, EFI_UINTN *SizeOfInfo, EFI_GOP_MODE_INFO **Info);
    EFI_STATUS (__attribute__((ms_abi)) *SetMode)(struct EFI_GOP *This, uint32_t ModeNumber);
    void      *Blt;
    EFI_GOP_MODE *Mode;
} EFI_GOP;

typedef struct {
    EFI_TABLE_HEADER Hdr;
    void *RaiseTPL; void *RestoreTPL;
    void *AllocatePages; void *FreePages;
    EFI_STATUS (__attribute__((ms_abi)) *GetMemoryMap)(
        EFI_UINTN *MemoryMapSize, EFI_MEMORY_DESCRIPTOR *MemoryMap,
        EFI_UINTN *MapKey, EFI_UINTN *DescriptorSize, uint32_t *DescriptorVersion);
    void *AllocatePool; void *FreePool;
    void *CreateEvent; void *SetTimer; void *WaitForEvent;
    void *SignalEvent; void *CloseEvent; void *CheckEvent;
    void *InstallProtocolInterface; void *ReinstallProtocolInterface; void *UninstallProtocolInterface;
    void *HandleProtocol; void *Reserved; void *RegisterProtocolNotify;
    void *LocateHandle; void *LocateDevicePath; void *InstallConfigurationTable;
    void *LoadImage; void *StartImage; void *Exit; void *UnloadImage;
    EFI_STATUS (__attribute__((ms_abi)) *ExitBootServices)(EFI_HANDLE ImageHandle, EFI_UINTN MapKey);
    void *GetNextMonotonicCount; void *Stall; void *SetWatchdogTimer;
    void *ConnectController; void *DisconnectController;
    void *OpenProtocol; void *CloseProtocol; void *OpenProtocolInformation;
    void *ProtocolsPerHandle; void *LocateHandleBuffer;
    EFI_STATUS (__attribute__((ms_abi)) *LocateProtocol)(
        EFI_GUID *Protocol, void *Registration, void **Interface);
} EFI_BOOT_SERVICES;

typedef struct {
    EFI_TABLE_HEADER Hdr;
    void *FirmwareVendor;
    uint32_t FirmwareRevision;
    EFI_HANDLE ConsoleInHandle; void *ConIn;
    EFI_HANDLE ConsoleOutHandle; void *ConOut;
    EFI_HANDLE StandardErrorHandle; void *StdErr;
    void *RuntimeServices;
    EFI_BOOT_SERVICES *BootServices;
} EFI_SYSTEM_TABLE;

static const EFI_GUID GOP_GUID = {
    0x9042a9de, 0x23dc, 0x4a38, {0x96, 0xfb, 0x7a, 0xde, 0xd0, 0x80, 0x51, 0x6a}
};

/* Freestanding memory helpers so lld-link /nodefaultlib needs zero libc */
void *memset(void *dst, int c, size_t n) {
    uint8_t *p = (uint8_t *)dst;
    while (n--) *p++ = (uint8_t)c;
    return dst;
}

void *memcpy(void *dst, const void *src, size_t n) {
    uint8_t *d = (uint8_t *)dst;
    const uint8_t *s = (const uint8_t *)src;
    while (n--) *d++ = *s++;
    return dst;
}

/* Exact ZX0 + bijective x86 E8 BCJ decompressor matching tools/zx0_pack.c */
typedef struct {
    const uint8_t *src;
    int pos;
    uint8_t bitbuf;
} ZxReader;

static int zx_bit(ZxReader *r) {
    uint16_t v = (uint16_t)r->bitbuf << 1;
    r->bitbuf = (uint8_t)v;
    if (r->bitbuf == 0) {
        uint8_t b = r->src[r->pos++];
        v = ((uint16_t)b << 1) | 1;
        r->bitbuf = (uint8_t)v;
    }
    return (v >> 8) & 1;
}

static int zx_elias(ZxReader *r) {
    int v = 1;
    while (!zx_bit(r)) {
        v = (v << 1) | zx_bit(r);
    }
    return v;
}

static void zx0_unpack_bcj(const uint8_t *comp, uint8_t *out) {
    ZxReader r = { comp, 0, 0x80 };
    int out_pos = 0;
    int last_off = 1;

    for (;;) {
        int lit_len = zx_elias(&r);
        for (int i = 0; i < lit_len; i++) {
            out[out_pos++] = r.src[r.pos++];
        }
        int bit = zx_bit(&r);
        if (!bit) {
            int clen = zx_elias(&r);
            for (int i = 0; i < clen; i++) {
                out[out_pos] = out[out_pos - last_off];
                out_pos++;
            }
            if (zx_bit(&r)) goto new_offset;
            continue;
        }
    new_offset:;
        int msb = zx_elias(&r) - 1;
        if (msb == 255) break;
        uint8_t raw = r.src[r.pos++];
        last_off = (msb << 7) | (raw >> 1);
        last_off += 1;
        int mlen = 1;
        if ((raw & 1) == 0) {
            do {
                mlen = (mlen << 1) | zx_bit(&r);
            } while (!zx_bit(&r));
        }
        mlen += 1;
        for (int i = 0; i < mlen; i++) {
            out[out_pos] = out[out_pos - last_off];
            out_pos++;
        }
        if (zx_bit(&r)) goto new_offset;
    }

    /* Reverse bijective x86 E8 CALL filter */
    for (int i = 0; i + 5 <= out_pos; ) {
        if (out[i] == 0xE8) {
            uint32_t abs_off = (uint32_t)out[i+1] | ((uint32_t)out[i+2] << 8) |
                               ((uint32_t)out[i+3] << 16) | ((uint32_t)out[i+4] << 24);
            uint32_t rel = abs_off - (uint32_t)(i + 5);
            out[i+1] = (uint8_t)rel;
            out[i+2] = (uint8_t)(rel >> 8);
            out[i+3] = (uint8_t)(rel >> 16);
            out[i+4] = (uint8_t)(rel >> 24);
            i += 5;
            continue;
        }
        i++;
    }
}

/* Minimal 64-bit GDT matching boot/mbr.asm selectors (0x08 code, 0x10 data) */
static uint64_t gdt_entries[3] = {
    0x0000000000000000ULL,
    0x00AF9A000000FFFFULL,
    0x00AF92000000FFFFULL
};

struct __attribute__((packed)) Gdtr {
    uint16_t limit;
    uint64_t base;
};

static uint8_t mmap_buf[16384];

/* Include clean-room 8x16 font bitmap (embedded directly into 0x6000) */
#include "uefi_font.h"

EFI_STATUS __attribute__((ms_abi)) efi_main(EFI_HANDLE ImageHandle, EFI_SYSTEM_TABLE *SystemTable) {
    EFI_BOOT_SERVICES *BS = SystemTable->BootServices;

    /* 1. Locate UEFI GOP & switch to 800x600x32 (or smallest >= 800x600) */
    EFI_GOP *gop = 0;
    EFI_STATUS st = BS->LocateProtocol((EFI_GUID *)&GOP_GUID, 0, (void **)&gop);
    uint64_t fb_base = 0xFD000000ULL;
    uint32_t fb_pitch = 3200;

    if (st == 0 && gop && gop->Mode) {
        uint32_t best_mode = gop->Mode->Mode;
        uint32_t best_area = 0xFFFFFFFFU;
        for (uint32_t m = 0; m < gop->Mode->MaxMode; m++) {
            EFI_GOP_MODE_INFO *info = 0;
            EFI_UINTN sz = 0;
            if (gop->QueryMode(gop, m, &sz, &info) == 0 && info) {
                if (info->HorizontalResolution >= 800 && info->VerticalResolution >= 600) {
                    uint32_t area = info->HorizontalResolution * info->VerticalResolution;
                    if (area < best_area) {
                        best_area = area;
                        best_mode = m;
                    }
                }
            }
        }
        if (best_mode != gop->Mode->Mode) {
            gop->SetMode(gop, best_mode);
        }
        fb_base = gop->Mode->FrameBufferBase;
        fb_pitch = gop->Mode->Info->PixelsPerScanLine * 4;
    }

    /* 2. Copy clean-room 8x16 bitmap font -> 0x6000 (4096 B) */
    memset((void *)0x6000, 0, 4096);
    for (int ch = 32; ch < 128; ch++) {
        memcpy((void *)(uintptr_t)(0x6000 + ch * 16), uefi_font96[ch - 32], 16);
    }

    /* 3. Write Rattus OS boot info block @ 0x5000 */
    memset((void *)0x5000, 0, 40);
    *(uint64_t *)0x5000 = fb_base;
    *(uint32_t *)0x5008 = 800;
    *(uint32_t *)0x500C = 600;
    *(uint32_t *)0x5010 = fb_pitch;
    *(uint32_t *)0x5020 = RATTUS_OS_CORE_BYTES;
    *(uint32_t *)0x5024 = RATTUS_RAW_KSIZE;

    /* 4. Capture UEFI memory map -> E820 format @ 0x5800 & exit boot services */
    EFI_UINTN map_sz = sizeof(mmap_buf);
    EFI_UINTN map_key = 0;
    EFI_UINTN desc_sz = 0;
    uint32_t desc_ver = 0;

    for (int tries = 0; tries < 4; tries++) {
        map_sz = sizeof(mmap_buf);
        st = BS->GetMemoryMap(&map_sz, (EFI_MEMORY_DESCRIPTOR *)mmap_buf, &map_key, &desc_sz, &desc_ver);
        if (st != 0) break;

        uint64_t usable_bytes = 0;
        uint32_t e820_cnt = 0;
        uint8_t *e820 = (uint8_t *)0x5800;
        for (EFI_UINTN off = 0; off + desc_sz <= map_sz && e820_cnt < 64; off += desc_sz) {
            EFI_MEMORY_DESCRIPTOR *d = (EFI_MEMORY_DESCRIPTOR *)(mmap_buf + off);
            uint32_t e_type = 2;
            /* EfiLoaderCode(1), EfiLoaderData(2), EfiBootServicesCode(3),
               EfiBootServicesData(4), EfiConventionalMemory(7) */
            if (d->Type == 1 || d->Type == 2 || d->Type == 3 || d->Type == 4 || d->Type == 7) {
                e_type = 1;
                usable_bytes += d->NumberOfPages * 4096ULL;
            }
            *(uint64_t *)(e820 + e820_cnt * 24 + 0) = d->PhysicalStart;
            *(uint64_t *)(e820 + e820_cnt * 24 + 8) = d->NumberOfPages * 4096ULL;
            *(uint32_t *)(e820 + e820_cnt * 24 + 16) = e_type;
            *(uint32_t *)(e820 + e820_cnt * 24 + 20) = 1;
            e820_cnt++;
        }
        *(uint32_t *)0x5014 = e820_cnt;
        *(uint64_t *)0x5018 = usable_bytes;

        if (BS->ExitBootServices(ImageHandle, map_key) == 0) {
            break;
        }
    }

    /* 5. Disable interrupts, install clean RWX 4 GiB 2MiB identity page tables @ 0x20000 */
    __asm__ volatile("cli");
    memset((void *)0x20000, 0, 0x6000);
    *(uint64_t *)0x20000 = 0x21003ULL;
    for (int i = 0; i < 4; i++) {
        *(uint64_t *)(uintptr_t)(0x21000 + i * 8) = 0x22003ULL + (uint64_t)i * 0x1000ULL;
    }
    for (int i = 0; i < 2048; i++) {
        *(uint64_t *)(uintptr_t)(0x22000 + i * 8) = 0x00000083ULL + (uint64_t)i * 0x200000ULL;
    }
    __asm__ volatile("mov %0, %%cr3" : : "r"(0x20000ULL) : "memory");

    /* 6. Decompress exact same ZX0+BCJ Blood kernel -> 0x100000 */
    zx0_unpack_bcj(rattus_kernel_zx0, (uint8_t *)0x100000);

    /* 7. Load clean 64-bit GDT (0x08 code, 0x10 data), set RSP=0x90000, jump to 0x100000 */
    struct Gdtr gdtr;
    gdtr.limit = sizeof(gdt_entries) - 1;
    gdtr.base = (uint64_t)gdt_entries;
    __asm__ volatile(
        "lgdt %0\n"
        "mov $0x10, %%ax\n"
        "mov %%ax, %%ds\n"
        "mov %%ax, %%es\n"
        "mov %%ax, %%fs\n"
        "mov %%ax, %%gs\n"
        "mov %%ax, %%ss\n"
        "mov $0x90000, %%rsp\n"
        "pushq $0x08\n"
        "pushq $0x100000\n"
        "lretq\n"
        :
        : "m"(gdtr)
        : "rax", "memory"
    );

    while (1) __asm__ volatile("hlt");
}
