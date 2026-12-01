# CC_Doit 兜底：Claude 桌面端出站 UDP 全阻断（status|apply|rollback；apply/rollback 需管理员）
param([ValidateSet('status','apply','rollback')][string]$Action = 'status')
. (Join-Path $PSScriptRoot 'cc-common.ps1')
$rules = Get-ClaudeUdpRules
$pub = Get-PublicFirewallEnabled
if ($Action -eq 'status') {
  Write-Output ('UDP_BLOCK_RULES=' + $rules.Count + ' PUBLIC_FIREWALL=' + $pub)
  $rules | ForEach-Object { Write-Output ('  ' + $_.DisplayName + ' | ' + $_.Action + ' | ' + $_.Enabled) }
  if (($rules.Count -eq 0) -and -not $pub) { exit 1 }
  exit 0
}
if (-not (Test-IsAdmin)) { Write-Output 'NEED_ADMIN=请用管理员 PowerShell 重新运行本脚本'; exit 2 }
if ($Action -eq 'apply') {
  Set-NetFirewallProfile -Profile Public -Enabled True
  Get-NetFirewallRule -DisplayName 'Claude Desktop UDP Block*' -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
  $pkg = Get-AppxPackage -Name 'Claude'
  if (-not $pkg) { Write-Output 'DESKTOP=not-installed'; exit 0 }
  $key = 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\Repository\Packages\' + $pkg.PackageFullName
  $sid = (New-Object System.Security.Principal.SecurityIdentifier((Get-ItemProperty -Path $key).PackageSid, 0)).Value
  $app = Join-Path $pkg.InstallLocation 'app\Claude.exe'
  $svc = Join-Path $pkg.InstallLocation 'app\resources\cowork-svc.exe'
  New-NetFirewallRule -DisplayName 'Claude Desktop UDP Block (package)' -Direction Outbound -Action Block -Protocol UDP -Package $sid -Profile Any | Out-Null
  if (Test-Path -LiteralPath $app) { New-NetFirewallRule -DisplayName 'Claude Desktop UDP Block (app)' -Direction Outbound -Action Block -Protocol UDP -Program $app -Profile Any | Out-Null }
  if (Test-Path -LiteralPath $svc) { New-NetFirewallRule -DisplayName 'Claude Desktop UDP Block (cowork)' -Direction Outbound -Action Block -Protocol UDP -Program $svc -Profile Any | Out-Null }
  $n = (Get-ClaudeUdpRules).Count
  Write-Output ('UDP_BLOCK_APPLIED=' + $n)
  if ($n -eq 0) { exit 1 }
  exit 0
}
Get-NetFirewallRule -DisplayName 'Claude Desktop UDP Block*' -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
Set-NetFirewallProfile -Profile Public -Enabled False
Write-Output 'UDP_BLOCK_ROLLED_BACK'
exit 0
