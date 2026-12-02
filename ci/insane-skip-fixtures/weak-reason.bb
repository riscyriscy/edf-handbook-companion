SUMMARY = "Recipe whose skip has no useful reason"
# TODO write the reason
INSANE_SKIP:${PN} = "already-stripped"
INSANE_SKIP:${PN}-dev = "dev-so"   # needed
