#!/bin/bash
# Runs inside the build image (Dockerfile). Builds one libtree-sitter-<lang>
# .deb per grammar in grammars.tsv and architecture, plus the
# tree-sitter-grammars metapackage, into /out.
#
#   build_grammars.sh <release_version> <release_build> <archs> [langs]
#
# <archs> is comma-separated; [langs] (comma-separated) limits the build to
# those grammars, for the upstream gate. Everything is built on amd64: the
# parser is generated once, then cross-compiled (a grammar is plain C).
set -euo pipefail

RELEASE_VERSION=$1
RELEASE_BUILD=$2
IFS=',' read -r -a ARCHS <<< "$3"
ONLY=",${4:-},"

MANIFEST=/build/grammars.tsv
WORK=/work
OUT=/out
mkdir -p "$WORK/src" "$OUT"

# The newest grammar ABI every suite's libtree-sitter loads: Ubuntu 24.04 has
# 0.20 and Debian 13 has 0.22, which read ABI 13-14. Grammars that ship an ABI
# 15 parser are regenerated at 14 (Emacs: "version-mismatch: 15" otherwise).
ABI=14

# Not Multi-Arch: same: the Neovim link below names the architecture's own
# library, so two architectures' packages would ship different files at one
# path.
#
# Neovim bundles its own c, lua, vim, vimdoc, query and markdown parsers and
# the queries for them; a parser of another version earlier in 'runtimepath'
# would shadow the bundled one and break Neovim's own highlighting.
NVIM_SKIP=" c lua vim vimdoc query markdown markdown_inline "

triplet() {  # Debian architecture -> multiarch triplet
    case "$1" in
        amd64) echo x86_64-linux-gnu ;;
        arm64) echo aarch64-linux-gnu ;;
        armhf) echo arm-linux-gnueabihf ;;
        armel) echo arm-linux-gnueabi ;;
        i386) echo i386-linux-gnu ;;
        ppc64el) echo powerpc64le-linux-gnu ;;
        s390x) echo s390x-linux-gnu ;;
        riscv64) echo riscv64-linux-gnu ;;
        loong64) echo loongarch64-linux-gnu ;;
        *) echo "unknown architecture $1" >&2; return 1 ;;
    esac
}

toolprefix() {  # the cross toolchain's prefix (i386's compiler is i686-)
    case "$1" in
        i386) echo i686-linux-gnu ;;
        *) triplet "$1" ;;
    esac
}

# Highest GLIBC_x.y symbol version the library needs, for Depends; empty when
# it needs none (a grammar without a scanner calls nothing from libc)
glibc_floor() {
    { "$(toolprefix "$2")-objdump" -T "$1" | grep -o 'GLIBC_[0-9][0-9.]*' || true; } \
        | sed 's/GLIBC_//' | sort -uV | tail -1
}

LIST="$OUT/grammars.list"
: > "$LIST"
META_DEPENDS=()

