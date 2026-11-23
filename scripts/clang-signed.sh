#!/bin/sh
# clang wrapper: 编译后对 ELF 产物 in-place 签名（同名签名，2026-11 新 HNP 签名绑定 inode，
# 旧版"异名签名+mv"已失效）。.o/.a 跳过。
# configure 的 conftest 若不签名 → exit 77 cannot run C compiled programs。
REAL=/data/service/hnp/bin/clang
OBJCOPY=/data/service/hnp/bin/llvm-objcopy
SIGNER=/data/service/hnp/bin/binary-sign-tool

"$REAL" "$@"; rc=$?

out=""
prev=""
for a in "$@"; do
  if [ "$prev" = "-o" ]; then out=$a; fi
  prev=$a
done

if [ -n "$out" ] && [ -f "$out" ]; then
  case "$out" in
    *.o|*.a) ;;
    *)
      if head -c4 "$out" 2>/dev/null | grep -q "ELF"; then
        # in-place 同名签名（剥可能的旧段防叠加）
        "$OBJCOPY" --remove-section .codesign "$out" 2>/dev/null
        "$SIGNER" sign -inFile "$out" -outFile "$out" -selfSign 1 >/dev/null 2>&1
      fi
      ;;
  esac
fi
exit $rc
