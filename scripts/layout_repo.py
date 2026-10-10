#!/usr/bin/env python3
"""cpython 社区仓库初始化：目录骨架 + 补丁迁移分类 + series 生成。

补丁来源：
  k1.13（80 个，已含格式修复）: python-build/patches-new/
  k1.12（100 个原版）: build_in_harmonyos/archives/p/python/3.12.9.1/patches/

分类规则：platform/compat/hmdfs/syscall/tests（目录即域）
变体规则：被 k1.13 裁剪的 6 个补丁，裁剪版加 @k1.13 后缀，原版无后缀（k1.12 用）
"""
import os
import shutil

REPO = "/storage/Users/currentUser/cpython"
K13 = "/storage/Users/currentUser/python-build/patches-new"          # 80 个（格式已修复）
K12 = "/storage/Users/currentUser/build_in_harmonyos/archives/p/python/3.12.9.1/patches"

# ── 域分类（编号前缀 → 域）──────────────────────────────────────
PLATFORM = {"0001", "0002", "0003", "0004", "0005", "0009", "0011", "0012",
            "0013", "0020", "0023", "0024", "0026", "0121", "0122"}
COMPAT = {"0014", "0015", "0016", "0017", "0117"}
HMDFS = {"0018", "0019", "0021", "0022", "0025", "0080"}
SYSCALL = {"0113", "0114", "0115"}
# 其余全部 tests/

# k1.13 裁剪变体（原版 k1.12 用，裁剪版加 @k1.13）
VARIANTS = {"0042", "0100", "0105", "0111", "0115", "0119"}


def domain_of(name):
    num = name.split("-")[0]
    if num in PLATFORM:
        return "platform"
    if num in COMPAT:
        return "compat"
    if num in HMDFS:
        return "hmdfs"
    if num in SYSCALL:
        return "syscall"
    return "tests"


def dest_name(name, k13=False):
    """目标文件名：变体补丁在 k1.13 下加 @k1.13 后缀"""
    num = name.split("-")[0]
    if k13 and num in VARIANTS:
        return name.replace(".patch", "@k1.13.patch")
    return name


# 1. 目录骨架
for d in ("patches/platform", "patches/compat", "patches/hmdfs",
          "patches/syscall", "patches/tests", "series", "scripts",
          "knowledge", "meta/3.12.9@k1.13", "meta/3.12.9@k1.12"):
    os.makedirs(os.path.join(REPO, d), exist_ok=True)

# 2. 迁移 k1.12 全部 100 个原版（无后缀）
k12_files = sorted(f for f in os.listdir(K12) if f.endswith(".patch"))
assert len(k12_files) == 100, f"k1.12 补丁数异常: {len(k12_files)}"
for f in k12_files:
    d = domain_of(f)
    shutil.copy(os.path.join(K12, f), os.path.join(REPO, "patches", d, f))

# 3. 迁移 k1.13 的 80 个（覆盖共用原版为格式修复版；变体加后缀）
k13_files = sorted(f for f in os.listdir(K13) if f.endswith(".patch"))
assert len(k13_files) == 80, f"k1.13 补丁数异常: {len(k13_files)}"
k13_entries = []
for f in k13_files:
    d = domain_of(f)
    dst = dest_name(f, k13=True)
    shutil.copy(os.path.join(K13, f), os.path.join(REPO, "patches", d, dst))
    k13_entries.append(f"patches/{d}/{dst}")

# 4. 生成 series
# k1.12: 全部 100 个原版按编号排序
k12_entries = []
for f in k12_files:
    k12_entries.append(f"patches/{domain_of(f)}/{f}")

with open(os.path.join(REPO, "series", "3.12.9@k1.12.series"), "w") as f:
    f.write("# Python 3.12.9 @ Kernel 1.12.0（对应包版本 3.12.9 / 3.12.9.1）\n")
    f.write("# 来源: build_in_harmonyos archives/p/python/3.12.9.1（101 补丁序列，"
            "实际文件 100）\n")
    f.write(f"# 补丁数: {len(k12_entries)}\n\n")
    f.write("\n".join(k12_entries) + "\n")

with open(os.path.join(REPO, "series", "3.12.9@k1.13.series"), "w") as f:
    f.write("# Python 3.12.9 @ Kernel 1.13.0（对应包版本 3.12.9.2）\n")
    f.write("# 2026-10-10 探针实证裁剪: 100 → 80（去除 20 个失效 + 6 个变体裁剪）\n")
    f.write(f"# 补丁数: {len(k13_entries)}\n\n")
    f.write("\n".join(k13_entries) + "\n")

# 5. 统计
total = sum(len(os.listdir(os.path.join(REPO, "patches", d)))
            for d in ("platform", "compat", "hmdfs", "syscall", "tests"))
print(f"✅ 迁移完成")
print(f"   k1.12 series: {len(k12_entries)} 补丁")
print(f"   k1.13 series: {len(k13_entries)} 补丁（含 {sum(1 for e in k13_entries if '@k1.13' in e)} 个变体）")
print(f"   patches/ 总文件: {total}（唯一存储，变体单独计）")
for d in ("platform", "compat", "hmdfs", "syscall", "tests"):
    n = len(os.listdir(os.path.join(REPO, "patches", d)))
    print(f"     {d:10s} {n}")
