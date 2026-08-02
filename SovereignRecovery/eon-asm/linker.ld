/* EON ASM 64-bit Kernel Linker Script */
OUTPUT_FORMAT(elf64-x86-64)
ENTRY(start)

SECTIONS
{
    . = 0x1000000;
    
    .text : ALIGN(4K)
    {
        *(.multiboot)
        *(.text)
        *(.text.*)
    }
    
    .rodata : ALIGN(4K)
    {
        *(.rodata)
        *(.rodata.*)
    }
    
    .data : ALIGN(4K)
    {
        *(.data)
        *(.data.*)
    }
    
    .bss : ALIGN(4K)
    {
        *(COMMON)
        *(.bss)
        *(.bss.*)
    }
    
    /DISCARD/ :
    {
        *(.comment)
        *(.note)
        *(.note.*)
    }
}
