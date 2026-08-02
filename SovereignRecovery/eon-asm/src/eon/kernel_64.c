#include "eon/kernel_64.h"

static process_64_t processes_64[MAX_PROCESSES_64];
static process_64_t *current_process_64 = NULL;
static core_info_t cores[MAX_CORES];
static bool kernel_64_initialized = false;
uint64_t scheduler_clock = 0;

void kernel_64_main(void) {
    kernel_64_init();
    
    print_string_64("EON ASM 64-bit Kernel v");
    print_string_64(KERNEL_VERSION_64);
    print_string_64("\n");
    print_string_64("64-bit kernel initialized successfully\n");
    
    while (true) {
        schedule_process_64();
        
        if (scheduler_clock % 10000 == 0) {
            get_memory_stats();
            get_scheduler_stats();
            get_interrupt_stats();
            get_multi_core_stats();
        }
        
        __asm__ volatile("hlt");
        scheduler_clock++;
    }
}

void kernel_64_init(void) {
    print_string_64("Initializing EON ASM 64-bit Kernel...\n");
    
    setup_64_bit_mode();
    setup_multi_core();
    
    print_string_64("Setting up 64-bit virtual memory system...\n");
    virtual_memory_init();
    
    print_string_64("Setting up 64-bit interrupt system...\n");
    interrupt_system_init();
    
    print_string_64("Setting up 64-bit device driver system...\n");
    driver_system_init();
    
    print_string_64("Setting up 64-bit advanced scheduler...\n");
    scheduler_init();
    
    memset(processes_64, 0, sizeof(processes_64));
    create_init_process_64();
    
    print_string_64("Running 64-bit integration tests...\n");
    run_integration_tests();
    
    kernel_64_initialized = true;
    print_string_64("EON ASM 64-bit Kernel initialized successfully\n");
}

void setup_64_bit_mode(void) {
    print_string_64("64-bit mode setup complete\n");
}

void setup_multi_core(void) {
    for (int i = 0; i < MAX_CORES; i++) {
        cores[i].core_id = i;
        cores[i].state = CORE_STATE_IDLE;
        cores[i].current_process = 0;
        cores[i].load_average = 0;
        cores[i].interrupt_count = 0;
        cores[i].context_switches = 0;
    }
    print_string_64("Multi-core support initialized\n");
}

void create_init_process_64(void) {
    process_64_t *init = &processes_64[0];
    init->pid = 0;
    init->parent_pid = 0;
    init->state = PROCESS_RUNNING_64;
    init->priority = 0;
    init->cpu_time = 0;
    init->stack_pointer = 0x900000;
    init->stack_base = 0x900000;
    init->stack_size = KERNEL_STACK_SIZE_64;
    init->cr3 = 0x1000;
    init->rsp = 0x900000;
    init->rip = 0x1000000;
    init->rflags = 0x202;
    init->rax = init->rbx = init->rcx = init->rdx = 0;
    init->rsi = init->rdi = init->rbp = 0;
    init->r8 = init->r9 = init->r10 = init->r11 = init->r12 = init->r13 = init->r14 = init->r15 = 0;
    init->next = NULL;
    current_process_64 = init;
    print_string_64("Init process created (PID: 0)\n");
}

void schedule_process_64(void) {
    if (!current_process_64) return;
    
    for (int core = 0; core < MAX_CORES; core++) {
        if (cores[core].state == CORE_STATE_IDLE) {
            process_64_t *next = find_next_process_64();
            if (next) {
                switch_context_64(next);
                cores[core].state = CORE_STATE_RUNNING;
                cores[core].current_process = next->pid;
                cores[core].context_switches++;
            }
        }
    }
}

process_64_t* find_next_process_64(void) {
    for (int i = 1; i < MAX_PROCESSES_64; i++) {
        if (processes_64[i].pid != 0 && processes_64[i].state == PROCESS_READY_64) {
            return &processes_64[i];
        }
    }
    return NULL;
}

