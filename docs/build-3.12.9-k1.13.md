# Python 3.12.9 @ Kernel 1.13.0 构建指南

> 2026-10-10 构建 + 验证通过。对应 `series/3.12.9@k1.13.series`（80 补丁）。
> 测试：**414 OK / 21 failed / 46 skipped**。

## 源码与补丁

| 项 | 值 |
|---|---|
| tarball | `Python-3.12.9.tgz` |
| sha256 | `45313e4c5f0e8acdec9580161d565cf5fea578e3eabf25df7cc6355bf4afa1ee` |
| 补丁 | 80（自 k1.12 组合的 100 个裁剪：去除 20 + 6 个 @k1.13 变体） |

```sh
tar -xzf Python-3.12.9.tgz -C src --strip-components=1
sh scripts/bootstrap/apply_series.sh series/3.12.9@k1.13.series src
```

## 工具链与依赖

```sh
export PATH=/data/service/hnp/bin:/system/bin:/usr/bin:$PATH
export TMPDIR=$HOME/tmp    # /tmp 只读 (E002)
export CC=clang AR=llvm-ar RANLIB=llvm-ranlib
export CFLAGS="-fPIC -O2 -fuse-ld=bfd"
export PYTHONDONTWRITEBYTECODE=1
```

| 依赖 | 来源 | 形态 |
|---|---|---|
| openssl 1.1.1w | conan 制品仓（ohpcd） | 静态 |
| sqlite3 3.49.1 | conan 制品仓 | 静态（**注意 fts4 未启用 → test_sqlite3 失败**） |
| readline 8.3 | conan 制品仓 | 静态（其 .pc 依赖声明指向不存在的 ncurses/6.6.Z） |
| ncurses 6.6 | conan 制品仓 | 静态宽字符版 libncursesw |
| gdbm 1.24 | conan 制品仓 | 动态（运行时需 LD_LIBRARY_PATH） |
| gettext 0.26 | hnp 预编译 `/data/service/hnp/gettext.org/gettext_0.26` | libintl.a |
| xz 5.8.2 | hnp 预编译 | 静态 |
| libffi 3.4.4 | hnp 预编译 | 动态 |
| bzip2 1.0.8 | hnp 预编译 | 静态 |
| zlib | SDK sysroot 自带 | libz.so |

## configure

```sh
# ⚠️ 前置 sed：未签名 conftest 不可执行，强制跳过 configure 运行时测试
sed -i 's/cross_compiling=no/cross_compiling=yes/g' configure

# ⚠️ CAN_RAW 宏注入：OHOS llvm/sysroot 缺 CAN_RAW_FD_FRAMES/CAN_RAW_JOIN_FILTERS
#    （在 Modules/socketmodule.c 头部插入 #ifndef 兜底定义，见下方坑位表）

MACHDEP=ohos CPPFLAGS="<各依赖 include>" LDFLAGS="<各依赖 lib> -fuse-ld=bfd" \
./configure --prefix=$HOME/python-build/install --enable-shared \
    --build=aarch64-unknown-linux-ohos --host=aarch64-unknown-linux-ohos \
    --with-build-python=python3 --with-openssl=<deps>/openssl \
    ac_cv_file__dev_ptmx=yes
```

**不带 `--disable-ipv6`**——k1.12 起 IPv6 完整可用（探针 af_inet6=ok）。

## 坑位表（config.status 后统一修复 Makefile）

| 变量 | 正确值 | 坑的根因 |
|---|---|---|
| **MACHDEP** | 环境变量预设 `ohos` | cross 分支中 `--host=*-*-linux-ohos` 匹配 `*-*-linux*` → `sys.platform='linux'` → **所有 ohos skip/回退（0113 AF_INET 回退、mkfifo skip 等）全部失效**。configure 仅在 MACHDEP 为空时计算，环境变量预设可绕过 |
| LDSHARED | `clang -shared $(PY_LDFLAGS)` | MACHDEP=ohos 激活 0003 补丁 ohos 分支 → 裸 `ld` → libc/emutls 符号未定义 |
| BLDSHARED | `clang -shared $(PY_CORE_LDFLAGS) $(LIBS)` | `$(LIBS)` 必须带：libpython3.12.so 要静态链入 `-lintl`，否则扩展模块 libintl_* 符号解析失败 |
| LINKFORSHARED | `-Xlinker -export-dynamic` | 0003 的 ohos 分支置空 → python.exe 静态链 libpython 时主程序不导出符号 → dlopen 扩展模块失败 |
| MODULE_READLINE_LDFLAGS | `-L<readline>/lib -L<ncurses>/lib -lreadline -lncursesw` | configure 生成 `-L//lib`（readline.pc 依赖指向不存在的 ncurses/6.6.Z，pkg-config 变量解析为空）且缺 `-lncursesw`（tgoto 符号） |
| checksharedmods | 清空目标 | .so 未签名前 import 检查必失败 |
| config.status | `s/umask 077 && mktemp -d/mktemp -d/g` | HMDFS：umask077 目录不可写 |