while IFS=$'\t' read -r lang repo tag subdir rev name; do
    [[ -z "$lang" || "$lang" == \#* ]] && continue
    if [[ "$ONLY" != ",," && "$ONLY" != *",$lang,"* ]]; then
        continue
    fi
    ver="${tag#v}"
    pkg="libtree-sitter-${lang}"
    full="${ver}-${rev}~griffo"
    echo "=== ${pkg} ${full} (${repo}@${tag}/${subdir})"

    # Upstream source at the tag, shared by grammars of one repo (typescript/tsx)
    srcdir="$WORK/src/${repo//\//_}-${tag}"
    if [ ! -d "$srcdir" ]; then
        mkdir -p "$srcdir"
        wget -q -O "$srcdir.tar.gz" "https://github.com/${repo}/archive/refs/tags/${tag}.tar.gz"
        tar -xzf "$srcdir.tar.gz" -C "$srcdir" --strip-components=1
        rm -f "$srcdir.tar.gz"
    fi
    gdir="$srcdir/$subdir"
    [ -f "$gdir/src/parser.c" ] || { echo "no src/parser.c in ${repo}@${tag}/${subdir}"; exit 1; }
    if ls "$gdir/src/"scanner.cc >/dev/null 2>&1; then
        echo "${repo}@${tag}/${subdir} has a C++ scanner, which this build does not handle"; exit 1
    fi

    shipped=$(sed -n 's/^#define LANGUAGE_VERSION \([0-9]*\).*/\1/p' "$gdir/src/parser.c")
    if [ "$shipped" -gt "$ABI" ]; then
        echo "  parser.c is ABI ${shipped}: regenerating at ${ABI} from src/grammar.json"
        (cd "$gdir" && tree-sitter generate --abi "$ABI" src/grammar.json)
    fi
    now=$(sed -n 's/^#define LANGUAGE_VERSION \([0-9]*\).*/\1/p' "$gdir/src/parser.c")
    [ "$now" -le "$ABI" ] || { echo "  still ABI ${now} after regenerating"; exit 1; }

    # Emacs and Neovim look the grammar up by the language name: the library
    # must export tree_sitter_<lang>
    grep -q "tree_sitter_${lang}(void)" "$gdir/src/parser.c" \
        || { echo "  parser.c does not define tree_sitter_${lang}"; exit 1; }

    sources=("$gdir/src/parser.c")
    [ -f "$gdir/src/scanner.c" ] && sources+=("$gdir/src/scanner.c")

    # Queries ship with the grammar or, in multi-grammar repos, at the root
    qdir=""
    if [ -d "$gdir/queries" ]; then qdir="$gdir/queries"
    elif [ -d "$srcdir/queries" ]; then qdir="$srcdir/queries"; fi

    license=""
    for f in LICENSE LICENSE.md LICENSE.txt COPYING; do
        [ -f "$srcdir/$f" ] && { license="$srcdir/$f"; break; }
    done
    [ -n "$license" ] || { echo "  no license file in ${repo}@${tag}"; exit 1; }

    for arch in "${ARCHS[@]}"; do
        tri=$(triplet "$arch")
        tp=$(toolprefix "$arch")
        root="$WORK/pkg/${pkg}_${arch}"
        rm -rf "$root"
        lib="usr/lib/${tri}/${pkg}.so"
        mkdir -p "$root/DEBIAN" "$root/usr/lib/${tri}" "$root/usr/share/doc/${pkg}"

        "${tp}-gcc" -std=c11 -O2 -fPIC -shared -I"$gdir/src" "${sources[@]}" \
            -Wl,-soname,"${pkg}.so" -Wl,-z,relro -o "$root/$lib"
        "${tp}-strip" --strip-unneeded "$root/$lib"
        chmod 0644 "$root/$lib"
        floor=$(glibc_floor "$root/$lib" "$arch")

        if [ -n "$qdir" ]; then
            mkdir -p "$root/usr/share/tree-sitter/${lang}"
            cp -r "$qdir" "$root/usr/share/tree-sitter/${lang}/queries"
        fi
        if [[ "$NVIM_SKIP" != *" ${lang} "* ]]; then
            mkdir -p "$root/usr/share/nvim/site/parser"
            ln -s "/${lib}" "$root/usr/share/nvim/site/parser/${lang}.so"
        fi

        cp "$license" "$root/usr/share/doc/${pkg}/copyright"
        printf '%s (%s) stable; urgency=medium\n\n  * %s grammar %s from https://github.com/%s, built for\n    tree-sitter ABI %s.\n\n -- Dario Griffo <dariogriffo@gmail.com>  %s\n' \
            "$pkg" "$full" "$name" "$tag" "$repo" "$now" "$(date -R)" \
            | gzip -9n > "$root/usr/share/doc/${pkg}/changelog.Debian.gz"

        cat > "$root/DEBIAN/control" <<EOF
Package: ${pkg}
Source: tree-sitter-grammars
Version: ${full}
Architecture: ${arch}
Section: libs
Priority: optional
Maintainer: Dario Griffo <dariogriffo@gmail.com>
Homepage: https://github.com/${repo}
${floor:+Depends: libc6 (>= ${floor})
}Enhances: emacs, neovim
Description: Tree-sitter grammar for ${name}
 The compiled tree-sitter parser for ${name}, from ${repo}
 ${tag}. It is installed as ${pkg}.so in the library path,
 where Emacs's treesit finds it with no configuration, so Emacs's
 tree-sitter major modes for ${name} work as soon as it is installed.
 .
 Built for tree-sitter ABI ${now}, which the libtree-sitter of every
 supported Debian and Ubuntu release loads. The grammar's queries are in
 /usr/share/tree-sitter/${lang}/queries.
EOF
        if [[ "$NVIM_SKIP" != *" ${lang} "* ]]; then
            cat >> "$root/DEBIAN/control" <<EOF
 .
 Neovim finds the parser too, through
 /usr/share/nvim/site/parser/${lang}.so; highlighting there still needs
 queries, such as nvim-treesitter's.
EOF
        fi
        find "$root" -type d -exec chmod 0755 {} +
        dpkg-deb --root-owner-group -Zxz --build "$root" "$OUT/${pkg}_${full}_${arch}.deb" >/dev/null
        echo "  ${arch}: libc6 >= ${floor:-<none>}"
    done

    printf '%s %s %s\n' "$pkg" "$ver" "$rev" >> "$LIST"
    META_DEPENDS+=("${pkg} (>= ${full})")
done < "$MANIFEST"

# The metapackage only when building the whole set
if [[ "$ONLY" == ",," ]]; then
    root="$WORK/pkg/tree-sitter-grammars"
    rm -rf "$root"
    mkdir -p "$root/DEBIAN" "$root/usr/share/doc/tree-sitter-grammars"
    full="${RELEASE_VERSION}-${RELEASE_BUILD}~griffo"
    depends=$(printf '%s, ' "${META_DEPENDS[@]}")
    cat > "$root/DEBIAN/control" <<EOF
Package: tree-sitter-grammars
Version: ${full}
Architecture: all
Section: libs
Priority: optional
Maintainer: Dario Griffo <dariogriffo@gmail.com>
Homepage: https://github.com/dariogriffo/tree-sitter-grammars-debian
Depends: ${depends%, }
Suggests: emacs
Description: Tree-sitter grammars for Emacs's built-in tree-sitter modes
 Installs the compiled tree-sitter grammar of every language Emacs 30
 has a built-in *-ts-mode for, so those modes work with no
 treesit-install-language-grammar and no C compiler.
EOF
    cp /build/LICENSE "$root/usr/share/doc/tree-sitter-grammars/copyright"
    find "$root" -type d -exec chmod 0755 {} +
    dpkg-deb --root-owner-group -Zxz --build "$root" "$OUT/tree-sitter-grammars_${full}_all.deb" >/dev/null
    echo "=== tree-sitter-grammars ${full}"
fi
