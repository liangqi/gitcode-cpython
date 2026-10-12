# cpython-harmony — CPython 的 HarmonyOS PC 平行适配社区

CPython 在 HarmonyOS PC（aarch64 / musl / Clang）上的适配补丁社区仓库。
采用**目录方案**（非 git 分支）：补丁按版本存放，series 文件表达
「Python 版本 × 系统内核版本」组合。

## 仓库结构

```
patches/                  # 补丁库：版本优先，两层结构（版本 → 域）
  3.12.9/
    platform/             #   平台识别与构建系统
    compat/               #   平台兼容层（k1.13 组合已移除）
    hmdfs/                #   HMDFS 文件系统限制
    syscall/              #   SELinux/seccomp 内核限制
    tests/                #   上游测试适配
series/                   # ★ 组合定义（有序补丁清单，一个组合一个文件）
  3.12.9@k1.12.series     #   100 补丁（历史）
  3.12.9@k1.13.series     #   80 补丁（探针实证裁剪）
patch-metadata.txt        # 补丁 ↔ 内核能力限制映射（trim_suggest 消费，机器格式）
scripts/
  bootstrap/              # ★ 零 python 依赖工具链（裸机构建机可用）
    probe_kernels.c       #   C 能力探针（fork 隔离防 SIGSYS 强杀）
    probe.sh              #   编译→签名→执行 一键探针
    apply_series.sh       #   按 series 应用补丁（git apply --recount 容错）
    trim_suggest.sh       #   裁剪建议（探针报告 × 元数据 → REMOVE/keep）
  fix_patch.py            # 补丁格式修复（构建出 python 后可用）
docs/
  roadmap-pep11-tier3.md  # 路标：注册 CPython PEP 11 Tier 3（上游合入计划）
  capability-matrix.md    # 内核能力矩阵（三代内核对照）
  build-3.12.9-k1.13.md   # 构建指南（全部坑位）与测试结果
  build-3.12.9-k1.12.md   # 历史组合构建说明
```

## 快速开始

```sh
# 裸机（无 python）从源码构建：
tar -xzf Python-3.12.9.tgz -C src --strip-components=1
sh scripts/bootstrap/apply_series.sh series/3.12.9@k1.13.series src
# 后续构建步骤与坑位见 docs/build-3.12.9-k1.13.md

# 系统内核升级后的裁剪评估：
sh scripts/bootstrap/probe.sh /tmp/probe.txt
sh scripts/bootstrap/trim_suggest.sh /tmp/probe.txt series/3.12.9@k1.13.series
```

## 核心工作流

**系统内核升级**：探针实测新内核能力 → `trim_suggest` 生成裁剪候选 →
逐项构建+测试实证 → 新 series + 变体补丁（`@k1.14` 后缀，原版保留供旧组合）。
（2026-10 从 k1.12 → k1.13 裁剪 20 项，工具已完整复现该人工决策。）

**新增 Python 版本**：`patches/<版本>/` 新子树 + series + 构建档案。
跨大版本构建系统可能变化（如 3.9 setup.py → 3.12 PY_STDLIB_MOD），
补丁通常需重写而非复制。

详见 [CONTRIBUTING.md](CONTRIBUTING.md)。

## 版本策略

- Python 版本扁平：只认上游版本号（3.12.9），无适配后缀
- 组合即 series：`<python>@<kernel>.series`
- 旧内核组合永久保留可构建（在役设备不淘汰）

## 与 build_in_harmonyos 的关系

| 仓库 | 视角 | 内容 |
|---|---|---|
| 本仓库 | 源码适配 | 补丁、series、能力矩阵、工具 |
| build_in_harmonyos | 交付产物 | conanfile.py、CI 流水线、发布归档 |

conan 配方可引用本仓库 series 作为补丁源；补丁演进在此一处提交，下游自动受益。

## 许可

- 补丁为 CPython 衍生作品，遵循 [PSF License Version 2](LICENSE)（见 [NOTICE](NOTICE)）
- 贡献即同意以同一协议授权
