# 路标：HarmonyOS PC 注册 CPython PEP 11 Tier 3

> 目标：让 `aarch64-unknown-linux-ohos` 成为 CPython 官方注册的 Tier 3（社区维护）
> 平台，基础适配合入上游主线，本仓补丁集缩减至平台特定项。
> 状态：阶段 1 已启动（2026-10-12）｜维护方：OpenHarmony PC Developer 社区

## 阶段 1 进展（2026-10-12）

- 上游查证：config.sub **已接受** `ohos*` / `linux-ohos*-`（2026-05-17 版），
  仅剩 config.guess 检测缺失
- 历史：2024-02 Jonathan Schwender 的 config.sub patch 已生效；
  2026-03 本社区一次提交误发 bug-gnulib（未达 config-patches）
- **已提交（2026-10-12）**：邮件已送达 config-patches@gnu.org 并公开归档
  （lists.gnu.org/archive/html/config-patches/2026-10/msg00000.html），
  发件人 goblinrs@foxmail.com（已订阅）。等待维护者技术审阅。｜维护方：OpenHarmony PC Developer 社区

## 为什么

现状：全部适配由本仓独自背负（每版本 60+ 补丁重新应用），且上游演进可能
随时破坏适配点。注册 Tier 3 后：

- 基础平台适配（config 三元组识别、MACHDEP、defpath 等）**合入上游主线**
- 上游 CI 与回归测试天然保护 OHOS 不被后续提交破坏
- 本仓补丁集预计缩减至 HMDFS/SELinux 签名环境特定项（~40 个）
- 版本跟进成本趋近于零（参考 3.12→3.15 迁移：每次仍有 5-16 个补丁适配）

## 现状证据（2026-10-12 查证）

- PEP 11（https://peps.python.org/pep-0011/）平台表无 ohos/harmonyos
- CPython main 分支 config.sub 无 ohos
- 本仓每次构建出现警告：
  `Platform "aarch64-unknown-linux-ohos" ... not supported by the CPython core team`

## 三阶段路径

### 阶段 1：GNU config 上游（无门槛，可立即启动）

CPython 的 config.guess/config.sub 定期从 GNU config 项目（git.savannah.gnu.org/config.git）
同步——OHOS 三元组支持应先提给该源头，CPython 会自动跟进。

- 材料：本仓 `patches/*/platform/0001-config.guess-*.patch`、`0002-config.sub-*.patch`
  就是现成 patch（含 `aarch64-unknown-linux-ohos` 输出、`ohos*)` case、
  `linux-ohos*` 内核组合验证）
- 提交方式：邮件列表 patch 到 config-maintainers@gnu.org
  （ Savannah 的 patch tracker 亦可）
- 验收：GNU config 官方 config.sub 输出 `aarch64-unknown-linux-ohos` 被接受

### 阶段 2：PEP 11 Tier 3 注册 PR

向 python/cpython 提 PR，在 PEP 11 的 Tier 3 表格添加：

```
aarch64-unknown-linux-ohos  |  OpenHarmony PC Developer 社区
```

- 需要指定：维护者联系方式（社区 issue tracker / 邮箱）
- 论据：本仓已持续维护 3.12→3.15 四个系列的完整适配与制品发布，
  测试结果公开（docs/build-*.md）
- 参考 PR：PEP 730（iOS）、PEP 738（Android）注册时的 PR 形态

### 阶段 3：基础适配代码逐项合入上游

注册完成后，按下表把通用性补丁提为上游 PR（本仓对应补丁随之退役）：

| 本仓补丁 | 上游目标 | 性质 |
|---|---|---|
| 0003 configure.ac（MACHDEP="ohos"、LDLIBRARY、构建变量） | configure.ac `harmonyos*` 分支 | 平台识别，PEP 11 注册后即可合入 |
| 0012 posixpath defpath 含 /system/bin | Lib/posixpath.py | 同 Android 的 /system/bin 处理 |
| 0017 mp abstract sockets 含 ohos | Lib/multiprocessing/util.py | 一行元组扩展 |
| 0011 sysconfig ohos platform | Lib/sysconfig/ | 平台字符串 |
| 0013 subprocess posix_spawn 路径 | Lib/subprocess.py | 与 Android 逻辑并轨 |
| 0123 ssl CA 路径 | Lib/ssl.py（或平台文档） | 系统证书目录 |

**不合入**（保留在本仓）：HMDFS 限制类（0021/0022/0025）、SELinux/seccomp
skip 类（0113-0119）、签名环境特定项——这些属于 OHOS 设备环境差异，
上游不会接受整模块 skip 逻辑，以本仓补丁长期维护。

## 里程碑与验收

| 里程碑 | 验收标准 |
|---|---|
| M1 阶段 1 完成 | GNU config 接受 ohos 补丁 |
| M2 阶段 2 完成 | PEP 11 合入 OHOS 条目 |
| M3 首批代码合入 | CPython 某版本（预计 3.16）自带基础 OHOS 支持，本仓 series 缩减 ≥10 个补丁 |
| M4 收敛 | 本仓仅维护平台环境差异补丁；新版本迁移成本 ≤ 5 个补丁适配 |

## 责任与节奏

- 责任方：OpenHarmony PC Developer 社区（Tier 3 维护者角色）
- 节奏建议：M1 立即可做；M2 与 3.16 开发周期（2027 上半年 feature freeze 前）对齐；
  M3 随 3.16 alpha/beta 推进
- 本文档为活文档，各阶段进展在此更新
