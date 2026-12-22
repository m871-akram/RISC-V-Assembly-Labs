# CEP RISC-V development environment
# Requires the CEP toolchain mounted at /matieres/3MMCEP/riscv32
# See cep.sh for usage

FROM --platform=linux/amd64 ubuntu:22.04@sha256:f8094bc50f643efc04935a4bc01e4050c7e117cfaefc6653c8215aa876f7762f

# gcc/libc6-dev build the context parser (common/parser); list them explicitly
# instead of relying on flex's "Recommends" to pull them in.
# guile-3.0-libs/libpython3.10: without them riscv32-unknown-elf-gdb cannot start.
RUN apt-get update -qq && apt-get install -y \
    make bison flex gawk gcc libc6-dev libmpc3 \
    libglib2.0-0 libpixman-1-0 libepoxy0 \
    libpng16-16 libsdl2-2.0-0 libnuma1 libgbm1 \
    libgtk-3-0 libcairo2 libgdk-pixbuf-2.0-0 libx11-6 \
    libasound2 libpulse0 libaio1 libcurl4 \
    guile-3.0-libs libpython3.10 \
    && rm -rf /var/lib/apt/lists/*

ENV RVDIR=/matieres/3MMCEP/riscv32
ENV PATH="/matieres/3MMCEP/riscv32/bin:$PATH"

WORKDIR /work
