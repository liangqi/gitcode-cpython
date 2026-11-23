#!/bin/sh
# strip_debug.sh — 制品树全量去调试符号 + 重签名
# strip 改变 ELF → 签名失效，必须重新签名
set -eu
TREE="$1"
export PATH=/data/service/hnp/bin:/system/bin:/usr/bin:$PATH
OBJCOPY=/data/service/hnp/bin/llvm-objcopy
SIGNER=/data/service/hnp/bin/binary-sign-tool

n=0; saved=0
for f in "$TREE"/bin/python3.12 "$TREE"/lib/libpython3.12.so.1.0 \
         "$TREE"/lib/libffi.so.8 "$TREE"/lib/libgdbm.so.6 \
         $(find "$TREE/lib/python3.12/lib-dynload" -name '*.so'); do
    [ -f "$f" ] || continue
    before=$(wc -c < "$f")
    cp "$f" "$f.s"
    "$OBJCOPY" --strip-debug --remove-section .codesign "$f.s" 2>/dev/null || true
    "$SIGNER" sign -inFile "$f.s" -outFile "$f.s" -selfSign 1 >/dev/null 2>&1
    rm -f "$f" && mv "$f.s" "$f"     # HMDFS 覆盖限制
    after=$(wc -c < "$f")
    n=$((n+1)); saved=$((saved + before - after))
done
echo "✅ strip+重签 $n 个 ELF，节省 $((saved/1024/1024))MB"
