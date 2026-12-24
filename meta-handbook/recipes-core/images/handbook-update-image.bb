SUMMARY = "Handbook image with the A/B update pieces"
require handbook-image.bb

inherit features_check
REQUIRED_DISTRO_FEATURES = "systemd rauc"

# The A/B partition table of this layer, in files/wic
WKS_FILES = "handbook-ab.wks"

IMAGE_INSTALL:append = " rauc rauc-conf handbook-health handbook-migrate handbook-fwenv \
    handbook-machine-id"

# SSH host keys live on the data partition, so an update does not change them (chapter 17)
ROOTFS_POSTPROCESS_COMMAND += "handbook_ssh_host_keys"
handbook_ssh_host_keys () {
    for f in sshd_config sshd_config_readonly; do
        sed -i 's,^HostKey .*/,HostKey /data/ssh/,' ${IMAGE_ROOTFS}${sysconfdir}/ssh/$f
    done
    install -d ${IMAGE_ROOTFS}${sysconfdir}/systemd/system/sshdgenkeys.service.d
    printf '[Unit]\nRequiresMountsFor=/data\n' \
        > ${IMAGE_ROOTFS}${sysconfdir}/systemd/system/sshdgenkeys.service.d/10-handbook-data.conf
}
