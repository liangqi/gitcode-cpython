# Python 3.12.15 · HarmonyOS PC (OHOS) 发行分支

本分支是 **Python 3.12.15** 的独立发行分支：补丁、构建脚本与本版本一一对应，一键构建出可发布制品。

## 分支内容

```
patches/3.12.15/          本版本全部补丁（80 个，五域：platform/compat/hmdfs/syscall/tests）
series/3.12.15@k1.13.series   补丁序列（Kernel 1.13.0）
scripts/build.sh          零参数一键构建（源码 → 补丁 → 编译 → 签名 → tarball → 纯净验证）
scripts/clang-signed.sh   clang 签名 wrapper（configure conftest 必需）
scripts/make_dist.sh      制品打包（distro 规范命名 + sha256 + build-meta）
docs/build-3.12.15-k1.13.md  本版本构建全记录（坑位档案）
orig/                     0125 补丁的原始参照
```

## 关键补丁

| 编号 | 内容 |
|---|---|
| **0128** | PLATFORM_TRIPLET 对齐工具链三元组 → SOABI=`cpython-312-aarch64-linux-ohos`（修复 3.13 起短后缀与生态分裂） |
| **0127** | zlib adler32 1MiB 分块（绕 zlib-ng ARM 后端内部计数限制） |
| 0125 | venv 基准解释器 realpath（lib64 部分归 0018） |
| 0123 | 系统 CA 路径（纯净环境 HTTPS） |
| 0013/0017/0018/0019/0022/0023 | posix_spawn / abstract sockets / venv lib64 / sendfile / HMDFS 硬链 / ctypes 等 OHOS 适配 |

完整清单见 series 文件。

## 一键构建

前置：HNP 工具链（clang/make/llvm-*/binary-sign-tool）、`~/python-build/deps/`（openssl 1.1.1w、sqlite、readline、ncurses、gdbm）、上游 `Python-3.12.15.tgz`、同版本 build python。

```sh
sh scripts/build.sh
# 产物: ~/python-build/dist/python-3.12.15-ohos-aarch64.tar.gz (+ .sha256 + build-meta.json)
# 内置纯净验证（env -i 零环境变量 HTTPS/SOABI/zlib）
```

构建坑位（CAN_RAW 注入、ssl cache 注入、config.status 源头修复、in-place 签名、libpython whole-archive 链接）已全部固化在脚本内，详见 `docs/build-3.12.15-k1.13.md`。

## 发布

制品通过本仓 Release 分发（tag `v3.12.15`），并向 [OHPCD distro](https://gitcode.com/OpenHarmonyPCDeveloper/distro) 登记 url/sha256。

## 许可

CPython 源码遵循 PSF-2.0（见 NOTICE）；补丁与脚本同 PSF-2.0。
