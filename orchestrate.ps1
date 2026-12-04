<#
.SYNOPSIS
  项目协作编排入口：一个项目目标进来，自动分派给 GPT（方案/审计）与 WorkBuddy（产品/文档），
  并为 DSH（本会话的 lead）生成落地清单与汇总目录。

.EXAMPLE
  .\orchestrate.ps1 -Name "snake-v3" -Goal "给贪吃蛇加关卡系统、存档和音效开关" -Dir D:\lenovo\Documents

.NOTES
  角色路由见 roles.md：
    GPT      = 方案设计、代码质量审计、风险与验收标准（推理型）
    WorkBuddy= 产品文案、用户文档、交付说明、表格/清单（表达型）
    DSH      = 拆解、落地实现、验证、汇总（执行型）
#>
param(
  [Parameter(Mandatory)][string]$Name,
  [Parameter(Mandatory)][string]$Goal,
  [string]$Dir = 'D:\lenovo\Documents',
  [switch]$SkipGPT,
  [switch]$SkipWB,
  [int]$GptTimeoutSec = 900,
  [int]$WbTimeoutSec = 300
)

$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$lib = Join-Path $here 'lib'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$run = Join-Path $here "runs\$Name-$stamp"
New-Item -ItemType Directory -Force -Path $run | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $here 'runtime') | Out-Null

Write-Host "[collab] 运行目录: $run"

# ---------- 1. 分工单 ----------
$brief = @"
# 协作分工单 · $Name

**目标**：$Goal
**项目目录**：$Dir
**发起时间**：$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
**Run 目录**：$run

## 角色分工

| 角色 | 载体 | 本轮任务 | 产物 |
|---|---|---|---|
| GPT | Orca codex worker | 拆解技术方案：架构取舍、数据结构/接口、风险清单、验收标准（结论先行，可执行） | ``gpt-plan.md`` |
| WorkBuddy | WorkBuddy 桌面端 | 面向人的部分：功能说明、使用引导、交付说明/更新公告 | ``workbuddy-doc.md`` |
| DSH（lead） | 本会话 | 按 gpt-plan 落地实现 + 自测；汇总三方结果；对冲突做裁决 | 代码改动 + ``report.md`` |

## 验收口径
1. 每条 GPT 建议要么被采纳并落到代码，要么写明不采纳理由；
2. WorkBuddy 的文案必须能对应到实际功能，不写没有的能力；
3. DSH 的改动要能跑起来（脚本/构建/冒烟测试），并有失败回滚点。
"@
$brief | Set-Content (Join-Path $run 'brief.md') -Encoding UTF8

# ---------- 2. GPT：方案 ----------
$gptState = Join-Path $here 'runtime\gpt-state.json'
$gptPlan = Join-Path $run 'gpt-plan.md'
if (-not $SkipGPT) {
  $spec = @"
你是本项目的方案负责人。项目目录：$Dir
目标：$Goal

请只做方案与质量把关，不要写实现代码。输出要求：
1. 结论先行：一段话说清「怎么做、为什么这样做」；
2. 任务拆解：3–7 个可执行步骤，每步写清输入/输出与验收点；
3. 关键设计：数据结构、接口/函数签名、状态机或时序（用文字或伪代码）；
4. 风险与坑：至少 5 条，每条「现象 → 原因 → 规避」；
5. 验收标准：可自动化的检查项优先（命令/断言），手工项其次。

把完整方案写入文件：$gptPlan （UTF-8，Markdown）。
写完后回复一行：PLAN_DONE
"@
  $spec | Set-Content (Join-Path $here 'runtime\gpt-spec.md') -Encoding UTF8
  Write-Host '[collab] 派发 GPT（异步）'
  & (Join-Path $lib 'gpt.ps1') -Phase start -SpecFile (Join-Path $here 'runtime\gpt-spec.md') -Title "方案：$Name" -Worktree $Dir -StateFile $gptState
}

# ---------- 3. WorkBuddy：产品/文档 ----------
$wbDoc = Join-Path $run 'workbuddy-doc.md'
if (-not $SkipWB) {
  $prompt = @"
项目协作任务（Orca 编排）：$Goal

请只做「给人看」的部分，用你的文件写入工具保存到 $wbDoc （UTF-8，Markdown），包含三块：
## 功能说明（3–5 条，每条 ≤25 字）
## 使用引导（5 步，每步 ≤15 字）
## 更新公告（≤120 字）

要求：文案只能描述真实存在的功能，不要编造。写完后只回复：DONE
"@
  $prompt | Set-Content (Join-Path $here 'runtime\wb-prompt.txt') -Encoding UTF8
  Write-Host '[collab] 投递 WorkBuddy（阻塞等待）'
  & (Join-Path $lib 'wb.ps1') -PromptFile (Join-Path $here 'runtime\wb-prompt.txt') -OutFile (Join-Path $run 'workbuddy-reply.txt') -ExpectFile $wbDoc -TimeoutSec $WbTimeoutSec
}

# ---------- 4. 收取 GPT ----------
if (-not $SkipGPT) {
  Write-Host '[collab] 收取 GPT 结果'
  & (Join-Path $lib 'gpt.ps1') -Phase collect -StateFile $gptState -OutFile (Join-Path $run 'gpt-transcript.md') -TimeoutSec $GptTimeoutSec
}

# ---------- 5. 汇总索引 ----------
$report = @"
# $Name · 协作汇总

**目标**：$Goal
**时间**：$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')

## 产物清单
- 分工单：``brief.md``
- GPT 方案：$(if (Test-Path $gptPlan) { '`gpt-plan.md`' } else { '（缺失/跳过）' })
- GPT 过程：$(if (Test-Path (Join-Path $run 'gpt-transcript.md')) { '`gpt-transcript.md`' } else { '（跳过）' })
- WorkBuddy 文档：$(if (Test-Path $wbDoc) { '`workbuddy-doc.md`' } else { '（缺失/跳过）' })
- WorkBuddy 回复：$(if (Test-Path (Join-Path $run 'workbuddy-reply.txt')) { '`workbuddy-reply.txt`' } else { '（跳过）' })

## DSH（lead）待办
1. 读 ``gpt-plan.md``，按「任务拆解」逐步落地；
2. 每条建议标注采纳/不采纳及理由；
3. 跑验收检查，把命令与结果贴到本节下方；
4. 用 ``workbuddy-doc.md`` 校对功能描述是否与实际一致；
5. 把最终状态回填本文件，并向用户汇报。

## 落地记录（DSH 填写）
- [ ] 步骤 1
- [ ] 步骤 2
- [ ] 验收命令与输出
- [ ] 文档校对结论
"@
$report | Set-Content (Join-Path $run 'report.md') -Encoding UTF8

Write-Host "[collab] 完成。打开: $(Join-Path $run 'report.md')"
Get-ChildItem $run | Select-Object Name, Length | Format-Table -AutoSize
