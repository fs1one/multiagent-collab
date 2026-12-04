<#
.SYNOPSIS
  只读取 WorkBuddy 当前页面文本（必要时重启带 --inspect=9229 的实例）。
#>
param(
  [string]$OutFile = 'D:\lenovo\Documents\collab\runtime\wb-body.txt',
  [switch]$KeepInspector
)
$ErrorActionPreference = 'Stop'
$lib = $PSScriptRoot
$cdp = Join-Path $lib 'cdp-eval.js'

function Test-Cdp {
  try { return (Invoke-WebRequest 'http://127.0.0.1:9229/json/list' -UseBasicParsing -TimeoutSec 2).StatusCode -eq 200 }
  catch { return $false }
}

if (-not (Test-Cdp)) {
  Get-Process WorkBuddy -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 3
  $exe = Join-Path $env:LOCALAPPDATA 'Programs\WorkBuddy\WorkBuddy.exe'
  $null = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = "`"$exe`" --inspect=9229" }
  $deadline = (Get-Date).AddSeconds(90)
  while ((Get-Date) -lt $deadline -and -not (Test-Cdp)) { Start-Sleep -Seconds 2 }
  if (-not (Test-Cdp)) { throw 'WorkBuddy inspector 未就绪' }
  Start-Sleep -Seconds 8
}

$body = (& node $cdp --file (Join-Path $lib 'expr-body.js') 2>&1 | Out-String)
Set-Content -Path $OutFile -Value $body -Encoding UTF8
Write-Host "[wb-read] $($body.Length) 字符 → $OutFile"

if (-not $KeepInspector) {
  try { $null = & node $cdp --file (Join-Path $lib 'expr-close.js') 2>&1 } catch { }
  Write-Host '[wb-read] inspector 已关闭'
}
