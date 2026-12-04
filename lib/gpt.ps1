<#
.SYNOPSIS
  把任务派给 Orca 里的 GPT（codex worker），分两阶段：start 发起、collect 收取。

.EXAMPLE
  .\gpt.ps1 -Phase start -SpecFile runtime\gpt-spec.md -Title "GPT 方案"
  .\gpt.ps1 -Phase collect -OutFile runs\xxx\gpt.md
#>
param(
  [Parameter(Mandatory)][ValidateSet('start', 'collect')][string]$Phase,
  [string]$SpecFile = 'D:\lenovo\Documents\collab\runtime\gpt-spec.md',
  [string]$Title = 'GPT 分析',
  [string]$Worktree = 'D:\lenovo\Documents',
  [string]$StateFile = 'D:\lenovo\Documents\collab\runtime\gpt-state.json',
  [string]$OutFile,
  [int]$TimeoutSec = 900
)

$ErrorActionPreference = 'Stop'
$orca = Join-Path $env:LOCALAPPDATA 'Programs\orca\resources\bin\orca.exe'
if (-not (Test-Path $orca)) { throw "找不到 orca CLI: $orca" }

function Get-OrcaStatus {
  try {
    $raw = & $orca status --json 2>&1 | Out-String
    return ($raw -match '"ok": true')
  } catch { return $false }
}

function Ensure-Orca {
  if (Get-OrcaStatus) { return }
  Write-Host '[gpt] Orca 未运行，后台启动'
  $exe = Join-Path $env:LOCALAPPDATA 'Programs\orca\Orca.exe'
  $null = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = "`"$exe`"" }
  $deadline = (Get-Date).AddSeconds(120)
  while ((Get-Date) -lt $deadline -and -not (Get-OrcaStatus)) { Start-Sleep -Seconds 3 }
  if (-not (Get-OrcaStatus)) { throw 'Orca runtime 未在 120s 内就绪' }
}

Ensure-Orca

if ($Phase -eq 'start') {
  if (-not (Test-Path $SpecFile)) { throw "找不到 spec: $SpecFile" }
  $spec = Get-Content $SpecFile -Raw -Encoding UTF8

  $t = (& $orca terminal create --worktree "path:$Worktree" --title 'collab 总控' --json 2>&1 | Out-String) | ConvertFrom-Json
  $handle = $t.result.terminal.handle
  $run = (& $orca orchestration run-create --objective $Title --from $handle --json 2>&1 | Out-String) | ConvertFrom-Json
  $runId = $run.result.runId

  $w = (& $orca orchestration worker-start --agent codex --task-title $Title --spec $spec --worktree "path:$Worktree" --from $handle --timeout-ms ($TimeoutSec * 1000) --json 2>&1 | Out-String) | ConvertFrom-Json
  if (-not $w.ok) { throw "worker-start 失败: $($w | ConvertTo-Json -Compress)" }

  $state = [ordered]@{
    handle   = $handle
    runId    = $runId
    dispatch = $w.result.dispatchId
    task     = $w.result.taskId
    started  = (Get-Date).ToString('s')
  }
  New-Item -ItemType Directory -Force -Path (Split-Path $StateFile) | Out-Null
  $state | ConvertTo-Json | Set-Content $StateFile -Encoding UTF8
  Write-Host "[gpt] 已派发 run=$runId dispatch=$($state.dispatch)"
  return
}

if (-not (Test-Path $StateFile)) { throw "没有 state：$StateFile（先跑 start）" }
$state = Get-Content $StateFile -Raw -Encoding UTF8 | ConvertFrom-Json
$dispatch = $state.dispatch

$deadline = (Get-Date).AddSeconds($TimeoutSec)
$status = ''
while ((Get-Date) -lt $deadline) {
  $show = (& $orca orchestration worker-show --dispatch $dispatch 2>&1 | Out-String)
  if ($show -match 'state=succeeded') { $status = 'succeeded'; break }
  if ($show -match 'state=failed' -or $show -match 'liveness=dead') { $status = 'failed'; break }
  Start-Sleep -Seconds 10
}
if (-not $status) { $status = 'timeout' }
Write-Host "[gpt] worker 结束状态: $status"

$raw = (& $orca orchestration worker-read --dispatch $dispatch --source auto --json 2>&1 | Out-String)
try {
  $j = $raw | ConvertFrom-Json
  $texts = @()
  foreach ($m in $j.result.transcript.messages) {
    foreach ($b in $m.blocks) {
      if ($b.type -eq 'text' -and $b.text) { $texts += $b.text }
    }
  }
  $answer = ($texts | Select-Object -Last 12) -join "`n"
} catch {
  $answer = $raw
}

if (-not $OutFile) { $OutFile = 'D:\lenovo\Documents\collab\runtime\gpt-answer.md' }
@(
  "# GPT worker 输出（dispatch $dispatch，状态 $status）",
  '',
  $answer
) -join "`n" | Set-Content $OutFile -Encoding UTF8
Write-Host "[gpt] 写入 $OutFile"
