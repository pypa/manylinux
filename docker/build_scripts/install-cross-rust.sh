#!/bin/bash
# Top-level build script called from Dockerfile

# Stop at any error, show all commands
set -exuo pipefail

# Get script directory
MY_DIR=$(dirname "${BASH_SOURCE[0]}")

# cross-compilation, fake dnf to allow loading build utils
test -f /bin/false
ln -s /bin/false /usr/local/bin/dnf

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
cat<<EOF >"/opt/clang/bin/${AUDITWHEEL_PLAT}.cfg"
	-target ${TARGET_TRIPLE}
	${M_ARCH:-}
	--gcc-toolchain=/tmp/sysroot${DEVTOOLSET_ROOTPATH:-}/usr
	--gcc-triple=${GCC_TRIPLE}
	--sysroot=/tmp/sysroot
EOF
cat<<EOF >/opt/clang/bin/clang.cfg
	@${AUDITWHEEL_PLAT}.cfg
	-fuse-ld=lld
EOF
cat<<EOF >/opt/clang/bin/clang++.cfg
	@${AUDITWHEEL_PLAT}.cfg
	-fuse-ld=lld
EOF
cat<<EOF >/opt/clang/bin/clang-cpp.cfg
	@${AUDITWHEEL_PLAT}.cfg
EOF

# setup rust
RUST_TARGETS=${TARGET_TRIPLE/riscv64-unknown-/riscv64gc-unknown-}
RUST_TARGETS=${RUST_TARGETS/i686-alpine-/i586-alpine-}
export PATH="$HOME/.cargo/bin:/opt/clang/bin:${PATH}"
if [ "${BASE_POLICY}" == "manylinux" ]; then
	RUST_VERSION=$(apk search rust-stdlib)
	RUST_VERSION=${RUST_VERSION:5}
	RUST_VERSION=${RUST_VERSION%-r*}
	rustup-init -y --no-modify-path --profile minimal --default-toolchain "${RUST_VERSION}"
	rustup target add "${RUST_TARGETS}"
	RUST_HOST_TUPLE=$(rustc --print host-tuple)
else
	apk add --no-cache cargo
	rustup-init -y --no-modify-path --default-toolchain none
	rustup toolchain link system /usr
	rustup default system
	RUST_HOST_TUPLE=$(rustc --print host-tuple)
	if [ "${RUST_HOST_TUPLE}" != "${RUST_TARGETS}" ]; then
		APK_DIR="/root-${RUST_TARGETS}/etc/apk"
		mkdir -p "${APK_DIR}"
		cp /etc/apk/repositories "${APK_DIR}/"
		mkdir -p "${APK_DIR}/keys"
		mkdir -p "${APK_DIR}/protected_paths.d"
		case "${RUST_TARGETS}" in
			i586-*) ALPINE_ARCH=x86;;
			powerpc64le-*) ALPINE_ARCH=ppc64le;;
			*) ALPINE_ARCH=${TARGET_TRIPLE%%-*};;
		esac
		echo "${ALPINE_ARCH}" > "${APK_DIR}/arch"
		apk --keys-dir /usr/share/apk/keys --arch "${ALPINE_ARCH}" fetch alpine-keys
		apk add --no-cache --initdb -p "/root-${RUST_TARGETS}" --allow-untrusted ./alpine-keys-*.apk
		rm -f ./alpine-keys-*.apk
		apk --root "/root-${RUST_TARGETS}" add --no-cache rust-stdlib
		test -d "/root-${RUST_TARGETS}/usr/lib/rustlib/${RUST_TARGETS}"
		ln -s "/root-${RUST_TARGETS}/usr/lib/rustlib/${RUST_TARGETS}" "/usr/lib/rustlib/${RUST_TARGETS}"
  fi
fi

if [ "${RUST_TARGETS}" != "${RUST_HOST_TUPLE}" ]; then
	cat<<EOF >"$HOME/.cargo/config.toml"
[target.${RUST_HOST_TUPLE}]
linker = "gcc"
EOF
fi

echo "export RUST_TARGETS='${RUST_TARGETS}'" > /opt/cross-rust.env
echo "export PATH='${PATH}'" >> /opt/cross-rust.env
