# 为什么"重复的条件"不等于"可以改写"

语言模型能看出两处条件写法相同，但仅凭文本无法判断删掉其中一处是否安全。
下面这个例子把问题摆出来，并说明一个有界分析器能在两边各放上什么。

自行运行：`cd docs/examples/motivating && moon test`。下文引用的分析器输出来自
已发布的 v0.0.4，原始响应归档在
[`motivating/verification.md`](motivating/verification.md)。

## 三个函数

```moonbit
pub fn repeated(alpha_flag : Bool, beta_flag : Bool) -> Int {
  let mut n = 0
  if alpha_flag && beta_flag { n += 1 }
  if alpha_flag && beta_flag { n += 2 }
  n
}

pub fn state_changes(alpha_flag : Bool, beta_flag : Bool) -> Int {
  let mut enabled = alpha_flag
  let mut n = 0
  if enabled && alpha_flag { n += 1 }
  enabled = beta_flag
  if enabled && alpha_flag { n += 2 }
  n
}

pub fn repeated_rewrite(alpha_flag : Bool, beta_flag : Bool) -> Int {
  if alpha_flag && beta_flag { 3 } else { 0 }
}
```

`repeated_rewrite` 对 `repeated` 是正确的；对 `state_changes` 则是错的：
取 `alpha_flag = true, beta_flag = false` 时，原函数返回 1，改写返回 0，
因为两次判定之间 `enabled` 被重新赋值。

## rille 0.0.4 报告了什么

```bash
rille scan --module /abs/docs/examples/motivating --target native \
  --profile evidence --out /abs/analysis/motivating
rille findings --db /abs/analysis/motivating --limit 10 --max-output-bytes 16384
```

得到两个候选：

- `cand-922f1dd1…`：`repeated` 中的条件 `` `alpha_flag && beta_flag` `` 重复；
- `cand-9a45ec49…`：`state_changes` 中的条件 `` `enabled && alpha_flag` `` 重复。

再用 `rille inspect --id <候选> --view evidence` 读取原子命题。第一个候选：
`same_condition_text`、`same_lexical_bindings`、`same_reaching_definition`、
`value_stability`、`same_region_kind` 与 `predicate_equivalence` 为 **proven**；
`same_runtime_value` 与 `region_compatibility` 为 **unknown**。第二个候选：
`same_reaching_definition` 为 **refuted**，`predicate_equivalence` 为
**unknown**，`unsupported_semantics` 为 **unknown**。

两个候选的 `obligation_status` 仍然都是 `unknown`：存在未证明的必然义务，
且没有指明具体改写。这正是预期行为——分析器把问题缩小，但不替你回答。

## 独立判据

模块里的测试穷举四个 `Bool` 输入，并用字面期望值作判据：

- `repeated` 与 `repeated_rewrite` 在四个输入上相等；
- `state_changes` 在 `(true,false)`、`(false,true)`、`(true,true)`、
  `(false,false)` 上分别为 1、0、3、0，因此同一个改写对第一个输入给出不同结果。

`moon test` 输出 `Total tests: 2, passed: 2, failed: 0.`。这是针对这些全函数、
有限 `Bool` 输入、且仅在所测目标上的精确判据；它不证明其他输入、其他类型或
其他后端。

## 哪些是自动的，哪些必须人工判断

| 自动完成 | 需要人工审查 |
| --- | --- |
| 清单、候选标识、首个位点 | 重复的文本是否是同一个问题 |
| 原子命题及其判定 | 命题的假设是否可接受 |
| 有界的局部决策图 | 整个改写是否正确 |
| — | 改动是否更快或更省内存 |

结构候选本身、以及单条已证明的原子命题，都不是改写的证明；"义务都成立"
也不等于"改写正确"。性能结论需要成对测量，结构计数不是性能数据。

## 细则

- 有限模型只覆盖两个 `Bool` 参数与受支持的连接词；其余内容报告为
  `unsupported_semantics: unknown`，而不是默认成立。
- `unknown` 是一个答案，不是失败：它说明还有什么没有被确立。
- 候选 id 绑定源码快照；源码变化后旧 id 失效。
- 原始输出、完整命令与工具链版本见
  [`motivating/verification.md`](motivating/verification.md)。
