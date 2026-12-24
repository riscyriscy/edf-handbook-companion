SUMMARY = "Real time core firmware and its start script for remoteproc"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COREBASE}/meta/COPYING.MIT;md5=3da9cfbcb788c80a0384361b4de20420"

# handbook-rpu0.elf in files/ is a test fixture. A product replaces it with the artifact of its RPU build,
# pinned by checksum in SRC_URI.
SRC_URI = "file://handbook-rpu0.elf file://handbook-rpu file://handbook-rpu.service"
S = "${UNPACKDIR}"

inherit systemd
SYSTEMD_SERVICE:${PN} = "handbook-rpu.service"

PACKAGE_ARCH = "${MACHINE_ARCH}"
# The ELF file runs on the R5F, so its architecture differs from the Cortex-A target of the package.
INSANE_SKIP:${PN} += "arch"
# Ship the file as the RPU project built it. The strip tool of the target is for another processor.
INHIBIT_PACKAGE_STRIP = "1"
INHIBIT_PACKAGE_DEBUG_SPLIT = "1"
INHIBIT_SYSROOT_STRIP = "1"

do_install() {
    install -d ${D}${nonarch_base_libdir}/firmware ${D}${bindir} ${D}${systemd_system_unitdir}
    install -m 0644 ${UNPACKDIR}/handbook-rpu0.elf ${D}${nonarch_base_libdir}/firmware/
    install -m 0755 ${UNPACKDIR}/handbook-rpu ${D}${bindir}/
    install -m 0644 ${UNPACKDIR}/handbook-rpu.service ${D}${systemd_system_unitdir}/
}

FILES:${PN} += "${nonarch_base_libdir}/firmware"
