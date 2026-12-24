SUMMARY = "Handbook image with the A/B update pieces"
require handbook-image.bb

inherit features_check
REQUIRED_DISTRO_FEATURES = "systemd rauc"

# The A/B partition table of this layer, in files/wic
WKS_FILES = "handbook-ab.wks"

IMAGE_INSTALL:append = " rauc rauc-conf handbook-health handbook-migrate handbook-fwenv \
    handbook-machine-id"
