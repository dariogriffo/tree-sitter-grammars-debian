#!/bin/bash
# The Emacs gate: install the amd64 grammar packages from <deb-dir> in each
# suite that ships an Emacs with tree-sitter, and run test/check.el there.
#
#   test/run_tests.sh <deb-dir> [langs]
#
# Prints check.el's RESULT lines prefixed with the suite, and writes them to
# <deb-dir>/results.txt. Exits 1 when any grammar fails on any suite.
set -uo pipefail

DEBS=$(cd "$1" && pwd)
LANGS=${2:-}
HERE=$(cd "$(dirname "$0")" && pwd)

# Emacs 29.3 on libtree-sitter 0.20 (the oldest), 30.1 on 0.22, 30.2 on 0.26
SUITES=("ubuntu:24.04" "debian:trixie" "debian:sid")

: > "$DEBS/results.txt"
status=0
for image in "${SUITES[@]}"; do
    suite=${image#*:}
    echo "=== ${image}"
    out=$(docker run --rm -v "$DEBS:/debs:ro" -v "$HERE:/test:ro" "$image" bash -c '
        set -e
        export DEBIAN_FRONTEND=noninteractive
        apt-get update -qq >/dev/null
        apt-get install -y -qq --no-install-recommends emacs-nox >/dev/null
        apt-get install -y -qq --no-install-recommends /debs/libtree-sitter-*_amd64.deb >/dev/null
        cp -r /test/samples /tmp/samples   # writable: the test indents them
        emacs -Q --batch -l /test/check.el /tmp/samples '"${LANGS//,/ }"' 2>&1' 2>&1)
    rc=$?
    printf '%s\n' "$out" | grep -E '^(Emacs|RESULT)' || printf '%s\n' "$out" | tail -20
    printf '%s\n' "$out" | sed -n "s/^RESULT /${suite} /p" >> "$DEBS/results.txt"
    [ "$rc" -eq 0 ] || status=1
done
exit $status
