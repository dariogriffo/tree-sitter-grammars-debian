#!/bin/bash
# Moves grammars.tsv to newer upstream tags, but only the ones that pass the
# Emacs gate on every suite. A newer tag that fails stays out (and is tried
# again next week); the grammar keeps its last passing tag.
#
#   ./check_upstream.sh            # updates grammars.tsv in place
#
# Prints "BUMP <lang> <old> -> <new>" and "HOLD <lang> <new> (<why>)" lines,
# and exits 0 whether or not anything moved; `git diff` says what did.
set -euo pipefail

declare -A NEWTAG=()
while IFS=$'\t' read -r lang repo tag subdir rev name; do
    [[ -z "$lang" || "$lang" == \#* ]] && continue
    newest=$(git ls-remote --tags --refs "https://github.com/${repo}.git" \
        | sed 's|.*refs/tags/||' | grep -E '^v?[0-9]+\.[0-9]+(\.[0-9]+)?$' | sort -V | tail -1)
    [ -n "$newest" ] || { echo "WARN  ${lang}: no release tags in ${repo}"; continue; }
    # Only forward: sort -V puts the higher one last
    if [ "$newest" != "$tag" ] && [ "$(printf '%s\n%s\n' "$tag" "$newest" | sort -V | tail -1)" = "$newest" ]; then
        NEWTAG[$lang]=$newest
        echo "NEW   ${lang}: ${tag} -> ${newest}"
    fi
done < grammars.tsv

if [ ${#NEWTAG[@]} -eq 0 ]; then
    echo "Every grammar is at its newest tag."
    exit 0
fi

# Build the whole set for amd64 with every candidate in, and test it
cp grammars.tsv grammars.tsv.orig
trap 'mv -f grammars.tsv.orig grammars.tsv 2>/dev/null || true' ERR
for lang in "${!NEWTAG[@]}"; do
    awk -F'\t' -v OFS='\t' -v l="$lang" -v t="${NEWTAG[$lang]}" \
        '$1 == l {$3 = t; $5 = 1} {print}' grammars.tsv > grammars.tsv.new
    mv grammars.tsv.new grammars.tsv
done
./build.sh "$(date -u +%Y.%m.%d)" 1 amd64 || { echo "The candidate build failed"; mv grammars.tsv.orig grammars.tsv; exit 1; }
test/run_tests.sh out || true

# Keep each candidate that passed everywhere; put the others back
mv grammars.tsv.orig grammars.tsv
suites=$(cut -d' ' -f1 out/results.txt | sort -u | wc -l)
for lang in "${!NEWTAG[@]}"; do
    passes=$(awk -v l="$lang" '$2 == l && $3 == "PASS"' out/results.txt | wc -l)
    if [ "$suites" -gt 0 ] && [ "$passes" -eq "$suites" ]; then
        old=$(awk -F'\t' -v l="$lang" '$1 == l {print $3}' grammars.tsv)
        awk -F'\t' -v OFS='\t' -v l="$lang" -v t="${NEWTAG[$lang]}" \
            '$1 == l {$3 = t; $5 = 1} {print}' grammars.tsv > grammars.tsv.new
        mv grammars.tsv.new grammars.tsv
        echo "BUMP  ${lang} ${old} -> ${NEWTAG[$lang]}"
    else
        why=$(awk -v l="$lang" '$2 == l && $3 == "FAIL" {$2 = ""; $3 = ""; print; exit}' out/results.txt)
        echo "HOLD  ${lang} ${NEWTAG[$lang]} (${why:-no result})"
    fi
done
