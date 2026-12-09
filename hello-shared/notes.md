
# Module 1 Assignment Notes

* Toolchain used: [Bootlin: aarch64--glibc--stable-2026.08-1](https://toolchains.bootlin.com/downloads/releases/toolchains/aarch64/tarballs/aarch64--glibc--stable-2026.08-1.tar.xz) 

### Building for Raspberry Pi 3

```sh
make
```

The executable and shared library are in `build-rpi3/hello` and
`build-rpi3/libmessage.so`. Copy both to the Pi and run from their directory
with `LD_LIBRARY_PATH=. ./hello`.


- **Q1**: *Which compiler option produces position-independent code, and why is it used for shared-library objects?*
  - **A1**: `-fPIC` produces position-independent code and is required for shared libraries so that the code can be loaded at any address in memory
- **Q2**: *Why does successfully compiling on your Linux PC not imply that the resulting program can run on that PC?*
  - **A2**: successfully compiling on x86 PC does not imply that the resulting program can run on that PC because it is cross-compiled for Arm AARCH64 Instruction Set Architecture (ISA)

---

### Inspecting the dynamic linkage

*Which NEEDED entry in hello records its dependency on your library?*

```sh
  $ make check_dependencies
  aarch64-linux-readelf -d build-rpi3/hello | grep NEEDED
    0x0000000000000001 (NEEDED)             Shared library: [libmessage.so]
    0x0000000000000001 (NEEDED)             Shared library: [libc.so.6]
```

  - the entry is `(NEEDED) Shared library: [libmessage.so]`

*Where is print_message undefined, and where is it defined?*

```sh
$ aarch64-linux-readelf -W --dyn-syms build-rpi3/hello build-rpi3/libmessage.so | grep -E '^File:|print_message|Ndx'
File: build-rpi3/hello
     6: 0000000000000000     0 FUNC    GLOBAL DEFAULT  UND print_message
File: build-rpi3/libmessage.so
     8: 00000000000005c4    32 FUNC    GLOBAL DEFAULT   11 print_message
```

  - `print_message` is undefined in the `hello` ELF. (In the Ndx column, UND means undefined) 
  - `print_message` is defined in `libmessage.so`. (A numeric section index means the symbol is defined in that section)


*Which library supplies the C output routine used by message.c?*

```sh
$ aarch64-linux-readelf -dW build-rpi3/libmessage.so | grep NEEDED
 0x0000000000000001 (NEEDED)             Shared library: [libc.so.6]
$ aarch64-linux-readelf -W --dyn-syms build-rpi3/libmessage.so | grep -E ' (printf|puts)(@|$)'
     6: 0000000000000000     0 FUNC    GLOBAL DEFAULT  UND puts@GLIBC_2.17 (2)
```

  - `libc.so.6` (glibc) supplies the printf function, but GCC can turn the `printf` input (fixed string with a trailing newline) into a `puts` call.

*How will the runtime dynamic loader find libmessage.so after the two files are copied to another machine?*

For each `NEEDED` entry in `hello`, the runtime dynamic loader searches `LD_LIBRARY_PATH` in addition to the default system library directories (`/lib` and `/usr/lib`). The libraries are not installed system-wide, and are stored in the executable's directory. Running `LD_LIBRARY_PATH=. ./hello` from the executable's directory will allow the runtime dynamic linker to find the library from the executable's directory. The binary can be executed from any path provided that the shared library directory containing `libmessage.so` is added to `LD_LIBRARY_PATH`.

### Problems encountered

I attempted to run the executable on a Raspberry Pi 5 Model B Rev 1.1, but the program
crashed with a segmentation fault `SIGSEGV`. A Google search provided the answer in a similar issue:
[RPI3 vs RPI5 cross compiled binary issue](https://github.com/denoland/deno/issues/36282#issuecomment-5068485441)

I confirmed the page size on the RPI5 using `getconf PAGESIZE`, which returned `16384`. 

I confirmed the segment alignment of the binaries using `for f in build-rpi5/hello build-rpi5/libmessage.so; do echo "$f:"; aarch64-linux-readelf -lW $f | grep -E 'LOAD|Type'; done` which returned:
```
build-rpi5/hello:
  Type           Offset   VirtAddr           PhysAddr           FileSiz  MemSiz   Flg Align
  LOAD           0x000000 0x0000000000000000 0x0000000000000000 0x0008d4 0x0008d4 R E 0x1000
  LOAD           0x000d70 0x0000000000001d70 0x0000000000001d70 0x0002a0 0x0002a8 RW  0x1000
build-rpi5/libmessage.so:
  Type           Offset   VirtAddr           PhysAddr           FileSiz  MemSiz   Flg Align
  LOAD           0x000000 0x0000000000000000 0x0000000000000000 0x0006f4 0x0006f4 R E 0x1000
  LOAD           0x000da8 0x0000000000001da8 0x0000000000001da8 0x000260 0x000268 RW  0x1000
```

The Align field confirms the binaries were compiled with 4K page alignment. 

The fix for the RPI5 was to link both the library and the program with `-Wl,-z,max-page-size=0x4000`, (16 KB block alignment), so that the executable runs on kernels with 4 KB or 16 KB. I added the `PAGE_FLAGS` option to conditionally build for the RPI5 with `RPI=5 make` and confirmed the binary runs on both the RPI3 & RPI5.

### Execution on Raspberry Pi 5
```sh
➜  fastfetch --logo none -s os:host
OS: Debian GNU/Linux 13 (trixie) aarch64
Host: Raspberry Pi 5 Model B Rev 1.1

➜  ls build-rpi5
hello  libmessage.so  main.d  main.o  message.d  message.o

➜  cd build-rpi5 && LD_LIBRARY_PATH=. ./hello
Hello from a shared library!
```

### Execution on Raspberry Pi 3

```sh
$ fastfetch --logo none -s os:host
OS: Debian GNU/Linux 13 (trixie) aarch64
Host: Raspberry Pi 3 Model B Plus Rev 1.3

$ ls build-rpi3
hello  libmessage.so  main.d  main.o  message.d  message.o

$ cd build-rpi3 && LD_LIBRARY_PATH=. ./hello
Hello from a shared library!
```

