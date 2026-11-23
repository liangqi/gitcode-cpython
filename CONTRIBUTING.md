# 贡献指南

感谢参与 CPython 的 HarmonyOS PC 适配社区！本仓库采用目录方案管理
「Python 版本 × 系统内核版本」组合，贡献请遵循以下流程。

## 仓库结构速览

- `patches/<python版本>/<域>/` — 补丁（版本优先两层结构）
- `series/<python>@<kernel>.series` — 组合定义（有序补丁清单）
- `patch-metadata.txt` — 补丁 ↔ 内核能力限制映射（工具消费，勿改为 markdown）
- `docs/` — 构建指南与能力矩阵文档
- `scripts/bootstrap/` — 零 python 依赖工具链

## 场景一：系统内核升级（如 1.13 → 1.14）

```sh
# 1. 在新系统上跑能力探针（裸机可用）
sh scripts/bootstrap/probe.sh /tmp/probe.txt

# 2. 生成裁剪建议
sh scripts/bootstrap/trim_suggest.sh /tmp/probe.txt series/3.12.9@k1.13.series

# 3. 对 [REMOVE] 清单逐项人工验证（构建 + 测试实证，勿只信探针）

# 4. 产出新组合：
#    - 部分失效的补丁 → 裁剪版加 @k1.14 后缀，原版保留（旧组合仍可构建）
#    - 整体失效的补丁 → 新 series 不再引用（原文件保留）
#    - series/3.12.9@k1.14.series + patch-metadata.txt 增补条目
#    - docs/build-*.md 增补构建档案（含新发现的坑位）
#    - docs/capability-matrix.md 增加新内核一列
```

## 场景二：新增 Python 版本（如 3.13）

1. `patches/3.13.x/` 建子树，从最接近的组合迁移改写补丁
   （注意：跨大版本构建系统可能变化，如 3.9 setup.py → 3.12 PY_STDLIB_MOD，
   补丁通常需要重写而非直接复制）
2. 新建 series + 元数据 + 构建档案
3. 构建与测试结果如实回填 docs/（含失败项与根因分类）

## 补丁规范

- **命名**：`NNNN-简述[-@kernel 变体后缀].patch`，NNNN 为序号（同一 python 版本内递增）
- **格式**：必须通过 `git apply --check --recount`；禁邮件签名尾巴、
  hunk 内空行必须有前导空格（可用 `python3 scripts/fix_patch.py --dry-run` 自检）
- **最小化**：一个补丁只做一件事；测试 skip 类补丁必须注明规避的具体能力限制
  （同步登记 `patch-metadata.txt`）
- **禁止**：patches/ 中新增 `__OHOS__` 空壳宏（例外须 PR 说明理由）

## 提交与评审

- 一个 PR 一个主题：新组合 / 补丁修复 / 文档，不混提
- commit message 遵循 `type: 摘要`（init/refactor/docs/fix/...）
- 新 series 必须附：探针报告 + 测试结果（ok/failed/skipped + 失败根因分类）

## 探针与测试口径

- 能力探针结论只代表 syscall 行为，**不等于功能完整**——
  裁剪补丁前必须实际构建 + 跑上游测试套件验证
- 测试命令与口径见 `docs/build-3.12.9-k1.13.md`（-j1 单线程等平台约束）
