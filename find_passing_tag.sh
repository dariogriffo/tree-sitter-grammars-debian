#!/bin/bash
# Finds the newest upstream tag of one grammar that passes the Emacs gate on
# every suite, trying tags newest first, and prints "<lang> <tag>".
#
#   ./find_passing_tag.sh <lang> [max-tries] [below-tag]
#
# Needs a full amd64 build in ./out (the other grammars: php-ts-mode, for one,
# also loads html, css, javascript, jsdoc and phpdoc). Only <lang> is rebuilt,
# in a scratch copy; grammars.tsv is not changed.
set -euo pipefail

LANG_=$1
MAX=${2:-8}
BELOW=${3:-}
repo=$(awk -F'\t' -v l="$LANG_" '$1 == l {print $2}' grammars.tsv)
[ -n "$repo" ] || { echo "no $LANG_ in grammars.tsv"; exit 1; }

mapfile -t tags < <(git ls-remote --tags --refs "https://github.com/${repo}.git" \
    | sed 's|.*refs/tags/||' | grep -E '^v?[0-9]+\.[0-9]+(\.[0-9]+)?$' | sort -rV)
if [ -n "$BELOW" ]; then
    mapfile -t tags < <(printf '%s\n' "${tags[@]}" | awk -v b="$BELOW" 'f; $0 == b {f=1}')
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
for tag in "${tags[@]:0:$MAX}"; do
    echo "--- ${LANG_} ${tag}"
    rm -rf "$work/repo" "$work/debs"
    mkdir -p "$work/repo" "$work/debs"
    cp -r Dockerfile build.sh build_grammars.sh LICENSE "$work/repo/"
    awk -F'\t' -v OFS='\t' -v l="$LANG_" -v t="$tag" '$1 == l {$3 = t} {print}' \
        grammars.tsv > "$work/repo/grammars.tsv"
    if ! (cd "$work/repo" && ./build.sh 2026.01.01 1 amd64 "$LANG_" >/dev/null 2>&1); then
        echo "    build failed"; continue
    fi
    cp out/libtree-sitter-*_amd64.deb "$work/debs/"
    rm -f "$work/debs/libtree-sitter-${LANG_}_"*
    cp "$work/repo/out/"*.deb "$work/debs/"
    if test/run_tests.sh "$work/debs" "$LANG_" | grep -E 'RESULT'; then
        echo "PASSING ${LANG_} ${tag}"
        exit 0
    fi
done
echo "NONE ${LANG_} (tried ${MAX})"
exit 1
