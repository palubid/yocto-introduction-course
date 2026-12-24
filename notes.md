## U-boot Setup

- clone the u-boot repo:

```sh
git clone --depth 1 --branch v2026.10 https://git.u-boot-project.org/u-boot/u-boot.git
```

- config u-boot (Raspberry Pi 3 B+):

```sh
module load arm/gcc-aarch64-glibc/stable-2026.08-1
make -C u-boot O=build rpi_3_b_plus_defconfig
```

- build u-boot:

```sh
make -C build CROSS_COMPILE=aarch64-linux- ARCH=arm -j$(nproc)
```

`make u-boot-build` does both steps; `make clone-repos` clones the u-boot and firmware repos.

## Raspberry Pi Firmware Setup

- clone the firmware repo:

```sh
git clone --depth=1 --single-branch --branch master https://github.com/raspberrypi/firmware.git
```

`make config` generates `config.txt`:

```sh
cat > config.txt << 'EOF'
enable_uart=1
kernel=u-boot.bin
arm_64bit=1
dtoverlay=disable-bt
EOF
```

## SD-Card Setup

`make format-sd` (default `SD_DISK=/dev/sdf`, override with `make format-sd SD_DISK=/dev/sdX`).
It refuses to run unless the device is a removable whole disk, has no mounted partitions
and is at most 32 GB, then asks to type the device name before erasing it.

```sh
sudo wipefs -a /dev/sdX             # Clear existing signatures
sudo parted -s /dev/sdX mklabel msdos mkpart primary fat32 1MiB 100%
sudo partprobe /dev/sdX
udevadm settle
sudo mkfs.vfat -F 32 -n rpi-boot /dev/sdX1
```

`make mount-sd` mounts the partition labeled `rpi-boot` on `/mnt/sdcard`
(fails if it is already mounted elsewhere or the mount point is in use):

```sh
sudo mkdir -p /mnt/sdcard
sudo mount /dev/disk/by-label/rpi-boot /mnt/sdcard
```

`make copy-firmware` (depends on `mount-sd` and `config`) copies the boot files and unmounts the card:

```sh
sudo cp build/u-boot.bin /mnt/sdcard
sudo cp firmware/boot/{bootcode.bin,fixup.dat,start.elf,bcm2710-rpi-3-b-plus.dtb} /mnt/sdcard
sudo mkdir -p /mnt/sdcard/overlays
sudo cp firmware/boot/overlays/disable-bt.dtbo /mnt/sdcard/overlays
sudo cp config.txt /mnt/sdcard
sync
sudo umount /mnt/sdcard
```

## Serial Console

`make run` opens the console on `/dev/ttyUSB0` and logs to `uboot.log`:

```sh
tio --log-file uboot.log /dev/ttyUSB0
```

## Make Targets

| Target          | Description                                                  |
|-----------------|--------------------------------------------------------------|
| `all`           | `clone-repos`, `u-boot-build`, `copy-firmware`               |
| `clone-repos`   | Clone u-boot (`v2026.10`) and Raspberry Pi firmware (`master`) |
| `u-boot-build`  | Configure and build u-boot into `build/`                     |
| `config`        | Generate `config.txt`                                        |
| `format-sd`     | Partition and format the SD card                             |
| `mount-sd`      | Mount the SD card on `/mnt/sdcard`                           |
| `copy-firmware` | Copy u-boot, firmware and `config.txt` to the SD card        |
| `run`           | Connect to the serial console                                |
| `clean-build`   | Remove `build/` and `config.txt`                             |
| `clean-src`     | Remove the cloned `u-boot/` and `firmware/`                  |
| `clean-run`     | Remove `uboot.log`                                           |
| `clean-all`     | All of the `clean-*` targets                                 |

