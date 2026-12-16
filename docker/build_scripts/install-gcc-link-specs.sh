#!/bin/bash

set -exuo pipefail

if [[ "${AUDITWHEEL_POLICY}" != manylinux* ]]; then
	exit 0
fi

SPECS=$(gcc -print-file-name=specs)
if [ "${SPECS}" = specs ]; then
	LIBGCC=$(gcc -print-libgcc-file-name)
	test -f "${LIBGCC}"
	SPECS=$(dirname "${LIBGCC}")/specs
fi

NEW_SPECS=$(mktemp "${SPECS}.XXXXXX")
trap 'rm -f "${NEW_SPECS}"' EXIT

if [ -f "${SPECS}" ]; then
	cat "${SPECS}"
else
	gcc -dumpspecs
fi | sed -z 's/\n*$/\n\n*link:\n+ %{shared:-z relro -z now}\n\n/' > "${NEW_SPECS}"

chmod 644 "${NEW_SPECS}"
mv -f "${NEW_SPECS}" "${SPECS}"
