#!/bin/bash
# The newest glibc each built program asks for:  realm/glibc_check.sh MAX FILE...
# A program linked on a newer system than it runs on does not start ("version `GLIBC_2.39' not found"), so the CI
# builds the Linux programs inside the Steam Linux Runtime 3 ("sniper") SDK, Debian 11 with glibc 2.31, and this
# check holds every file it ships to that: MAX is 2.31 there. It reads the versions each ELF file requires
# (objdump -p; packed relative relocations, GLIBC_ABI_DT_RELR, count as the 2.36 that first loads them).
# Quiet: the files over MAX, then one summary line.
set -u
[ $# -ge 2 ] || { echo "usage: $0 MAX FILE..."; exit 2; }
max=$1
shift
bad=0
newest=0
for f in "$@"; do
	v=$(objdump -p "$f" 2>/dev/null | grep -Eo 'GLIBC_(ABI_DT_RELR|[0-9]+(\.[0-9]+)+)' | sed 's/_ABI_DT_RELR/_2.36/' | cut -d_ -f2 | sort -Vu | tail -1)
	if [ -z "$v" ]; then
		echo "$f: no glibc versions (missing, or not a dynamic ELF file)"
		bad=$((bad + 1))
		continue
	fi
	newest=$(printf '%s\n%s\n' "$v" "$newest" | sort -V | tail -1)
	if [ "$(printf '%s\n%s\n' "$v" "$max" | sort -V | tail -1)" != "$max" ]; then
		echo "$f needs glibc $v"
		bad=$((bad + 1))
	fi
done
echo "GLIBC $([ "$bad" = 0 ] && echo ok || echo failed) max=$max newest=$newest files=$# over=$bad"
[ "$bad" = 0 ]
