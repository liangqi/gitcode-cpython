#!/bin/sh
# make_dist.sh — 将构建安装树打包为 ophcd distro 规范制品
#
# 规范（distro/SPEC.md）:
#   - 命名 {name}-{version}-ohos-{arch}.tar.gz，tar 顶层目录同名
#   - 同版本路径不可变；sha256 文件 <hash>␣␣<filename> 双空格格式
#   - 附带 build-meta.json（source_trace/build_trace，供 distro 配方引用）
#
# 用法:
#   sh scripts/make_dist.sh <install-tree> <version> <series名> [输出目录] [内核代际]
#   例: sh scripts/make_dist.sh ~/python-build/install-final 3.12.9 3.12.9@k1.13 ~/dist-out
#
# 零 python 依赖（打包阶段仍遵循仓库自举原则；sha256sum/tar 系统自带）
set -eu

TREE="$1"; VER="$2"; SERIES="$3"; OUT="${4:-./dist}"; KVER="${5:-}"
NAME=python; ARCH=aarch64
# 文件名保持规范原名；KVER（完整 X.Y.Z，如 1.13.0）仅记录进 build-meta，
# 发布时由 publish.py --kernel 决定制品仓的顶级系统版本路径
DIRNAME="$NAME-$VER-ohos-$ARCH"
FILE="$DIRNAME.tar.gz"
REPO_ROOT=$(cd "$(dirname "$0")/.." && pwd)
GIT=$(command -v git || echo /data/service/hnp/bin/git)

[ -d "$TREE" ] || { echo "❌ 安装树不存在: $TREE"; exit 1; }
[ -f "$REPO_ROOT/series/$SERIES.series" ] || { echo "❌ series 不存在: $SERIES"; exit 1; }

# 上游源码哈希（从 docs 提取，避免硬编码）
UPSTREAM_SHA=$(grep -m1 'sha256' "$REPO_ROOT/docs/build-$(echo $SERIES | tr @ -).md" 2>/dev/null | grep -oE '[0-9a-f]{64}' || echo unknown)
COMMIT=$("$GIT" -C "$REPO_ROOT" rev-parse HEAD 2>/dev/null || echo unknown)
PATCH_COUNT=$(grep -cvE '^\s*(#|$)' "$REPO_ROOT/series/$SERIES.series")

echo "[1/4] 准备打包树（清理 __pycache__ / .pyc）..."
WORK=$(mktemp -d "${TMPDIR:-$HOME/tmp}/mkdist-XXXXXX")
cp -r "$TREE" "$WORK/$DIRNAME"
find "$WORK/$DIRNAME" -name '__pycache__' -exec rm -rf {} + 2>/dev/null || true
find "$WORK/$DIRNAME" -name '*.pyc' -delete 2>/dev/null || true

# 发行树不携带 test 包（构建期参与编译与自测无碍；发布按 3.12/3.13 惯例剪除）
if [ -d "$WORK/$DIRNAME/lib/python${VER%%.*}.$(echo $VER | cut -d. -f2)/test" ]; then
    rm -rf "$WORK/$DIRNAME/lib/python${VER%%.*}.$(echo $VER | cut -d. -f2)/test"
    echo "  test 包已剪除（发行树）"
fi
if [ -d "$WORK/$DIRNAME/lib/python${VER%%.*}.$(echo $VER | cut -d. -f2)/test" ]; then true; fi

echo "[1.5/4] ensurepip 安装 pip（树内自包含运行，RUNPATH 解析依赖）..."
PY="$WORK/$DIRNAME/bin/python3.13"
if [ -x "$PY" ] && ! ( cd "$WORK/$DIRNAME" && LD_LIBRARY_PATH= "$PY" -m pip --version ) >/dev/null 2>&1; then
    ( cd "$WORK/$DIRNAME" && LD_LIBRARY_PATH= PYTHONDONTWRITEBYTECODE=1 "$PY" -m ensurepip ) \
        || echo "⚠️ ensurepip 失败（制品将不含 pip）" >&2
fi
( cd "$WORK/$DIRNAME" && LD_LIBRARY_PATH= "$PY" -m pip --version ) >/dev/null 2>&1 \
    && echo "  pip: OK" || echo "  pip: 缺失"

# shebang 统一重写：bin/ 下所有 console script 的构建机绝对路径 → env 形式
# （make install 产物指向构建路径，跨设备失效；env python3 由 distro 的
#   linkbin/python3 + shell_rc PATH 保障解析）
for f in "$WORK/$DIRNAME"/bin/*; do
    [ -f "$f" ] || continue
    head -c2 "$f" | grep -q '#!' || continue
    if head -1 "$f" | grep -q 'python'; then
        sed -i '1s|^#!.*|#!/usr/bin/env python3|' "$f"
    fi
done

echo "[2/4] tar.gz..."
mkdir -p "$OUT"
( cd "$WORK" && tar -czf "$OUT/$FILE" "$DIRNAME" )

echo "[3/4] sha256..."
HASH=$(sha256sum "$OUT/$FILE" | awk '{print $1}')
printf '%s  %s\n' "$HASH" "$FILE" > "$OUT/$FILE.sha256"

echo "[4/4] build-meta.json..."
DATE=$(date -u +%Y-%m-%dT%H:%M:%SZ)
SIZE=$(wc -c < "$OUT/$FILE")
cat > "$OUT/build-meta.json" <<EOF
{
  "name": "$NAME",
  "version": "$VER",
  "filename": "$FILE",
  "sha256": "$HASH",
  "size": $SIZE,
  "built_at": "$DATE",
  "series": "$SERIES",
  "kernel": "${KVER:-all}",
  "source_trace": {
    "upstream": "https://www.python.org/ftp/python/$VER/Python-$VER.tgz",
    "upstream_sha256": "$UPSTREAM_SHA",
    "patches_commit": "$COMMIT",
    "series": "series/$SERIES.series",
    "patch_count": $PATCH_COUNT
  },
  "build_trace": {
    "compiler": "clang 15.0.4",
    "build_system": "autotools",
    "target": "ohos-aarch64",
    "doc": "docs/build-$(echo $SERIES | tr @ -).md"
  }
}
EOF

rm -rf "$WORK"
echo ""
echo "✅ 制品就绪: $OUT/"
ls -la "$OUT/"
echo ""
echo "下一步（distro 仓）:"
echo "  1. 按 $OUT/build-meta.json 填写 packages/python.json"
echo "  2. OPHCD_USER=.. OPHCD_PASS=.. python tools/publish.py $OUT/$FILE --base-url \$OPHCD_BASE_URL"
