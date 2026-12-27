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
# shellcheck disable=SC1091
source /opt/cross-rust.env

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
	CURL_CFLAGS="${CURL_CFLAGS}" \
	CURL_LDFLAGS="${CURL_LDFLAGS}" \
	OPENSSL_LINK="${OPENSSL_LINK}" \
	CC=clang \
	AR=llvm-ar \
	RANLIB=llvm-ranlib \
	HOST_CPU="${AUDITWHEEL_ARCH}" \
	CPPFLAGS="${MANYLINUX_CPPFLAGS}" \
	CFLAGS="${MANYLINUX_CFLAGS}" \
	LDFLAGS="${MANYLINUX_LDFLAGS}"
popd
rm -rf "${GIT_ROOT}" "${GIT_ROOT}.tar.gz"

CURL_PREFIX=$(find /tmp/sysroot/opt/_internal -maxdepth 1 -name 'curl-*')
if [ "${CURL_PREFIX}" != "" ]; then
	mkdir -p /manylinux-rootfs/opt/_internal
	cp -R "${CURL_PREFIX}" /manylinux-rootfs/opt/_internal/
fi
