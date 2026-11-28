#!/usr/bin/env bash
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

sudo apt-get update -y
sudo apt-get install -y --no-install-recommends \
  ack antlr3 asciidoc autoconf automake autopoint binutils bison build-essential \
  bzip2 ca-certificates ccache clang cmake cpio curl device-tree-compiler \
  dos2unix file flex g++-multilib gawk gcc-multilib genisoimage gettext git \
  gperf haveged help2man intltool jq lib32gcc-s1 libc6-dev-i386 libelf-dev \
  libglib2.0-dev libgmp3-dev libltdl-dev libmpc-dev libmpfr-dev libncurses-dev \
  libpython3-dev libreadline-dev libssl-dev libtool libyaml-dev lld llvm \
  ninja-build p7zip-full patch pkgconf python3 python3-dev python3-docutils \
  python3-pip python3-ply python3-pyelftools python3-setuptools qemu-utils \
  re2c rsync squashfs-tools swig texinfo unzip wget xmlto xxd xz-utils \
  zlib1g-dev zstd
