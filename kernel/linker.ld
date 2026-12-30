ENTRY(stage2_entry)
SECTIONS {
    . = 0x7E00;
    .stage2 : { *(.stage2) }
    .text : { *(.text.hal) *(.text*) }
    .rodata : { *(.rodata*) }
    .data : { *(.data*) }
    .bss : { *(.bss*) *(COMMON) }
    /DISCARD/ : { *(.comment) *(.eh_frame*) *(.note*) }
}