> ⚠️ `make install` 过程中 makesetup 会重新生成 Makefile 并可能重链产物——
> 上述修复在 install 前需再执行一次，且**安装树内 ELF 需重新签名**。

## 构建与签名

```sh
make -j1    # HMDFS 并发竞态，必须单线程

# ELF 全量签名（未签名不可执行）：
#   copy → llvm-objcopy --remove-section .codesign
#        → binary-sign-tool sign -selfSign 1 → replace
# 范围：python.exe、libpython3.12.so*、build/**/*.so
```

安装时 `DESTDIR` 用**绝对路径**（相对路径会拼出嵌套目录）；
install 末段 compileall 用 PYTHON_FOR_BUILD（系统解释器）加载本树
`.so` 会符号失败——核心文件已拷完，可忽略后手动补 `lib/libpython3.12.so*`。

## 测试

```sh
export LD_LIBRARY_PATH=<src>:<gdbm>/lib:<libffi>/lib
MAKEFLAGS="-j1" ./python.exe -m test -j1 --timeout=120 \
    --ignore=smtpnet --ignore=test__xxsubinterpreters --ignore=test_interpreters
```

结果：**414 OK / 21 failed / 46 skipped**（16min40s）。

### 失败分类（21）

- **历史已知限制（11）**：test_compileall / test_fcntl / test_import /
  test_pathlib / test_posix / test_shutil / test_socket / test_strptime /
  test_tarfile / test_time / test_os——HMDFS、SELinux、locale musl 子集
- **恢复测试后暴露的平台语义差异（10）**：
  - test_termios：tcdrain/tcflow/tcflush/tcsendbreak 流控 4 函数平台不支持
    （tcgetattr/tcsetattr/winsize 均通过）
  - mp fork 的 misc/processes、asyncio.test_events、main_handling：UDS 文件路径 bind EPERM 子场景
  - test_embed / test_peg_generator / test_capi / test_tools：构建树环境
  - test_sqlite3：conan sqlite3 未启 fts4

### 冒烟验证（全过）

sys.platform='ohos'、全依赖模块 import、openpty、os.popen/os.system 原生、
os.fork + multiprocessing 默认 fork、mp SyncManager（0113 AF_INET 回退生效）、IPv6。

## 制品自包含（发行要求）

对接 ophcd distro 规范（制品装到纯净机器零外部依赖）：

1. **libffi.so.8 / libgdbm.so.6 拷入制品 `lib/`**（hnp/conan 的动态库，纯净机器没有；
   libz 由系统 `/system/lib64/platformsdk/libz.so` 提供，无需打包）
2. **`_ctypes` / `_gdbm` / `readline` 三模块带 RUNPATH `$ORIGIN/../../`**
   （lib-dynload → 制品 lib/；Kernel 1.13.0 实测 `$ORIGIN` 有效）。
   make 传参 `$` 会被吃掉，需手工 clang 重链：
   `clang -shared -fuse-ld=bfd -Wl,-rpath,'$ORIGIN/../../' <objs> -l... -o Modules/xxx.so`
3. **readline NEEDED libpython3.12.so**——python.exe 静态链时不解析，
   RUNPATH 同样解决
4. **ensurepip 安装 pip**（make install 若在 compileall 段中断会漏装；
   `python3.12 -m ensurepip` + pip 脚本 shebang 改 `#!/usr/bin/env python3`）
5. HMDFS 上覆盖已存在文件报 EPERM——先 `rm` 再 `cp`

打包：`sh scripts/make_dist.sh <install-tree> 3.12.9 3.12.9@k1.13 <out>`
（自动清 pyc、装 pip、修 shebang、生成 tar.gz + sha256 + build-meta.json）



PTY 完整（openpty/ptmx + 属性函数）、os.system/os.popen 原生实现
（compat 层 0014/0015/0117 整体移除）、os.fork + mp fork 默认（0016 移除）、
sendfile、fcntl 64-bit、getgroups/chown/getgrouplist、sched_set*、
跨设备 symlink、路径尾斜杠语义、IPv6。
