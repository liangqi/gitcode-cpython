# Python 3.12.9 @ Kernel 1.12.0 构建说明（历史组合）

> 迁移自 build_in_harmonyos `archives/p/python/3.12.9.1`（2026-04 构建，
> W3 conan create 通过）。对应 `series/3.12.9@k1.12.series`（100 补丁）。
> 本组合面向在役 Kernel 1.12.0 设备；新设备请用 [k1.13 组合](build-3.12.9-k1.13.md)。

## 概要

| 项 | 值 |
|---|---|
| 平台 | HarmonyOS HongMeng Kernel 1.12.0 · aarch64 · musl · Clang 15.0.4 |
| 补丁 | 100（编号 0001-0122；0006/0007/0008/0010 在 k1.12 已不需要，0071-0079 未使用） |
| 测试 | 417 OK / 13 failed / 55 skipped（手工在构建树内执行 regrtest） |

上游测试总数三套口径（申报时须同时写明）：源码清点 914 /
regrtest 可发现 492 / 实执行 492。

## k1.12 时代仍受限（与 k1.13 的差异）

- **fork+exec 被 SELinux 域转换阻断**（python 进程 adhoc_bin 域）
  → compat 层 monkey-patch os.system/os.popen（0014/0015/0117）
- **PTY 不可用**（openpty Permission denied）→ 0041/0046/0083/0084 skip
- sendfile 64-bit 不完整、fcntl 64-bit 不支持
- getgroups/getgrouplist/sched_set* 被 seccomp 阻断 → 0115 五处 skip
- 跨设备 symlink EPERM → 0110 pth symlink skip

完整能力对照见 [capability-matrix.md](capability-matrix.md)。

## compat 层历史缺陷备忘

0014（`_harmonyos_compat.py`）在最初版本存在 `os.popen` 双重
`io.TextIOWrapper` 包装缺陷——`read()` 必抛
`TypeError: can't concat str to bytes`，跨包受害（如 greenlet 3.5.6
上游测试由 skip 变硬 failure）。适配修复已包含在本仓库的 0014 补丁内。
该缺陷在 k1.13 组合中已随 compat 层整体移除而不复存在。

## 构建

构建流程与 k1.13 组合一致（工具链、依赖、Makefile 坑位相同——
坑位表见 [build-3.12.9-k1.13.md](build-3.12.9-k1.13.md)），
差异仅两点：

1. 应用本组合 series（100 补丁）
2. configure 额外带 `--disable-ipv6`（k1.12 IPv6 不可用）
