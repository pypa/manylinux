#!/bin/bash
# Top-level build script called from Dockerfile

# Stop at any error, show all commands
set -exuo pipefail

# Get script directory
MY_DIR=$(dirname "${BASH_SOURCE[0]}")

# Get build utilities
# shellcheck source-path=SCRIPTDIR
source "${MY_DIR}/build_utils.sh"
# shellcheck disable=SC1091
source /tmp/sysroot/opt/git-build.env

# setup clang
case "${BASE_POLICY}-${AUDITWHEEL_ARCH}" in
	manylinux-armv7l) TARGET_TRIPLE=armv7-unknown-linux-gnueabihf;;
	musllinux-armv7l) TARGET_TRIPLE=armv7-alpine-linux-musleabihf;;
	manylinux-ppc64le) TARGET_TRIPLE=powerpc64le-unknown-linux-gnu;;
	musllinux-ppc64le) TARGET_TRIPLE=powerpc64le-alpine-linux-musl;;
	manylinux-*) TARGET_TRIPLE=${AUDITWHEEL_ARCH}-unknown-linux-gnu;;
	musllinux-*) TARGET_TRIPLE=${AUDITWHEEL_ARCH}-alpine-linux-musl;;
esac
case "${BASE_POLICY}-${AUDITWHEEL_ARCH}" in
	*-riscv64) M_ARCH="-march=rv64gc";;
	*-x86_64) M_ARCH="-march=x86-64";;
	*-armv7l) M_ARCH="-march=armv7a";;
	manylinux-i686) M_ARCH="-march=k8 -mtune=generic";;  # same as gcc manylinux2014 / manylinux_2_28
	musllinux-i686) M_ARCH="-march=pentium-m -mtune=generic";;  # same as gcc musllinux_1_2
esac
# --gcc-triple=${GCC_TRIPLE}
cat<<EOF >"/tmp/${AUDITWHEEL_PLAT}.cfg"
	-target ${TARGET_TRIPLE}
	${M_ARCH:-}
	--gcc-toolchain=/tmp/sysroot${DEVTOOLSET_ROOTPATH:-}/usr
	--gcc-triple=${GCC_TRIPLE}
	--sysroot=/tmp/sysroot
EOF
export PATH="/opt/clang/bin:${PATH}"

# setup rust
case "${BASE_POLICY}-${AUDITWHEEL_ARCH}" in
	musllinux-armv7l) RUST_TARGETS=armv7-unknown-linux-musleabihf;;
	musllinux-ppc64le) RUST_TARGETS=powerpc64le-unknown-linux-musl;;
	manylinux-riscv64) RUST_TARGETS=riscv64gc-unknown-linux-gnu;;
	musllinux-riscv64) RUST_TARGETS=riscv64gc-unknown-linux-musl;;
	manylinux-*) RUST_TARGETS=${TARGET_TRIPLE};;
	musllinux-*) RUST_TARGETS=${AUDITWHEEL_ARCH}-unknown-linux-musl;;
esac
rustup target add "${RUST_TARGETS}"
export RUST_TARGETS
RUST_HOST_TUPLE=$(rustc --print host-tuple)
if [ "${RUST_TARGETS}" != "${RUST_HOST_TUPLE}" ]; then
	cat<<EOF >"${CARGO_HOME}/config.toml"
[target.${RUST_HOST_TUPLE}]
linker = "gcc"
EOF
fi

if [ "${BASE_POLICY}" == "musllinux" ]; then
	export NO_REGEX=NeedsStartEnd
fi

if [ "${AUDITWHEEL_POLICY}" == "manylinux2014" ]; then
	export NO_UNCOMPRESS2=1
	CSPRNG_METHOD=urandom
	# workaround build issue when openssl gets included
	# git provides its own implementation of ctypes which conflicts
	# with the one in CentOS 7. Just use the one from git.
	echo "" > /usr/include/ctype.h
else
	CSPRNG_METHOD=getrandom
fi

# Install newest git
fetch_source "${GIT_ROOT}.tar.gz" "${GIT_DOWNLOAD_URL}" "${GIT_HASH}"
tar -xzf "${GIT_ROOT}.tar.gz"
pushd "${GIT_ROOT}"
make install \
	prefix=/usr/local \
	NO_GETTEXT=1 \
	NO_TCLTK=1 \
	INSTALL_SYMLINKS=1 \
	INSTALL_STRIP=-s \
	DESTDIR=/manylinux-rootfs \
	CSPRNG_METHOD=${CSPRNG_METHOD} \
	CC=clang \
	AR=llvm-ar \
	RANLIB=llvm-ranlib \
	HOST_CPU="${AUDITWHEEL_ARCH}" \
	CPPFLAGS="--config=/tmp/${AUDITWHEEL_PLAT}.cfg ${MANYLINUX_CPPFLAGS}" \
	CFLAGS="--config=/tmp/${AUDITWHEEL_PLAT}.cfg ${MANYLINUX_CFLAGS}" \
	LDFLAGS="--config=/tmp/${AUDITWHEEL_PLAT}.cfg -fuse-ld=lld ${MANYLINUX_LDFLAGS}"
popd
rm -rf "${GIT_ROOT}" "${GIT_ROOT}.tar.gz"
