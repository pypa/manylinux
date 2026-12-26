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
if [ -d /opt/_internal ]; then
	CURL_PREFIX=$(find /opt/_internal -maxdepth 1 -name 'curl-*')
	if [ "${CURL_PREFIX}" != "" ]; then
		CURL_LDFLAGS="-Wl,-rpath=${CURL_PREFIX}/lib $("${CURL_PREFIX}/bin/curl-config" --libs)"
		echo "export CURLDIR=/tmp/sysroot/${CURL_PREFIX}" >> /opt/git-build.env
	fi
	OPENSSL_PREFIX=$(find /opt/_internal -maxdepth 1 -name 'openssl-*')
	if [ "${OPENSSL_PREFIX}" != "" ]; then
		test -d "${OPENSSL_PREFIX}/lib"
		echo "export OPENSSLDIR=/tmp/sysroot/${OPENSSL_PREFIX}" >> /opt/git-build.env
		echo "export OPENSSL_LINK='-Wl,-rpath=${OPENSSL_PREFIX}/lib -L${OPENSSL_PREFIX}/lib'" >> /opt/git-build.env
	fi
fi
if [ "${CURL_LDFLAGS:-}" == "" ]; then
	CURL_LDFLAGS=$(curl-config --libs)
	echo "export CURL_CFLAGS=" >> /opt/git-build.env
fi
echo "export CURL_LDFLAGS='${CURL_LDFLAGS}'" >> /opt/git-build.env

if [ "${AUDITWHEEL_PLAT}" == "manylinux_2_31_armv7l" ] ; then
	manylinux_pkg_install symlinks
	manylinux_pkg_clean
	symlinks -cr /
fi
