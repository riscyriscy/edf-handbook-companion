SUMMARY = "RAUC bundle that carries the handbook root file system"
inherit bundle features_check
REQUIRED_DISTRO_FEATURES = "systemd rauc"

RAUC_BUNDLE_FORMAT = "verity"
RAUC_BUNDLE_COMPATIBLE = "handbook-vpk120"
RAUC_BUNDLE_VERSION = "2026.11.2"
RAUC_BUNDLE_SLOTS = "rootfs"
RAUC_SLOT_rootfs = "handbook-update-image"
RAUC_SLOT_rootfs[fstype] = "ext4"

RAUC_KEY_FILE = "/etc/handbook-pki/dev.key.pem"
RAUC_CERT_FILE = "/etc/handbook-pki/dev.cert.pem"
