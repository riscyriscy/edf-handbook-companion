SUMMARY = "One machine ID per unit, kept in the U-Boot environment"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COREBASE}/meta/COPYING.MIT;md5=3da9cfbcb788c80a0384361b4de20420"

SRC_URI = "file://handbook-machine-id file://handbook-machine-id.service"
S = "${UNPACKDIR}"

inherit systemd
SYSTEMD_SERVICE:${PN} = "handbook-machine-id.service"
RDEPENDS:${PN} += "handbook-fwenv libubootenv-bin"

do_install() {
    install -d ${D}${bindir} ${D}${systemd_system_unitdir}
    install -m 0755 ${UNPACKDIR}/handbook-machine-id ${D}${bindir}/
    install -m 0644 ${UNPACKDIR}/handbook-machine-id.service ${D}${systemd_system_unitdir}/
}
