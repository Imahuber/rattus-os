ENTRY(kernel_entry)
SECTIONS {
    . = 0x100000;
    .text : { *(.text.entry) *(.text.hal) *(.text*) }
    .rodata : { *(.rodata*) }
    .data : { *(.data*) }
    .bss : { *(.bss*) *(COMMON) }
    /DISCARD/ : { *(.comment) *(.eh_frame*) *(.note*) }
}
