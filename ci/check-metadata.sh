#!/bin/bash
# Metadata checks that need no compile. Run inside an initialised build directory.
# Usage: check-metadata.sh <image recipe> <expected package> [<expected package> ...]
set -u
image=$1; shift
fail=0
check() {  # check <description> <command...>
    local what=$1; shift
    if "$@" >/dev/null 2>&1; then echo "PASS  $what"
    else echo "FAIL  $what"; fail=$((fail+1)); fi
}
# has <variable> <word>: the variable can be read and one of its words is <word>
# or starts with "<word>.", as wic.xz does for wic.
has() {
    local value word
    value=$(bitbake-getvar -r "$image" --value "$1") || return 1
    for word in $value; do
        case $word in "$2"|"$2".*) return 0;; esac
    done
    return 1
}
no_debug_features() {
    local value word
    value=$(bitbake-getvar -r "$image" --value IMAGE_FEATURES) || return 1
    for word in $value; do
        case $word in
            allow-empty-password|empty-root-password) return 1;;
            allow-root-login|post-install-logging) return 1;;
        esac
    done
}
check "all recipes parse"                      bitbake -p
check "image recipe resolves"                  bitbake -g "$image"
for pkg in "$@"; do
    check "IMAGE_INSTALL names $pkg"           has IMAGE_INSTALL "$pkg"
done
check "no debug image features"                no_debug_features
check "image has a wic output"                 has IMAGE_FSTYPES wic
check "layer series match" \
    bash -c "! bitbake -p 2>&1 | grep -q 'not compatible with the core layer'"
echo "failures: $fail"
exit $fail
