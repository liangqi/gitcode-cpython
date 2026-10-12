#!/bin/sh
# clang wrapper: 编译后对 ELF 可执行/共享产物自动签名（native configure 必需——
# OHOS 未签名 conftest 不可执行）。.o/.a 跳过。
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
      if head -c4 "$out" | grep -q "ELF"; then
        cp "$out" "$out.ws" 2>/dev/null && {
          "$OBJCOPY" --remove-section .codesign "$out.ws" 2>/dev/null
          "$SIGNER" sign -inFile "$out.ws" -outFile "$out.ws" -selfSign 1 >/dev/null 2>&1
          rm -f "$out" && mv "$out.ws" "$out"
        }
      fi
      ;;
  esac
fi
exit $rc
