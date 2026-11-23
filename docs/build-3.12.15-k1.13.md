# Python 3.12.15 @ Kernel 1.13.0 构建指南

> 2026-10-10 构建 + 验证通过。对应 `series/3.12.15@k1.13.series`（81 补丁，
> 自 3.12.9@k1.13 迁移，**81/81 干净应用零适配**）。
> 测试：**413 OK / 21 failed / 47 skipped**（与 3.12.9 基线 414/21/46 一致，
> 上游安全更新无平台回归）。

## 源码

| 项 | 值 |
|---|---|
| tarball | `Python-3.12.15.tgz`（华为云镜像，官方源直连不可达） |
| sha256 | `de1a241a519e0a3374fea98988d0b52c886743f9d953f23be8269cc7b59c5fab` |

⚠️ 镜像下载需校验 gzip 流完整性（实测出现过截断 19.6MB 假文件）：
`gzip -t Python-3.12.15.tgz`；HMDFS 上 toybox tar 解压大包可能中断，
用 python tarfile 兜底。

## 相对 3.12.9 构建的增量坑位

基础流程与 [build-3.12.9-k1.13.md](build-3.12.9-k1.13.md) 相同（MACHDEP=ohos /
LDSHARED 系修复 / checksharedmods 禁用 / umask C5 / RUNPATH 三模块 / strip），
3.12.15 新增：

1. **libpython3.12.so 必须显式 `make libpython3.12.so`**
   （3.12.9 也是如此，此前未在文档强调——`make` 默认不链 .so）
2. **readline 检测被补丁 fuzz 破坏**（`MODULE_READLINE_STATE=missing`，
   configure 的 readline 检测块未执行；传 LIBREADLINE_CFLAGS/LIBS 环境变量
   也无效）。绕过：手工编译部署——
   ```sh
   clang -c -I. -I./Include -I./Include/internal -I<deps>/readline/include \
     -I<deps>/ncurses/include -DNCURSES_WIDECHAR -fPIC -std=c11 \
     -fvisibility=hidden Modules/readline.c -o Modules/readline.o
   clang -shared -fuse-ld=bfd -Wl,-rpath,'$ORIGIN/../../' \
     -L<readline>/lib -L<ncurses>/lib readline.o -lreadline -lncursesw \
     -o readline.cpython-312-aarch64-linux-ohos.so
   ```
3. **`make install` / `make test` 过程会重新生成 Makefile 并重链模块**
   （sed 修复与签名全部作废）——install 后需重做 checksharedmods 修复；
   **测试不要走 `make test`**（重链后 .so 未签名 → Permission denied），
   用等价直跑：
   ```sh
   PYTHONPATH=$PWD/Lib:$PWD/build/lib.ohos-aarch64-3.12 ./python.exe -m test -j1 ...
   ```
4. **批量签名有静默失败**（约半数 .so 无 .codesign 段但命令 rc=0）——
   签名后必须 `readelf -S | grep codesign` 校验，缺失重签
5. readline.pc 的 `prefix=` 为空 → `-L//lib`（pkg-config 解析失败根源），
   构建 machines 需先修 pc 文件 prefix
