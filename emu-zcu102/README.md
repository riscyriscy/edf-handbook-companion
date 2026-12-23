# emu-zcu102

The A/B update design of the book on the QEMU machine `xlnx-zcu102` (Chapters 8, 12 and 17). linux-xlnx and u-boot-xlnx are built from the revisions that EDF 26.11 pins. The boot script, `system.conf` and `fw_env.config` are those of this repository, with the compatible string of `system.conf` changed. This is not an EDF image: the userland is Ubuntu 24.04 arm64 packages, and no FSBL, PMU firmware or TF-A runs.

## Run

Ubuntu 24.04 host with about 8 GB of free disk. The packages are listed at the top of `build.sh`.

```
bash build.sh WORK              # fetch, build, make the SD card image
python3 run.py WORK 1 6         # six boots: update, update, three failed boots, fallback
python3 debug/kgdb.py WORK      # ftrace and a kgdb session over the second UART
```

`run.py WORK 1 6` starts from the card image as `build.sh` left it. The boots share that image, so run them in order. A range such as `run.py WORK 3 5` continues from the state of the earlier boots.

## Files

| File | Purpose |
|---|---|
| `build.sh`, `fetch-userland.sh`, `mkroot.py`, `mkimage.py` | Kernel, U-Boot, userland, test keys, bundles and SD card image |
| `slot-init` | `init` of the slots: mounts, prints the slot and the U-Boot variables, marks the slot good or not, installs the next bundle |
| `u-boot-qemu.patch` | Two changes that only the emulator needs: the boot mode, and power management calls without PMU firmware |
| `zcu102-emu.dts` | Device tree of the runs: one Cortex-A53, two UARTs, RTC, SD controller, fixed clocks |
| `debug/` | `init` and GDB commands for the ftrace and kgdb session |
| `systemd-test/` | The units of `meta-handbook` under systemd: what marks a slot good and what makes the board go back |
| `out/` | Excerpts of the captured runs, as quoted in the book |

The keys that `mkimage.py` generates are for testing only.
