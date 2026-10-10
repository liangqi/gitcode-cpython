#!/bin/sh
# probe.sh — 内核能力探针一键包装：编译 → 签名 → 执行
# 依赖: clang + llvm-objcopy + binary-sign-tool（构建 Python 的必备件，裸机构建流可用）
# 用法: probe.sh [输出文件]（默认 stdout）
set -e
SELF_DIR=$(dirname "$0")
REPO_ROOT=$(dirname "$SELF_DIR")
export PATH="/data/service/hnp/bin:/system/bin:/usr/bin:$PATH"

OUT="${1:-/dev/stdout}"
WORK=$(mktemp -d "${TMPDIR:-$HOME/tmp}/probe-build-XXXXXX") || {
    WORK="$HOME/tmp/probe-build-$$"; mkdir -p "$WORK"
}

echo "[1/3] 编译探针..." >&2
clang "$SELF_DIR/probe_kernels.c" -o "$WORK/probe_kernels"

echo "[2/3] 签名（OHOS 未签名 ELF 不可执行）..." >&2
OBJCOPY=$(command -v llvm-objcopy || echo /data/service/hnp/bin/llvm-objcopy)
SIGNER=$(command -v binary-sign-tool || echo /data/service/hnp/bin/binary-sign-tool)
cp "$WORK/probe_kernels" "$WORK/pk.s"
"$OBJCOPY" --remove-section .codesign "$WORK/pk.s" 2>/dev/null || true
"$SIGNER" sign -inFile "$WORK/pk.s" -outFile "$WORK/pk.s" -selfSign 1 >/dev/null 2>&1
mv "$WORK/pk.s" "$WORK/probe_kernels"

echo "[3/3] 执行（SIGSYS 类探针已 fork 隔离）..." >&2
WD="$HOME/tmp/probe-run-$$"
mkdir -p "$WD"
( cd "$WD" && "$WORK/probe_kernels" . ) > "$OUT"

rm -rf "$WORK" "$WD"
if [ "$OUT" != "/dev/stdout" ]; then
    echo "✅ 探针报告: $OUT" >&2
    cat "$OUT"
fi
