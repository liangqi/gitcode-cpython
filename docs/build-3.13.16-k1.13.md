# Python 3.13.16 @ Kernel 1.13.0 构建指南

> 2026-10-10 构建 + 验证通过。`series/3.13.16@k1.13.series`（70 补丁：
> 65 直迁 + 5 适配 - 2 废弃 - 9 暂缓）。
> 测试：**400 OK / 27 failed / 43 skipped**（3.12.15 基线 413/21/47；
> 差异 = 9 个暂缓测试 skip 未上 + 3.13 新增测试，见尾部清单）。

## 源码

| 项 | 值 |
|---|---|
| tarball | `Python-3.13.16.tgz` |
| sha256 | `cfac63bddf956deafb1172ca131ae5dcaafd6f95056086e233fca205593ed427` |

## 3.12 → 3.13 关键差异（适配视角）

| 差异 | 影响 | 处置 |
|---|---|---|
| `--with-build-python` 强制同 major.minor | 3.12 作 build python 生成的冻结模块损坏（`-c` 段错误） | **native 构建路线**（不需要 build python） |
| `Lib/sysconfig.py` → `Lib/sysconfig/__init__.py` | 0011 补丁路径变 | 适配 |
| EXT_SUFFIX 去平台段（`cpython-313.so`） | 模块文件名变化 | 无需处理 |
| subprocess/`_use_posix_spawn` 结构变化 | 0013 锚点变 | 适配 |
| config.sub 新版（`linux-musl*-` 格式） | 0002 锚点变 | 适配 |
| uuid 检测重构 | 0024 | **废弃**（上游已做） |
| `uu` 模块移除（PEP 594） | 0060 | **废弃** |
| `Lib/test` 大量演进 | 9 个测试 skip 暂缓 | 后续按实测失败清单补 |

## native 构建路线（重大变化）

3.13 不再走 cross_compiling 路线，改用 **native + clang 签名 wrapper**：

1. **`clang-signed.sh` wrapper**：编译后对 ELF 可执行产物自动签名
   （native configure 的 conftest 必须可执行）
2. `CC=<wrapper> ./configure --enable-shared`（无 --host/--build、
   无 cross sed、无 --with-build-python、无 ac_cv 缓存）
3. **native 的优势**：`uname -s=HarmonyOS` → 0003 补丁的 HarmonyOS* 分支
   全部天然生效——MACHDEP=ohos、LDLIBRARY=.so、LDSHARED/LINKFORSHARED 全对，
   **零 Makefile 变量修复**

## 构建期 HMDFS 修复（config.status 后）

| 修复 | 位置 | 原因 |
|---|---|---|
| umask C5 | config.status | 同 3.12 |
| libpython 软链化 | Makefile libpython$(LDVERSION).so 尾部 `$(LN) -f` → `rm + ln -s` | HMDFS 无硬链接 |
| sharedmods cp 化 | Makefile sharedmods 的 `$(LN) -sf ../../` → `rm + cp` | HMDFS 拒 ln -sf 覆盖 |
| BLDSHARED 加 `-lpython -Wl,-rpath,'$ORIGIN/../..'` | Makefile | 模块显式 NEEDED libpython + 制品自包含；**make 双轮展开坑：单引号包裹 `'-Wl,-rpath,$$ORIGIN/../..'`，裸 `$$` 会被 shell 吃成空/PID** |
| python3.13 静态链 | BLDLIBRARY=libpython$(LDVERSION).a 后 `make python.exe` | 制品 bin 无 RUNPATH，静态+export-dynamic（同 3.12 形态） |

readline 仍需手工编译（同 3.12.15，检测被补丁 fuzz 破坏）。

## 暂缓的 9 个补丁（后续按失败清单补）

0020 0021 0025 0080 0036 0042 0053 0097 0108

测试失败差异（27 vs 21）主因：暂缓 skip 未上 + 3.13 新测试
（free-threading 相关、新 REPL 测试等）。
