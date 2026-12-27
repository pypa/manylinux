#!/bin/bash
# Install packages that will be needed at runtime

# Stop at any error, show all commands
set -exuo pipefail

# Set build environment variables
MY_DIR=$(dirname "${BASH_SOURCE[0]}")

# Get build utilities
# shellcheck source-path=SCRIPTDIR
source "${MY_DIR}/build_utils.sh"

echo "GCC_TRIPLE=$(gcc -dumpmachine)" > /opt/git-build.env

CURL_PREFIX=$(find /opt/_internal -maxdepth 1 -name 'curl-*')
CURL_CONFIG=curl-config
if [ "${CURL_PREFIX}" != "" ]; then
	CURL_CONFIG="${CURL_PREFIX}/bin/${CURL_CONFIG}"
	CURL_LDFLAGS="-Wl,-rpath=${CURL_PREFIX}/lib"
fi
CURL_CFLAGS=$("${CURL_CONFIG}" --cflags | sed 's|-I/|-I/tmp/sysroot/|g')
CURL_LDFLAGS="${CURL_LDFLAGS:-} $("${CURL_CONFIG}" --libs | sed 's|-L/|-L/tmp/sysroot/|g')"
echo "CURL_CFLAGS='${CURL_CFLAGS}'" >> /opt/git-build.env
echo "CURL_LDFLAGS='${CURL_LDFLAGS}'" >> /opt/git-build.env

OPENSSL_PREFIX=$(find /opt/_internal -maxdepth 1 -name 'openssl-*')
if [ "${OPENSSL_PREFIX}" != "" ]; then
	test -d "${OPENSSL_PREFIX}/lib"
	echo "export OPENSSLDIR=/tmp/sysroot${OPENSSL_PREFIX}" >> /opt/git-build.env
	OPENSSL_LINK="-Wl,-rpath=${OPENSSL_PREFIX}/lib -L/tmp/sysroot${OPENSSL_PREFIX}/lib"
fi
echo "OPENSSL_LINK='${OPENSSL_LINK:-}'" >> /opt/git-build.env

if [ "${BASE_POLICY}" == "manylinux" ]; then
	manylinux_pkg_install symlinks
	manylinux_pkg_clean
	symlinks -cr /
fi
