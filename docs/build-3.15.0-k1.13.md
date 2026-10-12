# Python 3.15.0 @ Kernel 1.13.0 构建指南（实验性）

> 2026-10-12 构建 + 验证通过。`series/3.15.0@k1.13.series`（58 直迁 + 6 适配；
> 测试类大量暂缓）。测试：548 文件执行 / 34 failed / 102 skipped。
> **实验性定位**：.0 版本（上游 bugfix 全速期）+ 大量测试 skip 未适配。

## 源码

| 项 | 值 |
|---|---|
| tarball | `Python-3.15.0.tgz`（43.7MB） |
| sha256 | `438596cac081036d3c1d532ab7e733…`（完整值见 distro 配方） |

## 重大利好：上游已吸收大量 OHOS 适配

3.15 主线已包含（社区贡献进上游）：
- `configure` 的 `harmonyos*) MACHDEP="ohos"` 分支 → **0003 核心部分可废弃**
- `posixpath.defpath` 含 `/system/bin` → **0012 可废弃**
- `multiprocessing.util` abstract sockets 含 `"ohos", "harmonyos"` → **0017 可废弃**
- native configure 零 ac_cv 一次通过（MACHDEP=ohos / LDLIBRARY=.so 自动）

## 补丁状态（58 直迁 + 6 适配 + 暂缓）

适配 6 个：0002 config.sub（新版格式）/ 0011 sysconfig / 0013 subprocess /
0123 ssl CA / 0124 _ctypes 预检 / 0002 系列 Makefile 修复仍走构建流程

可废弃候选（待下个 series 整理时清理）：0003 / 0012 / 0017

## 构建坑位（3.14 全套沿用 + 增量）

沿用：clang-signed wrapper、umask C5、libpython 软链、sharedmods cp、
checksharedmods 清空（install 前必须**再次**清空——makesetup 每次重置）、
BLDSHARED rpath（单引号转义）、BLDLIBRARY 静态 python、NO_EXPLICIT_BZERO、
netfilter undef、readline 手编

新增：
- **install 后必须从构建树重部署全部模块**——install 链重置 BLDSHARED 后
  重链的模块无 RUNPATH/无 NEEDED libpython（Module 坏版），一律以
  `make sharedmods`（修复态）产物覆盖 lib-dynload
- PEP 784（zlib-ng）未触发构建变化（sysroot libz 照用）

## 验证

13/13 模块纯净环境 + https + ctypes FFI（CDLL）+ mp forkserver + openpty。
pip 可用。已知缺陷：ctypes 回调（平台级，全系列一致）。
