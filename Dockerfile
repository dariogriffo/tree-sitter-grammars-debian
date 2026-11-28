# Build image: Debian 13 with a cross compiler for every architecture the
# mirror serves, and the tree-sitter CLI from tree-sitter-cli-debian (used
# only to regenerate parsers at an older ABI).
FROM debian:trixie

ARG TREE_SITTER_CLI_URL

RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates wget xz-utils dpkg-dev gcc libc6-dev binutils \
        gcc-aarch64-linux-gnu gcc-arm-linux-gnueabihf gcc-arm-linux-gnueabi \
        gcc-i686-linux-gnu gcc-powerpc64le-linux-gnu gcc-s390x-linux-gnu \
        gcc-riscv64-linux-gnu gcc-loongarch64-linux-gnu \
        libc6-dev-arm64-cross libc6-dev-armhf-cross libc6-dev-armel-cross \
        libc6-dev-i386-cross libc6-dev-ppc64el-cross libc6-dev-s390x-cross \
        libc6-dev-riscv64-cross libc6-dev-loong64-cross \
    && x86_64-linux-gnu-gcc --version >/dev/null
RUN wget -q -O /tmp/tree-sitter-cli.deb "$TREE_SITTER_CLI_URL" \
    && apt-get install -y --no-install-recommends /tmp/tree-sitter-cli.deb \
    && rm -f /tmp/tree-sitter-cli.deb && rm -rf /var/lib/apt/lists/* \
    && tree-sitter --version

COPY grammars.tsv build_grammars.sh LICENSE /build/
ENTRYPOINT ["/build/build_grammars.sh"]
