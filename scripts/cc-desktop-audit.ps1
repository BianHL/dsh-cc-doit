# CC_Doit S3：官方桌面端评估（版本/WebRTC 代码/可选 UDP 抽测）
param([switch]$Sample, [int]$SampleSeconds = 30)
. (Join-Path $PSScriptRoot 'cc-common.ps1')
$desk = Get-ClaudeDesktop
if (-not $desk) { Write-Output 'DESKTOP=not-installed'; exit 0 }
Write-Output ('VERSION=' + $desk.Version)
Write-Output ('PATH=' + $desk.InstallPath)
Write-Output ('WEBRTC_HITS=' + $(if ($desk.WebRtcHits) { $desk.WebRtcHits } else { 'none' }))
$rules = Get-ClaudeUdpRules
Write-Output ('UDP_BLOCK_RULES=' + $rules.Count + ' PUBLIC_FW=' + (Get-PublicFirewallEnabled))
if (-not $Sample) { Write-Output 'SAMPLE=skipped (加 -Sample 可做 30 秒空闲 UDP 抽测，会启动并关闭桌面端)'; exit 0 }
Write-Output ('SAMPLE=start (' + $SampleSeconds + 's)')
$aumid = ''
$app = Get-StartApps -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq 'Claude' } | Select-Object -First 1
if ($app) { $aumid = $app.AppID }
if (-not $aumid) { Write-Output 'SAMPLE=skipped (未找到 Claude 开始菜单入口，无法自动启动)'; exit 0 }
Start-Process explorer.exe -ArgumentList ('shell:AppsFolder\' + $aumid)
Start-Sleep -Seconds 12
$pids = @()
$udp = @()
for ($i = 0; $i -lt $SampleSeconds; $i++) {
  $ps = @(Get-Process claude -ErrorAction SilentlyContinue | Where-Object { $_.Path -like '*WindowsApps*' })
  foreach ($p in $ps) {
    if ($pids -notcontains $p.Id) { $pids += $p.Id }
    $u = & powershell.exe -NoProfile -Command ('Get-NetUDPEndpoint -OwningProcess ' + $p.Id + ' -ErrorAction SilentlyContinue | ForEach-Object { $_.LocalAddress + ":" + $_.LocalPort }')
    foreach ($line in $u) { if ($line -and ($udp -notcontains $line)) { $udp += $line } }
  }
  Start-Sleep -Seconds 1
}
Write-Output ('PIDS=' + ($pids -join ','))
Write-Output ('UDP_ENDPOINTS=' + $(if ($udp.Count) { $udp -join ';' } else { 'none' }))
Get-Process claude -ErrorAction SilentlyContinue | Where-Object { $_.Path -like '*WindowsApps*' } | Stop-Process -Force
Write-Output 'SAMPLE=closed'
exit 0
