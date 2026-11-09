# cpython · HarmonyOS PC (OHOS) 适配仓

Python 鸿蒙 PC 原生适配的补丁与构建管理仓。**按版本分支组织**：每个 Python 版本一个分支，分支内包含该版本完整的补丁、series 与一键构建脚本。

## 版本分支索引

| 分支 | 补丁数 | 发布 | 说明 |
|---|---|---|---|
| [`3.12.9`](../tree/3.12.9) | 80（k1.13）/ 101（k1.12） | 存量（stable 渠道） | stable 渠道存量版本，双 series 保留 |
| [`3.12.15`](../tree/3.12.15) | 80 | [v3.12.15](../releases/tag/v3.12.15) | 3.12 系最新 |
| [`3.13.16`](../tree/3.13.16) | 71 | [v3.13.16](../releases/tag/v3.13.16) | |
| [`3.14.8`](../tree/3.14.8) | 68 | [v3.14.8](../releases/tag/v3.14.8) | |
| [`3.15.0`](../tree/3.15.0) | 60 | [v3.15.0](../releases/tag/v3.15.0) | dev 实验渠道 |

## 分支结构（以 `3.13.16` 为例）

```
patches/3.13.16/          该版本全部补丁（五域：platform/compat/hmdfs/syscall/tests）
series/3.13.16@k1.13.series   补丁序列（Kernel 1.13.0）
scripts/build.sh          零参数一键构建（源码 → 补丁 → 编译 → 签名 → tarball → 纯净验证）
scripts/clang-signed.sh   clang 签名 wrapper
scripts/make_dist.sh      制品打包
docs/build-<ver>-k1.13.md 该版本构建坑位档案
```

## 构建

进入目标版本分支：

```sh
git checkout 3.13.16
sh scripts/build.sh
# 产物: ~/python-build/dist/python-<ver>-ohos-aarch64.tar.gz
```

前置依赖（HNP 工具链 / `~/python-build/deps/` / 上游 tgz）见各分支 README。

## 发布

制品通过本仓 Release 分发（tag `v<version>`），并向 [OHPCD distro](https://atomgit.com/OpenHarmonyPCDeveloper/distro) 登记 url/sha256。详见 distro 的 [CONTRIBUTING](https://atomgit.com/OpenHarmonyPCDeveloper/distro/blob/main/CONTRIBUTING.md)。

## 约定

- SOABI 全系统一：`cpython-<ver>-aarch64-linux-ohos`（与 PyPI OHOS wheel 生态一致）
- 补丁跨版本迁移：以相近版本分支为基，干跑（`apply_series.sh`）全绿后方可合入
- main 分支只保留索引与通用脚本，不放版本内容

## 许可

CPython 源码遵循 PSF-2.0（见 NOTICE）；补丁与脚本同 PSF-2.0。
