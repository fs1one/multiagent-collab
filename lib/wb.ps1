<#
.SYNOPSIS
  把一条任务投给 WorkBuddy 桌面应用，并等待它的回复（可选等待落盘文件）。

.DESCRIPTION
  通道：以 --inspect=9229 启动 WorkBuddy（WMI 启动，脱离当前 job），
  通过主进程 inspector 调 webContents.insertText / sendInputEvent(Enter) 输入，
  再用 executeJavaScript 读回页面文本。

  注意：若当前 WorkBuddy 没开 inspector，本脚本会先结束它再重启（会话数据都在本地/云端，重开即可）。

.PARAMETER PromptFile
  任务正文文件（UTF-8）。

.PARAMETER OutFile
  回复文本落盘路径。

.PARAMETER ExpectFile
  可选：等待这个文件出现（例如要求 WorkBuddy 自己写入的产物）。

.PARAMETER TimeoutSec
  最长等待秒数，默认 300。

.PARAMETER KeepInspector
  结束后保留 9229 调试端口；默认关闭。
#>
param(
  [Parameter(Mandatory)][string]$PromptFile,
  [Parameter(Mandatory)][string]$OutFile,
  [string]$ExpectFile,
  [int]$TimeoutSec = 300,
  [switch]$KeepInspector
)

$ErrorActionPreference = 'Stop'
$lib = $PSScriptRoot
$runtime = 'D:\lenovo\Documents\collab\runtime'
$cdp = Join-Path $lib 'cdp-eval.js'
$node = 'node'

function Test-Cdp {
  try {
    $r = Invoke-WebRequest 'http://127.0.0.1:9229/json/list' -UseBasicParsing -TimeoutSec 2
    return $r.StatusCode -eq 200
  } catch { return $false }
}

function Invoke-Cdp([string]$file) {
  & $node $cdp --file (Join-Path $lib $file) 2>&1 | Out-String
}

if (-not (Test-Cdp)) {
  Write-Host '[wb] inspector 未就绪，重启 WorkBuddy（带 --inspect=9229）'
  Get-Process WorkBuddy -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 3
  $exe = Join-Path $env:LOCALAPPDATA 'Programs\WorkBuddy\WorkBuddy.exe'
  if (-not (Test-Path $exe)) { throw "找不到 WorkBuddy: $exe" }
  $cmd = "`"$exe`" --inspect=9229"
  $null = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = $cmd }
  $deadline = (Get-Date).AddSeconds(90)
  while ((Get-Date) -lt $deadline -and -not (Test-Cdp)) { Start-Sleep -Seconds 2 }
  if (-not (Test-Cdp)) { throw 'WorkBuddy inspector 未在 90s 内就绪' }
  Start-Sleep -Seconds 8   # 等渲染层完成首屏
}

New-Item -ItemType Directory -Force -Path $runtime | Out-Null
Copy-Item $PromptFile (Join-Path $runtime 'prompt.txt') -Force

Write-Host '[wb] 采集基线'
$baseline = (Invoke-Cdp 'expr-body.js') | Out-String

Write-Host '[wb] 新建任务 → 注入 → 发送'
$null = Invoke-Cdp 'expr-nav.js'
$fill = Invoke-Cdp 'expr-fill.js'
if ($fill -notmatch 'hasPrompt|len') { Write-Host "[wb][warn] 注入结果: $($fill.Trim())" }
$send = Invoke-Cdp 'expr-send.js'
Write-Host "[wb] send: $($send.Trim())"

# 以“发送完成时刻”为基准，只有当产物比这一刻更新才算本轮完成
$sendAt = Get-Date
$expectBase = $null
if ($ExpectFile -and (Test-Path $ExpectFile)) { $expectBase = (Get-Item $ExpectFile).LastWriteTime }
if ($expectBase -and $expectBase -lt $sendAt) { $expectBase = $sendAt }

$deadline = (Get-Date).AddSeconds($TimeoutSec)
$lastNew = ''
$settleAt = $null
while ((Get-Date) -lt $deadline) {
  Start-Sleep -Seconds 5
  $body = (Invoke-Cdp 'expr-body.js') | Out-String

  # 取公共前缀，拿到新增内容
  $max = [Math]::Min($body.Length, $baseline.Length)
  $i = 0
  while ($i -lt $max -and $body[$i] -eq $baseline[$i]) { $i++ }
  $new = if ($body.Length -gt $baseline.Length) { $body.Substring($i) } else { '' }

  if ($new.Length -gt 0) {
    $lastNew = $new
    Set-Content -Path $OutFile -Value $new -Encoding UTF8
  }

  if ($ExpectFile -and (Test-Path $ExpectFile)) {
    $wt = (Get-Item $ExpectFile).LastWriteTime
    if (-not $expectBase -or $wt -gt $expectBase) {
      Write-Host "[wb] 产物已更新: $ExpectFile"
      break
    }
  }

  if ($new -match '已完成' -or $new -match 'DONE') {
    if ($new.Length -gt 120) {
      if (-not $settleAt) { $settleAt = (Get-Date).AddSeconds(5) }
      elseif ((Get-Date) -gt $settleAt) { break }
    }
  }
}

if ($lastNew) { Set-Content -Path $OutFile -Value $lastNew -Encoding UTF8 }

if (-not $KeepInspector) {
  try { $null = Invoke-Cdp 'expr-close.js' } catch { }
  Write-Host '[wb] inspector 已关闭'
}

Write-Host "[wb] 回复长度: $($lastNew.Length) → $OutFile"
