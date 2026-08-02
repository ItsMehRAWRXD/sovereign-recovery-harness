# EON ASM 64-bit Kernel Build System
# Production Makefile with AI Compiler integration

CC := gcc
AS := nasm
LD := ld
CXX := g++

# Directories
SRCDIR := ../src
INCDIR := ../include
OBJDIR := obj
BINDIR := bin

# Flags
CFLAGS := -Wall -Wextra -std=c99 -O2 -g -fno-stack-protector -fno-pie -ffreestanding -m64 \
          -I$(INCDIR) -D__EON_KERNEL__ -D__X86_64__
CXXFLAGS := -Wall -Wextra -std=c++17 -O2 -g -fno-stack-protector -fno-pie -ffreestanding -m64 \
            -I$(INCDIR) -D__EON_KERNEL__
ASFLAGS := -f elf64
LDFLAGS := -T ../linker.ld -m elf_x86_64 -nostdlib

# Source files
C_SOURCES := $(wildcard $(SRCDIR)/eon/*.c)
ASM_SOURCES := $(wildcard $(SRCDIR)/eon/*.asm)
CPP_SOURCES := $(wildcard $(SRCDIR)/agent/*.cpp) $(wildcard $(SRCDIR)/eon/*.cpp)

# Object files
C_OBJECTS := $(patsubst $(SRCDIR)/eon/%.c,$(OBJDIR)/%.o,$(C_SOURCES))
ASM_OBJECTS := $(patsubst $(SRCDIR)/eon/%.asm,$(OBJDIR)/%.o,$(ASM_SOURCES))
CPP_OBJECTS := $(patsubst $(SRCDIR)/%/%.cpp,$(OBJDIR)/%.o,$(CPP_SOURCES))

OBJECTS := $(C_OBJECTS) $(ASM_OBJECTS) $(CPP_OBJECTS)

# Targets
.PHONY: all clean iso run debug

all: $(BINDIR)/eon-os.bin

$(BINDIR)/eon-os.bin: $(OBJECTS) | $(BINDIR)
	$(LD) $(LDFLAGS) -o $@ $^
	@echo "Kernel binary built: $@"

$(OBJDIR)/%.o: $(SRCDIR)/eon/%.c | $(OBJDIR)
	$(CC) $(CFLAGS) -c <$ -o $@

$(OBJDIR)/%.o: $(SRCDIR)/eon/%.asm | $(OBJDIR)
	$(AS) $(ASFLAGS) -o $@ <$

$(OBJDIR)/%.o: $(SRCDIR)/agent/%.cpp | $(OBJDIR)
	$(CXX) $(CXXFLAGS) -c <$ -o $@

$(OBJDIR)/%.o: $(SRCDIR)/eon/%.cpp | $(OBJDIR)
	$(CXX) $(CXXFLAGS) -c <$ -o $@

$(OBJDIR):
	mkdir -p $(OBJDIR)

$(BINDIR):
	mkdir -p $(BINDIR)

iso: $(BINDIR)/eon-os.bin
	mkdir -p iso/boot/grub
	cp $(BINDIR)/eon-os.bin iso/boot/eon-os.bin
	echo 'set timeout=0' > iso/boot/grub/grub.cfg
	echo 'set default=0' >> iso/boot/grub/grub.cfg
	echo 'menuentry "EON ASM 64-bit" {' >> iso/boot/grub/grub.cfg
	echo '  multiboot2 /boot/eon-os.bin' >> iso/boot/grub/grub.cfg
	echo '  boot' >> iso/boot/grub/grub.cfg
	echo '}' >> iso/boot/grub/grub.cfg
	grub-mkrescue -o $(BINDIR)/eon-os.iso iso/
	@echo "Bootable ISO created: $(BINDIR)/eon-os.iso"

run: $(BINDIR)/eon-os.bin
	qemu-system-x86_64 -kernel $(BINDIR)/eon-os.bin -m 512 -smp 4 -cpu qemu64

debug: $(BINDIR)/eon-os.bin
	qemu-system-x86_64 -kernel $(BINDIR)/eon-os.bin -m 512 -smp 4 -cpu qemu64 -s -S &
	gdb -ex "target remote localhost:1234" -ex "symbol-file $(BINDIR)/eon-os.bin"

clean:
	rm -rf $(OBJDIR) $(BINDIR) iso/

# Sovereign telemetry integration
telemetry:
	@echo "Routing build metrics to Sovereign beacon stream..."
	@powershell -Command "& { . 'D:\rawrxd\sovereign\beaconism\SovereignPingStream.ps1'; Start-SovereignPingStream -Payload 'LAYER:EON_BUILD|STATUS:COMPLETE|TARGET:x86_64' -Destination '127.0.0.1' -Port 9999 }"
