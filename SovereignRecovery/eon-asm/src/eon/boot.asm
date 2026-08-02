; EON ASM 64-bit Boot Loader
; Multiboot2 compliant with long mode transition

[BITS 32]
[ORG 0x7C00]

; Multiboot2 header
section .multiboot
align 8
mb_header:
    dd 0xE85250D6           ; Magic number
    dd 0                    ; Architecture (i386)
    dd mb_header_end - mb_header ; Header length
    dd 0x100000000 - (0xE85250D6 + 0 + (mb_header_end - mb_header)) ; Checksum
    
    ; End tag
    dw 0
    dw 0
    dd 8
mb_header_end:

section .text
global start
start:
    ; Disable interrupts
    cli
    
    ; Zero segment registers
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    
    ; Setup stack
    mov esp, 0x90000
    
    ; Enable A20 line
    in al, 0x92
    or al, 2
    out 0x92, al
    
    ; Check CPUID support
    pushfd
    pop eax
    mov ecx, eax
    xor eax, 0x200000
    push eax
    popfd
    pushfd
    pop eax
    xor eax, ecx
    jz no_long_mode
    
    ; Check extended CPUID
    mov eax, 0x80000000
    cpuid
    cmp eax, 0x80000001
    jb no_long_mode
    
    ; Check long mode support
    mov eax, 0x80000001
    cpuid
    test edx, 1 << 29
    jz no_long_mode
    
    ; Setup paging for long mode
    call setup_paging
    
    ; Enable PAE
    mov eax, cr4
    or eax, 1 << 5
    mov cr4, eax
    
    ; Set LM bit
    mov ecx, 0xC0000080
    rdmsr
    or eax, 1 << 8
    wrmsr
    
    ; Enable paging
    mov eax, cr0
    or eax, 1 << 31
    mov cr0, eax
    
    ; Jump to 64-bit code
    jmp gdt64.code:long_mode_start

no_long_mode:
    mov esi, msg_no_long_mode
    call print_string
    hlt

print_string:
    pusha
    mov ebx, 0xB8000
.loop:
    lodsb
    test al, al
    jz .done
    mov [ebx], al
    mov byte [ebx+1], 0x0C
    add ebx, 2
    jmp .loop
.done:
    popa
    ret

setup_paging:
    ; Identity map first 2MB
    mov edi, 0x1000
    mov cr3, edi
    xor eax, eax
    mov ecx, 4096
    rep stosd
    mov edi, 0x1000
    
    ; PML4 entry
    mov dword [edi], 0x2003
    add edi, 0x1000
    
    ; PDP entry
    mov dword [edi], 0x3003
    add edi, 0x1000
    
    ; PD entry (2MB page)
    mov dword [edi], 0x83
    add edi, 8
    mov dword [edi], 0x200083
    
    ret

section .rodata
msg_no_long_mode: db "ERROR: 64-bit mode not supported", 0

section .data
align 8
gdt64:
    dq 0                    ; Null descriptor
.code: equ $ - gdt64
    dq (1<<43) | (1<<44) | (1<<47) | (1<<53) ; Code: exec, 64-bit, present, 64-bit
    dq 0                    ; Data descriptor
.pointer:
    dw $ - gdt64 - 1
    dq gdt64

[BITS 64]
long_mode_start:
    ; Load GDT
    lgdt [gdt64.pointer]
    
    ; Zero data segments
    mov ax, 0
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    
    ; Setup 64-bit stack
    mov rsp, 0x90000
    
    ; Clear screen (green on black)
    mov rdi, 0xB8000
    mov rcx, 2000
    mov rax, 0x0A200A200A200A20
    rep stosq
    
    ; Print boot message
    mov rsi, msg_boot
    mov rdi, 0xB8000
    call print_string_64
    
    ; Call kernel main
    mov rax, kernel_64_main
    call rax
    
    ; Halt if kernel returns
    cli
.halt:
    hlt
    jmp .halt

print_string_64:
    push rbx
.loop:
    lodsb
    test al, al
    jz .done
    mov [rdi], al
    mov byte [rdi+1], 0x0A
    add rdi, 2
    jmp .loop
.done:
    pop rbx
    ret

section .rodata
msg_boot: db "EON ASM 64-bit Boot Loader v2.0", 0

; External kernel symbol
extern kernel_64_main
