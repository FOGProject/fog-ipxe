#!/bin/bash
# Fails when an x86_64 EFI binary uses an instruction beyond the x86-64
# baseline (BMI1/BMI2, LZCNT, MOVBE, AVX).
#
#   ./tools/check-x86-baseline.sh [output-dir]    (default: output)
#
# Why: upstream iPXE sets no -march, so the compiler's default decides what
# the binaries need. gcc 15 on ubuntu-26.04 defaults to x86-64-v3, and
# v2.0.0-fog.10 shipped shrx in every x86_64 binary. A Pentium or Celeron
# client (OptiPlex 3050/3080) faults on it right after the NBP download,
# before iPXE prints anything (FOGProject/fogproject#2716). Nothing in the
# build noticed, because the build machine runs the instructions fine.
#
# The top level of the output tree holds the x86_64 .efi binaries; i386-efi/
# and arm64-efi/ are other architectures, and the BIOS files are i386
# (upstream adds -march=i386), so none of those is checked.
#
# AVX cannot appear: iPXE builds with -mno-sse, which turns off every AVX
# level. The list still names it in case that flag ever goes. POPCNT and
# CMPXCHG16B are x86-64-v2, so a v2-default toolchain is caught too.
out="${1:-output}"
[[ -d $out ]] || { echo "ERROR: $out not found" >&2; exit 1; }
command -v objdump >/dev/null 2>&1 || { echo "ERROR: objdump is not installed" >&2; exit 1; }

ops='popcnt|cmpxchg16b|shrx|shlx|sarx|rorx|andn|bextr|blsi|blsr|blsmsk|bzhi|pdep|pext|mulx|tzcnt|lzcnt|movbe|vmov[a-z0-9]*|vpxor|vpand|vpor|vzeroupper|vbroadcast[a-z0-9]*'
fail=0
checked=0
while IFS= read -r f; do
    checked=$((checked + 1))
    # An unreadable file must not pass as "no hits".
    if ! dis=$(objdump -d "$f" 2>/dev/null); then
        echo "FAIL     ${f#${out}/}: objdump could not disassemble it"
        fail=1
        continue
    fi
    hits=$(printf '%s\n' "$dis" | grep -cE "[[:space:]](${ops})([[:space:]]|$)")
    if [[ $hits -gt 0 ]]; then
        echo "FAIL     ${f#${out}/}: ${hits} instructions beyond x86-64 baseline"
        printf '%s\n' "$dis" | grep -E "[[:space:]](${ops})([[:space:]]|$)" | awk 'NR <= 3' | sed 's/^/           /'
        fail=1
    else
        echo "OK       ${f#${out}/}"
    fi
done < <(find "$out" -path "$out/i386-efi" -prune -o -path "$out/arm64-efi" -prune -o -type f -name '*.efi' -print | sort)
[[ $checked -gt 0 ]] || { echo "ERROR: no x86_64 .efi found under $out" >&2; exit 1; }
exit $fail
