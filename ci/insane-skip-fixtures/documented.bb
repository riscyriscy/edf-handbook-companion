SUMMARY = "Vendor library that ships as a binary"
LICENSE = "CLOSED"
# Vendor binary, no sources
# and no GNU_HASH section.
INSANE_SKIP:${PN} += "ldflags"
INSANE_SKIP:${PN}-dev += "dev-elf"   # the link time symlink points into the vendor directory
