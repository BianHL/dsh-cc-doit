# CC_Doit S2：Chrome/Edge WebRTC 防泄露（status|apply|rollback）
param([ValidateSet('status','apply','rollback')][string]$Action = 'status')
. (Join-Path $PSScriptRoot 'cc-common.ps1')
function Set-Policy([string]$path, [string]$policy) {
  $raw = Get-Content -LiteralPath $path -Raw
  $bak = $path + '.ccdoit.bak-' + (Get-Date).ToString('yyyyMMdd-HHmmss')
  Copy-Item -LiteralPath $path -Destination $bak -Force
  $has = [regex]::Match($raw, '"webrtc"\s*:\s*\{[^}]{0,400}?"ip_handling_policy"\s*:\s*"[a-z_]+"')
  if ($has.Success) {
    $new = [regex]::Replace($raw, '("webrtc"\s*:\s*\{[^}]{0,400}?"ip_handling_policy"\s*:\s*")[a-z_]+(")', ('1' + $policy + '2'))
  } else {
    $new = $raw -replace '^\{', ('{"webrtc":{"ip_handling_policy":"' + $policy + '","udp_port_range":""},')
  }
  Set-Content -LiteralPath $path -Value $new -NoNewline -Encoding UTF8
  return $bak
}
function Remove-Policy([string]$path) {
  $raw = Get-Content -LiteralPath $path -Raw
  $bak = $path + '.ccdoit.bak-' + (Get-Date).ToString('yyyyMMdd-HHmmss')
  Copy-Item -LiteralPath $path -Destination $bak -Force
  $new = [regex]::Replace($raw, ',"webrtc"\s*:\s*\{[^}]*\}', '')
  $new = [regex]::Replace($new, '"webrtc"\s*:\s*\{[^}]*\}\s*,\s*', '')
  Set-Content -LiteralPath $path -Value $new -NoNewline -Encoding UTF8
  return $bak
}
$results = @()
foreach ($b in @('Chrome', 'Edge')) {
  $pref = Get-BrowserPrefs $b
  if (-not $pref -or -not (Test-Path -LiteralPath $pref)) { $results += [pscustomobject]@{ browser = $b; state = 'not-installed'; detail = '' }; continue }
  $cur = Get-WebRtcPolicy $pref
  if ($Action -eq 'status') {
    $results += [pscustomobject]@{ browser = $b; state = $cur; detail = $pref }
    continue
  }
  $running = @(Get-Process -Name ($(if ($b -eq 'Chrome') { 'chrome' } else { 'msedge' })) -ErrorAction SilentlyContinue).Count
  if ($running -gt 0) { $results += [pscustomobject]@{ browser = $b; state = 'SKIP-browser-running'; detail = '请先完全退出 ' + $b }; continue }
  if ($Action -eq 'apply') {
    $bak = Set-Policy $pref 'disable_non_proxied_udp'
    $results += [pscustomobject]@{ browser = $b; state = 'applied=' + (Get-WebRtcPolicy $pref); detail = ('backup=' + $bak) }
  } else {
    $bak = Remove-Policy $pref
    $results += [pscustomobject]@{ browser = $b; state = 'rolled-back=' + (Get-WebRtcPolicy $pref); detail = ('backup=' + $bak) }
  }
}
foreach ($r in $results) { Write-Output ($r.browser + ' :: ' + $r.state + ' :: ' + $r.detail) }
if ($Action -eq 'status') { if (@($results | Where-Object { $_.state -eq 'disable_non_proxied_udp' }).Count -eq 0) { exit 1 } }
exit 0
