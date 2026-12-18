#!/bin/bash
# CEP local development helper
# Usage:
#   ./cep.sh setup                — download the toolchain (once)
#   ./cep.sh build                — build the Docker image (once)
#   ./cep.sh shell [tp1]          — open a shell in a lab directory
#   ./cep.sh make tp1 pgcd        — build a specific target
#   ./cep.sh run  tp1 pgcd        — build and run in QEMU
#   ./cep.sh test tp1             — run verif_etud.sh for a lab
#   ./cep.sh check tp1 [group...] — run the regression checks (checks/run.sh)
set -uo pipefail

PROJECT="$(cd "$(dirname "$0")" && pwd)"
TOOLCHAIN="${CEP_TOOLCHAIN:-$PROJECT/riscv32-cep}"
IMAGE="cep-env"
QEMU="/matieres/3MMCEP/riscv32/bin/qemu-system-riscv32"
# The board's RAM starts at 0x1000 and QEMU makes it 32 KB unless told
# otherwise; common/cep.ld lays the program and its stack out over 512 KB.
QEMU_RAM="512K"

# Toolchain release, for `./cep.sh setup`. Both can be overridden, e.g. to
# install from a copy already on disk:
#   CEP_TOOLCHAIN_URL=file:///path/to/riscv32-cep.tar.gz ./cep.sh setup
TOOLCHAIN_URL="${CEP_TOOLCHAIN_URL:-https://github.com/m871-akram/RISC-V-Assembly-Labs/releases/download/v1.0-toolchain/riscv32-cep.tar.gz}"
TOOLCHAIN_SHA256="${CEP_TOOLCHAIN_SHA256:-16d1d575e331b7a94ba4a0df2efad6d56a4c3201ab9ebb41cb154666437b20da}"

usage() {
    echo "Usage: $0 {setup|build|shell|make|run|test|check} [args]"
    echo "  setup                 download the toolchain from GitHub Releases (681 MB, 1.5 GB unpacked)"
    echo "  build                 build the Docker image"
    echo "  shell [tp1]           open a shell (optionally in a lab dir)"
    echo "  make  <tp> [target]   build a target (e.g. make tp1 pgcd)"
    echo "  run   <tp> <target>   build and run in QEMU, with $QEMU_RAM of RAM"
    echo "  test  <tp>            run the graded tests of a lab (verif_etud.sh)"
    echo "  check <tp> [group...] run the regression checks of a lab (checks/run.sh)"
}

die() { echo "$*" >&2; exit 1; }

need_toolchain() {
    [ -d "$TOOLCHAIN" ] && return
    echo "Toolchain not found at $TOOLCHAIN"
    echo ""
    echo "Options:"
    echo "  1) Download it from GitHub Releases:"
    echo "       ./cep.sh setup"
    echo "  2) Copy it from the ENSIMAG server:"
    echo "       scp -r <login>@ensipcetu.ensimag.fr:/matieres/3MMCEP/riscv32/ $TOOLCHAIN"
    echo "  3) Point to an existing copy:"
    echo "       CEP_TOOLCHAIN=/path/to/riscv32 ./cep.sh <command>"
    exit 1
}

# need_lab DIR: DIR is one of the project's lab directories (it has a Makefile)
need_lab() {
    local re='^[A-Za-z0-9_-]+$'
    if [[ ! "${1:-}" =~ $re ]] || [ ! -f "$PROJECT/$1/Makefile" ]; then
        die "'${1:-}' is not a lab directory; one of: $(cd "$PROJECT" && ls -d */Makefile | cut -d/ -f1 | tr '\n' ' ')"
    fi
}

# need_target NAME: NAME is a plain make target (it goes into a bash -c line)
need_target() {
    local re='^[A-Za-z0-9_.-]+$'
    [[ "${1:-}" =~ $re ]] || die "'${1:-}' is not a make target name"
}

docker_run() {
    TTY_FLAG=$([ -t 0 ] && echo "-it" || echo "-i")
    docker run --platform linux/amd64 --rm $TTY_FLAG \
        -v "$TOOLCHAIN":/matieres/3MMCEP/riscv32 \
        -v "$PROJECT":/work \
        -w "/work/${1:-}" \
        "$IMAGE" "${@:2}"
}

sha256() {
    if command -v sha256sum > /dev/null; then
        sha256sum "$1" | cut -d' ' -f1
    else
        shasum -a 256 "$1" | cut -d' ' -f1
    fi
}

setup() {
    local sum
    if [ -d "$TOOLCHAIN" ]; then
        echo "Toolchain already at $TOOLCHAIN (remove it to download it again)"
        return 0
    fi
    mkdir -p "$(dirname "$TOOLCHAIN")" || exit 1
    # Work next to the destination, so that the final mv is a rename, and move
    # the toolchain into place only once it is complete.
    TMP=$(mktemp -d "$(dirname "$TOOLCHAIN")/.cep-setup.XXXXXX") || exit 1
    trap 'rm -rf "$TMP"' EXIT
    echo "Downloading the CEP toolchain (681 MB, 1.5 GB unpacked)..."
    curl -fL --retry 5 --retry-all-errors -C - -o "$TMP/riscv32-cep.tar.gz" "$TOOLCHAIN_URL" ||
        die "Download failed: $TOOLCHAIN_URL"
    # A retried transfer can stop short and curl still exit 0: check the bytes.
    echo "Checking the archive..."
    sum=$(sha256 "$TMP/riscv32-cep.tar.gz")
    [ "$sum" = "$TOOLCHAIN_SHA256" ] ||
        die "SHA-256 mismatch: got $sum, expected $TOOLCHAIN_SHA256 (incomplete or different file)"
    tar -xzf "$TMP/riscv32-cep.tar.gz" -C "$TMP" || die "Could not unpack the archive"
    [ -x "$TMP/riscv32-cep/bin/qemu-system-riscv32" ] ||
        die "The archive has no riscv32-cep/bin/qemu-system-riscv32"
    mv "$TMP/riscv32-cep" "$TOOLCHAIN" || exit 1
    echo "Toolchain ready at $TOOLCHAIN"
}

case "${1:-}" in
    setup)
        setup
        ;;
    build)
        docker build --platform linux/amd64 -t "$IMAGE" "$PROJECT"
        ;;
    shell)
        need_toolchain
        [ -z "${2:-}" ] || need_lab "$2"
        docker_run "${2:-}" bash
        ;;
    make)
        # ./cep.sh make tp1 pgcd
        need_toolchain
        need_lab "${2:-}"
        [ -z "${3:-}" ] || need_target "$3"
        docker_run "$2" make ${3:+"$3"}
        ;;
    run)
        # ./cep.sh run tp1 pgcd
        need_toolchain
        need_lab "${2:-}"
        need_target "${3:-}"
        docker_run "$2" bash -c "make '$3' && $QEMU -machine cep -nographic -bios none -m $QEMU_RAM -kernel '$3'"
        ;;
    test)
        # ./cep.sh test tp1
        need_toolchain
        need_lab "${2:-}"
        docker_run "$2" ../common/verif_etud.sh
        ;;
    check)
        # ./cep.sh check tp3 [group...]
        need_toolchain
        need_lab "${2:-}"
        docker_run "$2" ../checks/run.sh "${@:3}"
        ;;
    ""|-h|--help|help)
        usage
        ;;
    *)
        usage >&2
        exit 2
        ;;
esac