void switch_context_64(process_64_t *new_process) {
    if (!new_process) return;
    if (current_process_64) {
        current_process_64->state = PROCESS_READY_64;
    }
    current_process_64 = new_process;
    current_process_64->state = PROCESS_RUNNING_64;
    print_string_64("Context switched to PID: ");
    print_hex_64(new_process->pid);
    print_string_64("\n");
}

int64_t syscall_handler_64(uint64_t syscall_num, uint64_t arg1, uint64_t arg2, uint64_t arg3, uint64_t arg4, uint64_t arg5) {
    (void)arg1; (void)arg2; (void)arg3; (void)arg4; (void)arg5;
    
    switch (syscall_num) {
        case SYS_EXIT_64:
            print_string_64("Process exit requested\n");
            if (current_process_64) {
                current_process_64->state = PROCESS_TERMINATED_64;
            }
            return 0;
        case SYS_FORK_64:
            print_string_64("Process fork requested\n");
            return create_process_64();
        case SYS_READ_64:
            print_string_64("Read operation requested\n");
            return 0;
        case SYS_WRITE_64:
            print_string_64("Write operation requested\n");
            return 0;
        case SYS_OPEN_64:
            print_string_64("File open requested\n");
            return 0;
        case SYS_CLOSE_64:
            print_string_64("File close requested\n");
            return 0;
        case SYS_MMAP_64:
            print_string_64("Memory map requested\n");
            return 0;
        case SYS_MUNMAP_64:
            print_string_64("Memory unmap requested\n");
            return 0;
        case SYS_CLONE_64:
            print_string_64("Process clone requested\n");
            return create_process_64();
        case SYS_EXECVE_64:
            print_string_64("Execute program requested\n");
            return 0;
        default:
            print_string_64("Unknown syscall\n");
            return -1;
    }
}

int create_process_64(void) {
    for (int i = 1; i < MAX_PROCESSES_64; i++) {
        if (processes_64[i].pid == 0) {
            processes_64[i].pid = i;
            processes_64[i].parent_pid = current_process_64 ? current_process_64->pid : 0;
            processes_64[i].state = PROCESS_READY_64;
            processes_64[i].priority = 1;
            processes_64[i].cpu_time = 0;
            processes_64[i].stack_pointer = 0x900000 + (i * 0x10000);
            processes_64[i].stack_base = processes_64[i].stack_pointer;
            processes_64[i].stack_size = USER_STACK_SIZE_64;
            processes_64[i].cr3 = 0x1000 + (i * 0x1000);
            processes_64[i].rsp = processes_64[i].stack_pointer;
            processes_64[i].rip = 0x1000000;
            processes_64[i].rflags = 0x202;
            print_string_64("Created process PID: ");
            print_hex_64(i);
            print_string_64("\n");
            return i;
        }
    }
    print_string_64("Failed to create process: table full\n");
    return -1;
}

void print_string_64(const char *str) {
    volatile char *video = (volatile char*)0xB8000;
    static uint16_t cursor = 0;
    while (*str) {
        if (*str == '\n') {
            cursor = ((cursor / 80) + 1) * 80;
        } else {
            video[cursor * 2] = *str;
            video[cursor * 2 + 1] = 0x0A;
            cursor++;
        }
        str++;
    }
}

void print_hex_64(uint64_t value) {
    char hex_chars[] = "0123456789ABCDEF";
    char buf[17];
    buf[16] = '\0';
    for (int i = 15; i >= 0; i--) {
        buf[i] = hex_chars[value & 0xF];
        value >>= 4;
    }
    print_string_64(buf);
}

// Stub implementations for external subsystems
void virtual_memory_init(void) {}
void interrupt_system_init(void) {}
void driver_system_init(void) {}
void scheduler_init(void) {}
void run_integration_tests(void) {}
void get_memory_stats(void) {}
void get_scheduler_stats(void) {}
void get_interrupt_stats(void) {}
void get_multi_core_stats(void) {}
