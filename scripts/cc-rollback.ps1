# CC_Doit S6：统一回滚
param([ValidateSet('all','schedule','firewall','webrtc','route')][string]$What = 'all')
. (Join-Path $PSScriptRoot 'cc-common.ps1')
$do = { param($n) ($What -eq 'all') -or ($What -eq $n) }
if (& $do 'schedule') { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'cc-schedule.ps1') -Action remove }
if (& $do 'webrtc')   { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'cc-browser-webrtc.ps1') -Action rollback }
if (& $do 'route')    { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'cc-claude-route.ps1') -Action rollback }
if (& $do 'firewall') {
  if (-not (Test-IsAdmin)) { Write-Output 'FIREWALL_ROLLBACK=需要管理员，跳过' }
  else { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'cc-firewall-udp.ps1') -Action rollback }
}
Write-Output 'ROLLBACK=DONE'
exit 0
