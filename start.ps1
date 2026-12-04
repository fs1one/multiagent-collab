<#
.SYNOPSIS
  一句话开工：把想法丢进来，自动分派 GPT / WorkBuddy，并生成给我的落地清单。

.EXAMPLE
  .\start.ps1 -Idea "做一个带登录和排行榜的贪吃蛇"

.EXAMPLE
  .\start.ps1 -Idea "给选课系统加压测对比实验" -Dir D:\code\course-select

.EXAMPLE
  .\start.ps1 -Idea "先看看分工单，不要立刻派活" -DryRun
#>
param(
  [Parameter(Mandatory)][string]$Idea,
  [string]$Dir = 'D:\lenovo\Documents',
  [string]$Name,
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot

# 没给项目名就从想法里取一段（去标点，最多 12 字）
if (-not $Name) {
  $clean = ($Idea -replace '[\\/:*?"<>|\s，。！？、；：""''（）()【】\[\]{}]', '')
  if ($clean.Length -gt 12) { $clean = $clean.Substring(0, 12) }
  if (-not $clean) { $clean = 'project' }
  $Name = $clean
}

Write-Host "[start] 项目：$Name"
Write-Host "[start] 目标：$Idea"
Write-Host "[start] 目录：$Dir"
if ($DryRun) { Write-Host '[start] DryRun：只生成分工单，不派发 GPT / WorkBuddy' }

$orchestrateArgs = @{ Name = $Name; Goal = $Idea; Dir = $Dir }
if ($DryRun) { $orchestrateArgs.SkipGPT = $true; $orchestrateArgs.SkipWB = $true }

& (Join-Path $here 'orchestrate.ps1') @orchestrateArgs
