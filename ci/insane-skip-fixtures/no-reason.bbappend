INSANE_SKIP:${PN} += "buildpaths"

# The kernel module is rebuilt on every release and its paths change.

INSANE_SKIP:${PN} += "ldflags"
