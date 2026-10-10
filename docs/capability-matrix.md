# HarmonyOS 内核能力矩阵

探针实证数据，跨内核版本对照。**新内核发布 → 跑探针 → 增加一列**；
补丁裁剪依据本矩阵 + `patch-metadata.txt`（流程见 [CONTRIBUTING.md](../CONTRIBUTING.md)）。

探针工具：`scripts/bootstrap/probe.sh`（输出 `key status detail` 格式）。

## 状态说明

| 状态 | 含义 |
|---|---|
| ok | 能力可用 |
| fail | 受限（syscall 返回 errno，如 EPERM/EACCES） |
| killed | 强杀（SIGSYS 等，进程直接被内核终止） |

## Kernel 1.13.0（2026-10-10 实测 · HarmonyOS 7.0.0.107 · API 26）

| 能力 | 状态 | 备注 |
|---|---|---|
| mkfifo | fail | EPERM（内核限制，HMDFS 下） |
| hardlink | fail | EPERM（HMDFS 不支持 os.link） |
| symlink | ok | 同目录与覆盖均正常 |
| symlink_crossdev | ok | $HOME→/system、/data、/proc 均可 |
| af_unix_bind | fail | EPERM（文件路径 UDS，SELinux/HMAC） |
| af_unix_abstract | ok | abstract namespace 可用 |
| fork_exec | ok | fork+exec 完整可用 |
| openpty | ok | PTY 完整可用 |
| ptmx_open | ok | /dev/ptmx 可访问 |
| chown_self | ok | 含 lchown、chown(0,0) 调用不阻断 |
| getgroups | ok | 含 getgrouplist |
| sendfile_1m | ok | 1MB 数据完整 |
| udp_lite | fail | EACCES（UDP-LITE 协议族被策略禁） |
| af_inet6 | ok | IPv6 完整（k1.12 组合曾 --disable-ipv6） |
| clock_settime | **killed** | SIGSYS(31) 直接杀进程 |
| setreuid | **killed** | SIGSYS(31)，setregid 同类 |
| sched_setscheduler | ok | 含 sched_getscheduler |
| fcntl_lockf64 | ok | 64-bit 偏移锁正常 |
| posix_fallocate | fail | rc=13 EACCES（HMDFS） |
| locale_c_utf8 | ok | 仅 C/POSIX/C.UTF-8/en_US/zh_CN；fr_CA/de_DE/ja_JP 不可用 |
| umask_mktemp_write | fail | umask077 目录不可写（HMDFS 权限模型，chmod 归一化 0o755→0o770） |

## Kernel 1.12.0（2026-04 构建 3.12.9@k1.12 时实证）

相对 1.11.0 解禁：`/proc/self/fd`、vfork、mmap 全场景、IPv6、
posix_spawn(file_actions)、poll、fcntl。

相对 1.13.0 仍受限（上表 ok 的项在此受限）：`fork_exec`（SELinux 域转换
阻断，python 进程 adhoc_bin 域）、`openpty`、`ptmx_open`、`sendfile_1m`、
`fcntl_lockf64`、`getgroups`、`chown_self`、`sched_setscheduler`、
`af_unix_abstract`、`symlink_crossdev`、尾斜杠路径语义。

仍受限（与 1.13 相同）：mkfifo、hardlink、af_unix_bind、udp_lite、
clock_settime SIGSYS、setreuid SIGSYS、部分 locale、HMDFS 权限模型。

## Kernel 1.11.0（由 1.12 组合档案反推）

在 1.12 基础上额外受限：`/proc/self/fd`、vfork、mmap 部分、IPv6、
posix_spawn、poll、fcntl。

> 历史经验：1.11 → 1.12 净减 12 个补丁；1.12 → 1.13 净减 20 个 + 6 个变体裁剪。
> 内核演进持续解禁能力，补丁集应随之收缩——这正是本仓库工作流的核心。
