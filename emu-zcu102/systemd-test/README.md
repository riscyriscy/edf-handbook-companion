# Update test with systemd

`../run.py` tests the boot script and RAUC with a small shell init. This test runs the units of
`meta-handbook` under systemd on the same emulated ZCU102, to show what marks a slot good and what
makes the board go back.

    ../build.sh WORK                 # kernel and U-Boot, as for the other test
    ./fetch-systemd.sh WORK          # Ubuntu 24.04 arm64 userland with systemd and RAUC
    ./mkimage.py WORK fixed          # SD card image with releases 1 to 4
    ./run.py WORK                    # ten boots, about 20 minutes

`mkimage.py WORK bundle` makes a second release without `rauc`, the health check and the mark-good
unit. It installs and boots, is never marked good, and the board goes back after three attempts.

The root file system is not an EDF image. The units, scripts, `system.conf` and `fw_env.config` are
the files of the layer. The releases start with an empty machine ID, as a Yocto image does.
`test-driver` and the drop-ins that copy unit output to the console belong to the test. `out/boots.txt` is the output of a run.

`mkimage.py WORK printed DIR` builds one release from another copy of the layer, here `meta-handbook`
of commit 8e5f1dc. Its health check never passes, because a finished oneshot unit without
`RemainAfterExit=yes` is inactive.
