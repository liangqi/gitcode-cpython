#!/bin/sh
# trim_suggest.sh — 系统升级后的补丁裁剪建议（零 python 依赖）
# 输入: probe.sh 输出的能力报告（key status detail 格式）
# 输出: 针对指定 series 的裁剪候选清单
#
# 用法: trim_suggest.sh <probe-report> <series 文件>
# 依赖: awk（toybox 自带）
set -u

REPORT="$1"
SERIES="$2"
SELF_DIR=$(dirname "$0")
REPO_ROOT=$(cd "$SELF_DIR/../.." && pwd)
META="$REPO_ROOT/knowledge/patch-metadata.txt"

[ -f "$REPORT" ] || { echo "❌ 探针报告不存在: $REPORT（先跑 scripts/bootstrap/probe.sh）"; exit 1; }
[ -f "$SERIES" ] || { echo "❌ series 不存在: $SERIES"; exit 1; }
[ -f "$META" ] || { echo "❌ 元数据不存在: $META"; exit 1; }

KVER=$(uname -r | sed 's/[^0-9.].*//')   # 如 1.13.0
echo "当前内核: $KVER"
echo "目标 series: $SERIES"
echo "──────────────────────────────────────────────────"

awk -v meta="$META" '
NR == FNR {                       # 探针报告 → cap[key]=status
    if ($1 !~ /^#/ && NF >= 2) cap[$1] = $2
    next
}
/^[ \t]*#/ || /^[ \t]*$/ { next } # series 注释行
{
    n = split($0, parts, "/")
    patch = parts[n]
    m = ""
    while ((getline ml < meta) > 0) {
        if (ml ~ /^#/) continue
        split(ml, mf, "|")
        if (mf[1] == patch) { m = ml; break }
    }
    close(meta)
    if (m == "") { printf "[keep]    %-62s (无元数据，保守保留)\n", patch; next }
    requires = ""; obs = ""
    split(m, kv, "|")
    for (i = 1; i <= length(kv); i++) {
        if (kv[i] ~ /^requires=/)  { sub(/^requires=/, "",  kv[i]); requires = kv[i] }
        if (kv[i] ~ /^obsolete_since=/) { sub(/^obsolete_since=/, "", kv[i]); obs = kv[i] }
    }
    if (requires == "" || requires == "never") {
        printf "[keep]    %-62s (非能力依赖型补丁)\n", patch
        next
    }
    cnt = split(requires, reqs, ","); all_ok = 1; lim = ""
    for (i = 1; i <= cnt; i++) {
        if (cap[reqs[i]] != "ok") { all_ok = 0; lim = reqs[i] }
    }
    if (all_ok) printf "[REMOVE]  %-62s (前提能力已解禁: %s)\n", patch, requires
    else        printf "[keep]    %-62s (仍依赖受限: %s=%s)\n", patch, lim, cap[lim]
}' "$REPORT" "$SERIES"
echo "──────────────────────────────────────────────────"
echo "[REMOVE] = 裁剪候选；须实测（构建+测试）验证后生成新 series"
