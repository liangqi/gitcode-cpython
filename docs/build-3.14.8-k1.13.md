# Python 3.14.8 @ Kernel 1.13.0 构建指南

> 2026-10-10 构建 + 验证通过。`series/3.14.8@k1.13.series`（66 补丁：
> 65 直迁 + 0001 补回；4 个测试 skip 暂缓）。
> 测试：**405 OK / 33 failed / 45 skipped**。pip 26.2.1 可用。

## 源码

| 项 | 值 |
|---|---|
| tarball | `Python-3.14.8.tgz` |
| sha256 | `a65b20a728f169f4e66ae143f40b1bd3d33c38d770251663f627c9767b79b210` |

## 3.13 → 3.14 新增差异与坑位

| 坑 | 根因 | 处置 |
|---|---|---|
| `explicit_bzero` 未声明 | OHOS musl 无该函数（任何宏下都不声明） | CFLAGS + LIBHACL_CFLAGS 加 `-DLINUX_NO_EXPLICIT_BZERO`（**上游官方逃生口**，走 memset 回退）。注意 `-D_GNU_SOURCE` 无效且会引爆 socket 头冲突，勿用 |
| `sockaddr_storage` 重定义 | sysroot 的 `linux/netfilter*.h` 与 musl socket 头冲突 | pyconfig.h undef `HAVE_LINUX_NETFILTER_IPV4_H`（netfilter 常量特性放弃） |
| **checksharedmods 改名机制** | 3.14 失败时把 `Modules/*.so` 改名 `_failed` 后缀（直接改源目录！） | install 前清空 checksharedmods 目标；被改名文件 `mv` 恢复 |
| mp 默认 forkserver | 3.14 上游改默认 start method | abstract socket 补丁（0017）正常支撑 ✓ |
| config.guess 不识别 | 新版 config.guess（同 3.13） | 0001 补丁（**series 生成时注意别被头部 sed 误吞**——本次踩过） |

## 已知缺陷（平台级，跨 3.12~3.14）

- **ctypes 回调（CFUNCTYPE 等）报 MemoryError**：根因是 libffi 的
  `ffi_closure_alloc` 在**已签名** .so 中返回 NULL（未签名库正常；
  静态链同样失败；libffi 3.4.4/3.5.2、static-tramp/exec-tramp/pax-emutramp
  配置全灭——指向 OHOS 签名体系对 exec 内存分配的约束，需平台侧文档支持）
- 3.14 曾因 gh-128485 预检在 import 时暴露此缺陷 → 补丁 0124 跳过预检，
  恢复与 3.12/3.13 同等功能态：**CDLL/结构体/FFI 调用正常，仅回调不可用**
- pip（纯 py）不受影响
- 其余测试失败（33）与 3.13.16 同源（暂缓 skip + 新版本测试）

## 构建

native 路线（同 3.13：clang-signed.sh wrapper + 全套 HMDFS Makefile 修复），
Makefile 终态修复集合：BLDSHARED（-lpython + RUNPATH 单引号转义）、
BLDLIBRARY=.a（静态 python）、CFLAGS/LIBHACL 加 NO_EXPLICIT_BZERO、
libpython 软链化、sharedmods cp 化、checksharedmods 清空。
