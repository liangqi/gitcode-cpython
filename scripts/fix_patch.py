#!/usr/bin/env python3
"""补丁格式修复工具（构建出 python 后可用；裸机阶段手工修或用 git apply --recount 容错）。

修复历史补丁的三类格式损坏（2026-10 实测 9/100 中招）：
  1. 尾部邮件签名污染（`--` 行 + 版本号，被 git apply 视为 corrupt hunk 内容）
  2. hunk 内 0 字节空行（unified diff 规范要求单空格上下文行）
  3. hunk 头行数声明与实际不符（--recount 可容，但配合前两者时需重算）

用法: python3 fix_patch.py <patch_file> [patch_file ...] [--dry-run]
"""
import re
import sys


def fix_patch(path, dry_run=False):
    with open(path) as f:
        lines = f.readlines()

    # 1. 剥邮件签名
    cleaned = []
    for ln in lines:
        if re.match(r"^-- ?$", ln.rstrip("\n")):
            break
        cleaned.append(ln)

    result, i, fixed = [], 0, 0
    while i < len(cleaned):
        ln = cleaned[i]
        if not ln.startswith("@@"):
            result.append(ln)
            i += 1
            continue
        body, j = [], i + 1
        while j < len(cleaned):
            b = cleaned[j]
            if b.startswith(("@@", "diff ", "index ", "--- ", "+++ ")):
                break
            body.append(b)
            j += 1
        while body and body[-1] == "\n":
            body.pop()
        body = [" \n" if b == "\n" else b for b in body]
        old_n = sum(1 for b in body if b[0] in " -")
        new_n = sum(1 for b in body if b[0] in " +")
        m = re.match(r"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@", ln)
        if not m:
            result.append(ln)
            result.extend(body)
            i = j
            continue
        ctx = ln[m.end():].rstrip("\n")
        result.append((f"@@ -{m.group(1)},{old_n} +{m.group(3)},{new_n} @@{ctx}\n"
                       if ctx else
                       f"@@ -{m.group(1)},{old_n} +{m.group(3)},{new_n} @@\n"))
        result.extend(body)
        i = j

    changed = result != lines
    if changed and not dry_run:
        with open(path, "w") as f:
            f.writelines(result)
    print(f"{'[FIXED]' if changed else '[clean]'} {path}")
    return changed


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "--dry-run"]
    dry = "--dry-run" in sys.argv
    n = sum(1 for p in args if fix_patch(p, dry))
    print(f"\n修复 {n} / {len(args)} 个文件")
