#!/bin/bash
# Prove set c18's address blanking without the card (row 1019, continuation 11): take the debugfs function exactly as
# the patch adds it, compile it in user space against stubs (seq_file to stdout, the efuse read from a made map), run
# it on three made maps and check what the file would print.
#   efuse-blank-test.sh PATCH      (candidates/patches/0001-wifi-mt76-mt7921-diagnostic-a-read-only-debugfs-dump.patch)
# Exit 0 when every check passes. Needs gcc; builds in a temporary folder of its own.
set -euo pipefail
patch=${1:?the c18 patch}
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
# the added lines of debugfs.c, from the define to the function's end
awk '/^\+\+\+ b\/.*mt7921\/debugfs.c/ {f=1; next} /^\+\+\+ / {f=0} f && /^\+/ {print substr($0, 2)}' "$patch" |
	awk '/^#define MT1019_EFUSE_SIZE/ {p=1} p {print} p && /^}$/ {exit}' >"$tmp/fn.c"
grep -q 'mt7921_mt1019_efuse_show' "$tmp/fn.c" || { echo "the function was not found in $patch"; exit 2; }
cat >"$tmp/harness.c" <<'EOF'
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdbool.h>
#include <stdint.h>
typedef uint8_t u8;
typedef uint32_t u32;
#define ETH_ALEN 6
#define ENOMEM 12
#define GFP_KERNEL 0
#define MT7921_EEPROM_BLOCK_SIZE 16
#define MT_EE_MAC_ADDR 0x004
struct seq_file { void *private; };
struct mt792x_dev { int unused; };
#define seq_printf(s, ...) printf(__VA_ARGS__)
#define seq_puts(s, str) fputs(str, stdout)
#define kzalloc(n, f) calloc(1, n)
#define kcalloc(n, sz, f) calloc(n, sz)
#define kfree free
static void mt792x_mutex_acquire(struct mt792x_dev *d) { (void)d; }
static void mt792x_mutex_release(struct mt792x_dev *d) { (void)d; }
static void *memchr_inv(const void *p, int c, size_t n)
{
	const u8 *b = p;
	for (size_t i = 0; i < n; i++)
		if (b[i] != (u8)c)
			return (void *)(b + i);
	return NULL;
}
static u8 made[0xa00];
static int reads;
static int mt7921_mcu_read_efuse_block(struct mt792x_dev *dev, u32 addr, u8 *buf, u32 *valid)
{
	(void)dev;
	memcpy(buf, made + addr, 16);
	*valid = 1;
	reads++;
	return 0;
}
#include "fn.c"
int main(int argc, char **argv)
{
	struct mt792x_dev dev;
	struct seq_file s = { &dev };
	int kind = atoi(argv[1]);
	for (int i = 0; i < 0xa00; i++)
		made[i] = (u8)(i * 7 + 3);
	if (kind == 1 || kind == 2) {	/* an address at 0x004 and a second one of the same maker at 0x139 */
		const u8 a[6] = { 0x02, 0x11, 0x22, 0x33, 0x44, 0x55 };
		memcpy(made + 4, a, 6);
		if (kind == 1) {
			memcpy(made + 0x139, a, 6);
			made[0x13e] = 0x56;
		}
	} else {			/* a blank address: zeros */
		memset(made + 4, 0, 6);
		memset(made + 0x200, 0, 32);
	}
	int ret = mt7921_mt1019_efuse_show(&s, NULL);
	fprintf(stderr, "reads %d ret %d\n", reads, ret);
	return ret;
}
EOF
gcc -O1 -Wall -Wno-unused-function -o "$tmp/h" "$tmp/harness.c"
fails=0
check() { if "${@:2}"; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
"$tmp/h" 1 >"$tmp/o1" 2>"$tmp/e1"
"$tmp/h" 2 >"$tmp/o2" 2>"$tmp/e2"
"$tmp/h" 3 >"$tmp/o3" 2>"$tmp/e3"
check "160 blocks read, one query each" grep -qx 'reads 160 ret 0' "$tmp/e1"
check "160 block lines, 0x000 to 0x9f0" bash -c "test \$(grep -c '^[0-9a-f]\{3\} [0-9]*:' '$tmp/o1') = 160 && grep -q '^9f0 1:' '$tmp/o1'"
check "the address at 0x004-0x009 blanked" grep -q '^000 1: 03 0a 11 18 -- -- -- -- -- -- ' "$tmp/o1"
check "the second address at 0x139 blanked and named in the header" bash -c "grep -q '^130 1: .* -- -- -- -- -- --' '$tmp/o1' && grep -q 'six bytes at 0x139' '$tmp/o1'"
check "no run of the address's bytes left anywhere" bash -c "! grep -E '02 11 22|11 22 33|22 33 44' '$tmp/o1'"
check "one address only: the header says no other run" grep -q 'no other run begins with' "$tmp/o2"
check "a zero address blanks only 0x004-0x009, not every zero run" bash -c "grep -q 'no other run begins with' '$tmp/o3' && test \$(grep '^[0-9a-f]\{3\} ' '$tmp/o3' | grep -o -- ' --' | wc -l) = 6"
echo "$fails failed"
exit $((fails > 0))
