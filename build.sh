#!/bin/bash
# Builds the grammar packages into ./out.
#
#   ./build.sh <release_version> <release_build> [archs] [langs]
#
# release_version is the snapshot date (YYYY.MM.DD), which versions the
# tree-sitter-grammars metapackage and names the release; every grammar keeps
# its own upstream version. archs defaults to every architecture the mirror
# serves; langs (comma-separated) builds only those grammars.
set -euo pipefail

RELEASE_VERSION=${1:-}
RELEASE_BUILD=${2:-}
ARCHS=${3:-amd64,arm64,armhf,armel,i386,ppc64el,s390x,riscv64,loong64}
LANGS=${4:-}

if ! [[ "$RELEASE_VERSION" =~ ^[0-9]{4}\.[0-9]{2}\.[0-9]{2}$ ]] || [ -z "$RELEASE_BUILD" ]; then
    echo "Usage: $0 <YYYY.MM.DD> <build> [archs] [langs]"
    echo "Example: $0 2026.11.28 1"
    exit 1
fi

# The CLI that regenerates parsers: our own latest tree-sitter-cli release
CLI_TAG=$(curl -fsSL https://api.github.com/repos/dariogriffo/tree-sitter-cli-debian/releases/latest \
    | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p')
CLI_VER=${CLI_TAG%+*}; CLI_BUILD=${CLI_TAG##*+}
CLI_URL="https://github.com/dariogriffo/tree-sitter-cli-debian/releases/download/${CLI_TAG/+/%2B}/tree-sitter-cli_${CLI_VER}-${CLI_BUILD}.griffo_amd64.deb"
echo "tree-sitter CLI: ${CLI_TAG}"

docker build . -t tree-sitter-grammars-build --build-arg TREE_SITTER_CLI_URL="$CLI_URL"
rm -rf out
mkdir -p out
docker run --rm -v "$PWD/out:/out" tree-sitter-grammars-build \
    "$RELEASE_VERSION" "$RELEASE_BUILD" "$ARCHS" "$LANGS"
ls out
