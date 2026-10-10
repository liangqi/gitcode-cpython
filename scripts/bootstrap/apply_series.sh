#!/bin/sh
# apply_series.sh — 按 series 文件应用补丁（零 python 依赖）
# 依赖: git（HNP 工具链，构建机必备）
#
# 用法: apply_series.sh <series 文件> <源码目录>
#   例: apply_series.sh series/3.12.9@k1.13.series /path/to/Python-3.12.9
#
# 容错说明:
#   - git apply --recount: 历史补丁存在 hunk 行数声明错误（如 0118）
#   - -C1 --ignore-whitespace: 上下文轻微漂移与空白差异
#   - 单补丁原子性: 失败自动回滚该补丁并继续报告（不中断整体）
#     —— 与构建流程一致：格式损坏补丁可在失败后单独修复重试
set -u

SERIES="$1"
SRC="$2"
SELF_DIR=$(dirname "$0")
REPO_ROOT=$(cd "$SELF_DIR/../.." && pwd)

[ -f "$SERIES" ] || { echo "❌ series 文件不存在: $SERIES" >&2; exit 1; }
[ -d "$SRC" ] || { echo "❌ 源码目录不存在: $SRC" >&2; exit 1; }

GIT=$(command -v git || echo /data/service/hnp/bin/git)
command -v "$GIT" >/dev/null 2>&1 || { echo "❌ 需要 git（HNP 工具链）" >&2; exit 1; }

ok=0; fail=""
total=$(grep -cvE '^\s*(#|$)' "$SERIES")

echo "应用 series: $SERIES → $SRC（共 $total 个补丁）"
while IFS= read -r line; do
    case "$line" in
        \#*|"") continue ;;
    esac
    patch="$REPO_ROOT/$line"
    if [ ! -f "$patch" ]; then
        echo "  ❌ 补丁文件缺失: $line"
        fail="$fail $line"
        continue
    fi
    if ( cd "$SRC" && "$GIT" apply --recount -C1 --ignore-whitespace "$patch" ) 2>/dev/null; then
        ok=$((ok + 1))
    else
        echo "  ❌ 应用失败: $line"
        fail="$fail $line"
    fi
done < "$SERIES"

echo ""
echo "✅ 成功: $ok / $total"
if [ -n "$fail" ]; then
    echo "❌ 失败清单:$fail"
    echo "提示: 检查补丁格式（邮件签名/空行前缀/hunk 行数），可用 scripts/fix_patch.py 辅助修复"
    exit 1
fi
