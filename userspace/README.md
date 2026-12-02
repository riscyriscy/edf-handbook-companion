# userspace

Examples for the sections "Reading the live device tree" and "Using peripherals from a program" in Chapter 6 of The Embedded AMD EDF Handbook. All of them ran in QEMU with the machine `virt` and Linux 6.8.12, so the device names are those of that machine and not those of an AMD device.

| Directory | Content |
|---|---|
| dt | Board file `sensorfw.dts`, chip file `virt-soc.dtsi`, the variant `sensorfw-nortc.dts`, and `build.sh`, which compiles a board file with `cpp` and `dtc`. |
| live | `run.sh` boots a kernel with a blob and an initramfs whose `init` reads `/proc/device-tree`, the bus, `/proc/interrupts`, and `pinctrl-handles`, `pins` and `clk_summary` in debugfs. |
| uart | `uart_frames.c` reads frames from a serial port in raw mode. `run.sh` runs it on a pair of pseudo terminals made with `socat`. |
| gpio | `gpio_line.c` drives and reads one GPIO line through `/dev/gpiochipN`. `run.sh` runs it in QEMU. |

Needs: `qemu-system-aarch64`, `aarch64-linux-gnu-gcc`, `dtc`, `cpio`, a BusyBox binary built static for arm64, a Linux 6.8 `Image` for arm64 with devtmpfs, debugfs, pinctrl-single, PL011, PL031 and PL061 built in, and for `build.sh` a Linux source tree in `LINUX_SRC`.
