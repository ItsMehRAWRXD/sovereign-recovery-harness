#pragma once
#include <stdint.h>
#include <stdbool.h>
#include <string.h>

#define KERNEL_VERSION_64 "2.0.0"
#define KERNEL_START_64 0x1000000
#define KERNEL_STACK_SIZE_64 16384
#define USER_STACK_SIZE_64 131072

#define MAX_CORES 16
#define CORE_STATE_IDLE 0
#define CORE_STATE_RUNNING 1
#define CORE_STATE_HALTED 2

#define MAX_PROCESSES_64 256
#define PROCESS_READY_64 0
#define PROCESS_RUNNING_64 1
#define PROCESS_BLOCKED_64 2
#define PROCESS_TERMINATED_64 3

#define SYS_EXIT_64 1
#define SYS_FORK_64 2
#define SYS_READ_64 3
#define SYS_WRITE_64 4
#define SYS_OPEN_64 5
#define SYS_CLOSE_64 6
#define SYS_MMAP_64 7
#define SYS_MUNMAP_64 8
#define SYS_CLONE_64 9
#define SYS_EXECVE_64 10

typedef struct process_64 {
    uint64_t pid;
    uint64_t parent_pid;
    uint64_t state;
    uint64_t priority;
    uint64_t cpu_time;
    uint64_t stack_pointer;
    uint64_t stack_base;
    uint64_t stack_size;
    uint64_t cr3;
    uint64_t rsp;
    uint64_t rip;
    uint64_t rflags;
    uint64_t rax, rbx, rcx, rdx;
    uint64_t rsi, rdi, rbp;
    uint64_t r8, r9, r10, r11, r12, r13, r14, r15;
    struct process_64 *next;
} process_64_t;

typedef struct {
    uint32_t core_id;
    uint32_t state;
    uint32_t current_process;
    uint32_t load_average;
    uint32_t interrupt_count;
    uint32_t context_switches;
} core_info_t;

void kernel_64_main(void);
void kernel_64_init(void);
void setup_64_bit_mode(void);
void setup_multi_core(void);
void create_init_process_64(void);
void schedule_process_64(void);
void switch_context_64(process_64_t *new_process);
int64_t syscall_handler_64(uint64_t syscall_num, uint64_t arg1, uint64_t arg2, uint64_t arg3, uint64_t arg4, uint64_t arg5);
void print_string_64(const char *str);
void print_hex_64(uint64_t value);

// External subsystem init declarations
void virtual_memory_init(void);
void interrupt_system_init(void);
void driver_system_init(void);
void scheduler_init(void);
void run_integration_tests(void);
void get_memory_stats(void);
void get_scheduler_stats(void);
void get_interrupt_stats(void);
void get_multi_core_stats(void);
process_64_t* find_next_process_64(void);
int create_process_64(void);

extern uint64_t scheduler_clock;
