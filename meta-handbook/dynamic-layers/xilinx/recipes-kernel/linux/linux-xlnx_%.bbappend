# Applies only when meta-xilinx-core is in bblayers.conf (see conf/layer.conf).
# rt.cfg, ftrace.cfg and kgdb.cfg are in the same directory: add them for a
# validation build, not for a product image.
FILESEXTRAPATHS:prepend := "${THISDIR}/../../../../recipes-kernel/linux/files:"
SRC_URI += "file://debugfs.cfg file://pstore.cfg file://update.cfg"
