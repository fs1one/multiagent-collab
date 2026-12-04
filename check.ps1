<#
.SYNOPSIS
  开工前自检：Orca / GPT(codex) / WorkBuddy 三条链路是否就绪。
#>
$ErrorActionPreference = 'Continue'
$rows = @()

# 1. Orca runtime
$orca = Join-Path $env:LOCALAPPDATA 'Programs\orca\resources\bin\orca.exe'
$orcaOk = $false
if (Test-Path $orca) {
  try { $raw = & $orca status --json 2>&1 | Out-String; $orcaOk = ($raw -match '"ok": true') } catch { }
}
$rows += [pscustomobject]@{ 链路 = 'Orca runtime'; 状态 = $(if ($orcaOk) { '就绪' } else { '未运行（脚本会自动拉起）' }) }

# 2. GPT：codex CLI + Orca 识别
$codexShim = Join-Path $env:APPDATA 'npm\codex.cmd'
$codexCli = Join-Path $env:USERPROFILE '.codex\.sandbox-bin\codex.exe'
$codeModeHost = Join-Path $env:USERPROFILE '.codex\.sandbox-bin\codex-code-mode-host.exe'
$gptState = if ((Test-Path $codexShim) -and (Test-Path $codexCli)) { '就绪' } else { '缺 codex 垫片/CLI' }
if ((Test-Path $codexCli) -and -not (Test-Path $codeModeHost)) { $gptState += '（缺 code-mode-host，shell 会失败）' }
$rows += [pscustomobject]@{ 链路 = 'GPT codex'; 状态 = $gptState }

# 3. WorkBuddy 桌面端
$wbExe = Join-Path $env:LOCALAPPDATA 'Programs\WorkBuddy\WorkBuddy.exe'
$wbProc = @(Get-Process WorkBuddy -ErrorAction SilentlyContinue).Count
$cdp = $false
try { $cdp = (Invoke-WebRequest 'http://127.0.0.1:9229/json/list' -UseBasicParsing -TimeoutSec 2).StatusCode -eq 200 } catch { }
$wbState = if (-not (Test-Path $wbExe)) { '未安装' } elseif ($cdp) { '就绪（调试口已开）' } elseif ($wbProc -gt 0) { '在运行，调试口未开（脚本会重启一次）' } else { '未运行（脚本会拉起）' }
$rows += [pscustomobject]@{ 链路 = 'WorkBuddy'; 状态 = $wbState }

# 4. 脚本与 node
$nodeOk = [bool](Get-Command node -ErrorAction SilentlyContinue)
$rows += [pscustomobject]@{ 链路 = 'node'; 状态 = $(if ($nodeOk) { '就绪' } else { '缺失，WorkBuddy 通道不可用' }) }
$rows += [pscustomobject]@{ 链路 = '脚本'; 状态 = $(if (Test-Path 'D:\lenovo\Documents\collab\orchestrate.ps1') { '就绪' } else { '缺失' }) }

$rows | Format-Table -AutoSize
Write-Host ''
Write-Host '开工：& D:\lenovo\Documents\collab\start.ps1 -Idea "你要做什么"'
