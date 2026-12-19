# U-boot

- clone the u-boot repo:

```sh
git clone --depth 1 --branch v2026.10 https://git.u-boot-project.org/u-boot/u-boot.git
```

- config u-boot:

```sh
cd u-boot
make O=build rpi_arm64_defconfig
```

- build u-boot:

```sh
module load arm/gcc-aarch64-glibc/
export CROSS_COMPILE=aarch64-linux-
export ARCH=arm64
cd build
make -j$(nproc)
```
# QEMU

```sh
qemu-system-aarch64 -M raspi3b -kernel build/u-boot.bin -dtb arch/arm/dts/bcm2837-rpi-3-b-plus.dtb -display none -serial null -serial mon:stdio
```

# Raspberry Pi Firmware

- clone the firmware repo:

```sh
git clone --depth=1 --single-branch --branch master https://github.com/raspberrypi/firmware.git
```

