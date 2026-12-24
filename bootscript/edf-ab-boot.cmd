# A/B slot selection for the uboot backend of RAUC.
# Run from the boot script path of EDF, where devtype and devnum name the boot device.
# The kernel arguments start from /chosen in the device tree, as in edf-linux-boot.cmd.
# bootargs_base, when it is set, adds the parameters of the product.
# The counters are hexadecimal, so keep the RAUC attempt count at 9 or lower.
test -n "${BOOT_ORDER}" || setenv BOOT_ORDER "A B"
test -n "${BOOT_A_LEFT}" || setenv BOOT_A_LEFT 3
test -n "${BOOT_B_LEFT}" || setenv BOOT_B_LEFT 3
test -n "${ab_boot}" || setenv ab_boot 'booti ${kernel_addr_r} - ${fdtcontroladdr}'
setenv ab_done
for s in ${BOOT_ORDER}; do
  if test -z "${ab_done}"; then
    setenv left 0
    if test "${s}" = A; then setenv left ${BOOT_A_LEFT}; fi
    if test "${s}" = B; then setenv left ${BOOT_B_LEFT}; fi
    if itest ${left} -gt 0; then
      if test "${s}" = A; then setexpr BOOT_A_LEFT ${BOOT_A_LEFT} - 1; fi
      if test "${s}" = B; then setexpr BOOT_B_LEFT ${BOOT_B_LEFT} - 1; fi
      if saveenv; then
        echo "Slot ${s}: attempts left before this boot: ${left}"
        if part number ${devtype} ${devnum} root${s} pn; then
          if part uuid ${devtype} ${devnum}:${pn} uuid; then
            if ext4load ${devtype} ${devnum}:${pn} ${kernel_addr_r} /boot/Image; then
              setenv bootargs
              fdt addr -q ${fdtcontroladdr}
              fdt get value bootargs /chosen bootargs
              setenv bootargs "${bootargs} ${bootargs_base} root=PARTUUID=${uuid} rootwait rauc.slot=${s}"
              run ab_boot
            fi
          fi
        fi
        echo "Slot ${s} did not start"
      else
        echo "Environment not saved, no slot is started"
        setenv ab_done 1
      fi
    fi
  fi
done
echo "No slot with attempts left"
