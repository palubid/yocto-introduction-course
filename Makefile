.ONESHELL:
SHELL := /bin/bash
.SHELLFLAGS := -e -c

# Directory of this Makefile & source directories relative to it
ROOT_DIR                  := $(patsubst %/,%,$(dir $(abspath $(lastword $(MAKEFILE_LIST)))))
U-BOOT_SRC                := $(ROOT_DIR)/u-boot
FIRMWARE_SRC              := $(ROOT_DIR)/firmware

U-BOOT_GIT                := https://git.u-boot-project.org/u-boot/u-boot.git
U-BOOT_BRANCH             := v2026.10
FIRMWARE_GIT              := https://github.com/raspberrypi/firmware.git
FIRMWARE_BRANCH           := master

# Environment modules and toolchain
MODULE_INIT               := source /etc/profile.d/modules.sh
MODULE_LOAD               := module load arm/gcc-aarch64-glibc/stable-2026.08-1
ARCH                      := arm
CROSS_COMPILE             := aarch64-linux-

# Raspberry Pi configuration
CONFIG                    := config.txt

# SD card configuration
SD_DISK                   ?= /dev/sdf
SD_LABEL                  := rpi-boot
SD_CARD                   := /dev/disk/by-label/$(SD_LABEL)
SD_MOUNT                  := /mnt/sdcard
SD_MAX_GB                 := 32

JOBS                      := $(shell nproc)
# Log file for U-Boot serial console with timestamp
U-BOOT_LOG                := $(ROOT_DIR)/uboot_$(shell date +%Y%m%d_%H%M%S).log
U-BOOT_BUILD              := $(ROOT_DIR)/build

.PHONY: u-boot-build clone-repos format-sd mount-sd copy-firmware config clean-all clean-build clean-src run clean-run

all: clone-repos u-boot-build copy-firmware

config: $(CONFIG)
clone-repos: $(U-BOOT_SRC) $(FIRMWARE_SRC)


$(U-BOOT_SRC):
	@git clone --depth 1 --single-branch --branch $(U-BOOT_BRANCH) $(U-BOOT_GIT) $(U-BOOT_SRC)

$(FIRMWARE_SRC):
	@git clone --depth 1 --single-branch --branch $(FIRMWARE_BRANCH) $(FIRMWARE_GIT) $(FIRMWARE_SRC)

u-boot-build:
	$(MODULE_LOAD)
	$(MAKE) -C $(U-BOOT_SRC) O=$(U-BOOT_BUILD) rpi_3_b_plus_defconfig
	$(MAKE) -C $(U-BOOT_BUILD) CROSS_COMPILE=$(CROSS_COMPILE) ARCH=$(ARCH) -j$(JOBS)

format-sd:
	@
	die() { echo "error: $$*" >&2; exit 1; }
	[ -b "$(SD_DISK)" ] || die "$(SD_DISK) is not a block device (card not inserted?)"
	echo "SD disk: $(SD_DISK)"
	[ $$(lsblk -dno RM $(SD_DISK)) = 1 ] || [ $$(lsblk -dno HOTPLUG $(SD_DISK)) = 1 ] || die "$(SD_DISK) is not removable"
	[ -z "$$(lsblk -nlo MOUNTPOINTS $(SD_DISK) | tr -d '[:space:]')" ] || die "$(SD_DISK) has mounted partitions"
	size=$$(lsblk -bdno SIZE $(SD_DISK))
	[ $$size -le $$(( $(SD_MAX_GB) * 1000000000 )) ] || die "$(SD_DISK) is larger than $(SD_MAX_GB) GB"
	[ "$$(lsblk -dno TYPE $(SD_DISK))" = disk ] || die "$(SD_DISK) is not a whole disk"
	lsblk -o NAME,SIZE,MODEL,SERIAL,LABEL,MOUNTPOINTS $(SD_DISK)
	printf "ALL DATA on %s will be erased. Type the device name to continue: " "$(SD_DISK)"
	read ans
	[ "$$ans" = "$(SD_DISK)" ] || die "confirmation mismatch, aborting"
	sudo wipefs -a $(SD_DISK)
	sudo parted -s $(SD_DISK) mklabel msdos mkpart primary fat32 1MiB 100%
	sudo partprobe $(SD_DISK)
	udevadm settle
	part=$$(lsblk -lnpo NAME $(SD_DISK) | sed -n 2p)
	sudo mkfs.vfat -F 32 -n $(SD_LABEL) $$part
	lsblk -o NAME,SIZE,MODEL,SERIAL,LABEL,MOUNTPOINTS $(SD_DISK)

mount-sd:
	@
	die() { echo "error: $$*" >&2; exit 1; }
	[ -b "$(SD_CARD)" ] || die "no block device with label '$(SD_LABEL)'"
	want=$$(readlink -f $(SD_CARD))
	# every place the card is currently mounted ("|| true": findmnt exits 1 when there are none)
	targets=$$(findmnt -rn -S "$$want" -o TARGET || true)
	if grep -qxF "$(SD_MOUNT)" <<< "$$targets"; then
			echo "$$want already mounted on $(SD_MOUNT)"
	elif [ -n "$$targets" ]; then
			die "$$want is already mounted on $$targets; run: sudo umount $$targets"
	elif mountpoint -q $(SD_MOUNT); then
			die "$(SD_MOUNT) is already in use by $$(findmnt -n -o SOURCE --target $(SD_MOUNT))"
	else
			echo "Mounting $$want on $(SD_MOUNT)"
			sudo mkdir -p $(SD_MOUNT)
			sudo mount $$want $(SD_MOUNT)
	fi

$(CONFIG):
	printf '%s\n' \
		'enable_uart=1' \
		'kernel=u-boot.bin' \
		'arm_64bit=1' \
		'dtoverlay=disable-bt' > $@

copy-firmware: mount-sd config
	sudo cp $(U-BOOT_BUILD)/u-boot.bin $(SD_MOUNT)
	sudo cp $(FIRMWARE_SRC)/boot/bootcode.bin $(SD_MOUNT)
	sudo cp $(FIRMWARE_SRC)/boot/fixup.dat $(SD_MOUNT)
	sudo cp $(FIRMWARE_SRC)/boot/start.elf $(SD_MOUNT)
	sudo cp $(FIRMWARE_SRC)/boot/bcm2710-rpi-3-b-plus.dtb $(SD_MOUNT)
	sudo mkdir -p $(SD_MOUNT)/overlays
	sudo cp $(FIRMWARE_SRC)/boot/overlays/disable-bt.dtbo $(SD_MOUNT)/overlays
	sudo cp $(CONFIG) $(SD_MOUNT)
	sync
	sudo umount $(SD_MOUNT)

run:
	echo "Connecting to serial console on /dev/ttyUSB0"
	tio -l --log-strip --log-file $(U-BOOT_LOG) /dev/ttyUSB0

clean-all: clean-build clean-src clean-run

clean-build:
	@rm -rf $(ROOT_DIR)/build
	@rm -f $(CONFIG)

clean-src:
	@rm -rf $(U-BOOT_SRC)
	@rm -rf $(FIRMWARE_SRC)

clean-run:
	@rm -f $(U-BOOT_LOG)