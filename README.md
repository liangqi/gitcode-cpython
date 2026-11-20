# cpython · HarmonyOS PC (OHOS) 适配仓

Python 鸿蒙 PC 原生适配。**按版本分支组织，main 仅做管理**：每个 Python 版本一个分支，分支内包含该版本独立的补丁集、series 与一键构建脚本。main 分支不含任何构建产物。

## 版本分支索引

| 分支 | 补丁数 | 发布 | 说明 |
|---|---|---|---|
| [`3.12.9`](../tree/3.12.9) | 80（k1.13）/ 101（k1.12） | 存量（stable 渠道） | stable 渠道存量版本，双 series 保留 |
| [`3.12.15`](../tree/3.12.15) | 80 | [v3.12.15](../releases/tag/v3.12.15) | 3.12 系最新 |
| [`3.13.16`](../tree/3.13.16) | 71 | [v3.13.16](../releases/tag/v3.13.16) | |
| [`3.14.8`](../tree/3.14.8) | 68 | [v3.14.8](../releases/tag/v3.14.8) | |
| [`3.15.0`](../tree/3.15.0) | 60 | [v3.15.0](../releases/tag/v3.15.0) | dev 实验渠道 |

## 分支结构（以 `3.13.16` 为例）

每个版本分支完全自包含：

```
patches/<version>/         该版本全部补丁（五域：platform/compat/hmdfs/syscall/tests）
series/<version>@k1.13.series  补丁序列
scripts/build.sh           零参数一键构建
scripts/clang-signed.sh    clang 签名 wrapper
scripts/make_dist.sh       制品打包
scripts/strip_debug.sh     debug 符号剥离
docs/build-<ver>-k1.13.md  该版本构建坑位档案
```

## 构建

进入目标版本分支：

```sh
git clone https://atomgit.com/OpenHarmonyPCDeveloper/cpython.git
cd cpython && git checkout 3.13.16
sh scripts/build.sh
```

产出 `dist/python-<version>-ohos-aarch64.tar.gz`。

## 许可

Python Software Foundation License（见 LICENSE），补丁部分遵循原文件许可。
