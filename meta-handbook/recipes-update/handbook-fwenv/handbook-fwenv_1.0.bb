SUMMARY = "fw_env.config that points fw_printenv and fw_setenv at the U-Boot environment"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COREBASE}/meta/COPYING.MIT;md5=3da9cfbcb788c80a0384361b4de20420"

SRC_URI = "file://fw_env.config"
S = "${UNPACKDIR}"

# The file differs by machine, so the package is built per machine
PACKAGE_ARCH = "${MACHINE_ARCH}"
RDEPENDS:${PN} += "libubootenv-bin"

do_install() {
    install -d ${D}${sysconfdir}
    install -m 0644 ${UNPACKDIR}/fw_env.config ${D}${sysconfdir}/
}
