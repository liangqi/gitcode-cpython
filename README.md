# cpython-harmony — CPython 的 HarmonyOS PC 平行适配社区

CPython 在 HarmonyOS PC（aarch64 / musl / Clang）上的适配补丁社区仓库。
**目录方案**（非 git 分支）：补丁原子化唯一存储，series 文件表达
「Python 版本 × 系统内核版本」二维组合。

```
patches/                  # 补丁库：版本优先，两层结构（版本 → 域）
  3.12.9/                 #   每个 python 版本一个子树，自洽独立
    platform/             #     平台识别与构建系统（config.guess/MACHDEP/Makefile...）
    compat/               #     平台兼容层（_harmonyos_compat 等，k1.13 已移除）
    hmdfs/                #     HMDFS 文件系统限制（symlink/hardlink/fallocate）
    syscall/              #     SELinux/seccomp 内核限制（UDS/SIGSYS skip）
    tests/                #     上游测试适配（skip/修复）
    # 同版本不同内核组合的裁剪变体: 文件名加 @k1.13 等后缀，与原版共存
    # （3.9 与 3.12 的补丁无文件级复用——构建系统不同，故按版本独立存放）
series/                   # ★ 组合 = 有序补丁清单（一个组合一个文件）
  3.12.9@k1.12.series     #   100 补丁（历史，迁移自 build_in_harmonyos）
  3.12.9@k1.13.series     #   80 补丁（2026-10-10 探针实证裁剪）
knowledge/
  capability-matrix.txt   # 内核能力矩阵（探针实证数据，跨版本对照）
  patch-metadata.txt      # 补丁 → 规避的能力限制 映射（trim_suggest 消费）
meta/<combo>/manifest.yaml  # 每组合的构建配置、坑位、测试结果
scripts/
  bootstrap/              # ★ 零 python 依赖工具（解决鸡生蛋：裸机构建机无 python）
    probe_kernels.c       #   C 能力探针（fork 隔离防 SIGSYS 强杀）
    probe.sh              #   编译→签名→执行 一键探针
    apply_series.sh       #   按 series 应用补丁（git apply --recount 容错）
    trim_suggest.sh       #   裁剪建议（探针报告 × 元数据 → REMOVE/keep）
    layout_repo.py        #   仓库初始化工具（本仓库搭建时使用，一次性）
  fix_patch.py            # 补丁格式修复（构建出 python 后可用）
```

## 核心工作流

### 场景 A：系统内核升级（如 1.13 → 1.14）

```sh
# 1. 探针：新内核能力实测（裸机可用，只依赖 clang + 签名工具）
sh scripts/bootstrap/probe.sh /tmp/probe.txt

# 2. 裁剪建议：能力矩阵 × 补丁元数据
sh scripts/bootstrap/trim_suggest.sh /tmp/probe.txt series/3.12.9@k1.13.series
#    → [REMOVE] 清单即裁剪候选（2026-10 从 k1.12→k1.13 时人工裁 20 个，
#      该工具已复现同结果）

# 3. 实证：新解禁能力逐项验证后，生成新 series + 更新元数据 + meta 档案
#    （变体裁剪的补丁加 @k1.14 后缀，不动原版——旧组合仍可构建）
```

### 场景 B：裸机首次构建（机器上没有 python）

工具链自举顺序：`probe.sh / apply_series.sh / trim_suggest.sh` 全部为
**sh + C + awk**，只依赖构建 Python 本身就必须具备的组件
（clang、git、binary-sign-tool、toybox awk）——先有工具再编 python，无循环依赖。

构建要点（完整清单见 meta/3.12.9@k1.13/manifest.yaml）：
1. `MACHDEP=ohos` 环境变量传 configure（否则 cross 分支算出 linux，
   所有 ohos skip/回退失效）
2. config.status 后修 Makefile：LDSHARED/BLDSHARED 回 clang -shared、
   LINKFORSHARED 补 export-dynamic、readline LDFLAGS 修正
3. make 前禁 checksharedmods（未签名 .so 不可 import）
4. 构建后 ELF 全量签名方可执行

## 版本策略

- **Python 版本扁平**：仓库只认上游版本号（3.12.9），无 .1/.2 适配后缀
- **组合即 series**：`<python>@<kernel>.series`，变体补丁加 `@k1.14` 等后缀区分
- 旧内核组合永久保留可构建（在役设备不淘汰）

## 与 build_in_harmonyos 的关系

| 仓库 | 视角 | 内容 |
|---|---|---|
| 本仓库 | 源码适配 | 补丁、series、能力矩阵、探针工具 |
| build_in_harmonyos | 交付产物 | conanfile.py、CI 流水线、发布归档 |

conan 配方可引用本仓库 series 作为补丁源；补丁演进在此一处提交，下游自动受益。
