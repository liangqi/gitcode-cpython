# Python for HarmonyOS PC — Known Issues

以下为 OHOS 平台级限制（非 Python 适配 bug），在鸿蒙 PC 上属预期行为。
影响范围基于四版全量上游测试（3.12.9 / 3.13.16 / 3.14.8 / 3.15.0）实证。

## 1. HMDFS 文件系统语义差异（~38 项测试）

| 限制 | 表现 | 影响的测试 |
|---|---|---|
| 硬链接 | `os.link()` → EPERM | test_os, test_shutil |
| FIFO/mkfifo | `os.mkfifo()` → EPERM | test_os |
| chmod 权限位 | chmod 后实际权限与 ext4 不同 | test_os, test_stat |
| umask 语义 | umask+mktemp+write → EACCES | test_tempfile |
| symlink 权限传播 | 权限元数据与 Linux 不同 | test_pathlib |
| 文件锁 | fcntl/flock 行为差异 | test_fcntl |

**原因**：HMDFS（鸿蒙分布式文件系统）与 ext4 的 POSIX 兼容层差异。

## 2. PTY 设备 fstat EACCES（~13 项测试）

`os.openpty()` 成功后，对 PTY master/slave fd 执行 `os.fstat()` 返回 EACCES。

影响：test_asyncio 中的 PTY 读管道测试、test_pty。

**原因**：OHOS 内核对 PTY 设备描述符的 fstat 实现返回权限拒绝。

## 3. Locale 数据不完整（~13 项测试）

OHOS 仅支持 `C.UTF-8` locale。缺少 `en_US.UTF-8`、`zh_CN.UTF-8` 等完整 locale 数据。

影响：test_locale、test_strptime、test_codecs 中的 locale 相关分支。

**原因**：OHOS musl 的 locale 数据子集。

## 4. SIGSYS 受限系统调用（~3 项测试）

以下系统调用被 seccomp/SELinux 策略拦截，进程收到 SIGSYS：

| 系统调用 | 用途 |
|---|---|
| `clock_settime` | 设置系统时钟 |
| `setreuid` | 切换用户 ID |
| `chroot` | 修改根目录 |

**原因**：OHOS 内核安全策略（生产环境不可禁用）。

## 5. Socket 协议限制（~1 项测试）

| 协议 | 表现 |
|---|---|
| UDP-Lite (IPPROTO_UDPLITE) | 创建 socket → EACCES |
| AF_UNIX bind | bind() → EPERM（connect 可用） |

**原因**：OHOS 内核网络协议栈限制。

## 已修复的适配问题

| 问题 | 修复 | 版本 |
|---|---|---|
| C 扩展链接 -lintl 失败 | 植入 libintl.a 到 Python lib/ | 全部 5 版 |
| readline/editline SIGSYS (3.13) | 0126-skip 补丁 | 3.13.16 |
| venv PATH symlink | 0125 补丁 | 全部 5 版 |
| CA 证书路径 | 0123 补丁 | 全部 5 版 |

## 待确认项

| 问题 | 状态 | 说明 |
|---|---|---|
| 大缓冲区 Adler-32 (8GB+) | 调查中 | 3.12/3.13 补跑计算错误，可能是 musl 或 OHOS 特有 |
| 子解释器跨线程死锁 (3.12) | 调查中 | 禁用 site 后通过，GIL/threading 交互 |

## 6. Adler-32 大缓冲区溢出（已修复补丁，待重构建）

**根因**：zlib C API 的 `adler32()` 长度参数为 `uInt`（32 位），>4GB 缓冲区被静默截断。

**证据**：5GB 单次调用结果 961152878 ≠ 分块调用结果 971585826。

**修复**：0127 补丁改用 `adler32_z()`（zlib ≥1.2.12 提供的 64 位长度接口）。
补丁已就位，需重构建生效。

**上游状态**：CPython 社区已知问题，类似修复在讨论中。
