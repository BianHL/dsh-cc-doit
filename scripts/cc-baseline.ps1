# CC_Doit 基线快照 S0（只读）
. (Join-Path $PSScriptRoot 'cc-common.ps1')
$ie = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
$eg = Get-Egress
$dns = @(Get-DnsClientServerAddress -AddressFamily IPv4 | Where-Object { $_.ServerAddresses } | ForEach-Object { [pscustomobject]@{ iface = $_.InterfaceAlias; servers = ($_.ServerAddresses -join ',') } })
$v6 = @(Get-NetIPAddress -AddressFamily IPv6 | Where-Object { $_.IPAddress -notlike 'fe80*' -and $_.IPAddress -ne '::1' } | ForEach-Object { $_.IPAddress })
$browsers = @()
foreach ($b in @('Chrome', 'Edge')) {
  $p = Get-BrowserPrefs $b
  $browsers += [pscustomobject]@{ name = $b; prefs = $p; webrtc = (Get-WebRtcPolicy $p) }
}
$auth = (& cmd.exe /c ('"' + (Join-Path $env:APPDATA 'npm\claude.cmd') + '" auth status') 2>$null | Out-String)
$desk = Get-ClaudeDesktop
$rrBase = Test-ClaudeRouteRule
$claudeRule = [bool]$rrBase.ok
$baseline = [pscustomobject]@{
  ts = (Get-Date).ToString('o')
  proxy = [pscustomobject]@{ enable = $ie.ProxyEnable; server = $ie.ProxyServer }
  egress = $eg
  dns = $dns
  ipv6 = $v6
  browsers = $browsers
  claudeAuth = [pscustomobject]@{ loggedIn = ($auth -match '"loggedIn"\s*:\s*true'); firstParty = ($auth -match '"authMethod"\s*:\s*"claude.ai"'); pro = ($auth -match '"subscriptionType"\s*:\s*"pro"') }
  claudeDesktop = $desk
  claudeRouteRule = $claudeRule
  firewall = [pscustomobject]@{ udpRules = (Get-ClaudeUdpRules).Count; publicEnabled = (Get-PublicFirewallEnabled) }
  tunEnabled = $(if (Test-Path -LiteralPath (Join-Path $Script:V2DIR 'guiConfigs\guiNConfig.json')) { [bool](Get-Content -LiteralPath (Join-Path $Script:V2DIR 'guiConfigs\guiNConfig.json') -Raw | ConvertFrom-Json).TunModeItem.EnableTun } else { $false })
}
$out = Join-Path $StateDir ('baseline-' + (Get-Date).ToString('yyyyMMdd-HHmmss') + '.json')
$json = $baseline | ConvertTo-Json -Depth 8
[System.IO.File]::WriteAllText($out, $json, (New-Object System.Text.UTF8Encoding($false)))
Set-Content -LiteralPath (Join-Path $StateDir 'baseline-latest.json') -Value $json -Encoding UTF8
Write-Output ('BASELINE=' + $out)
Write-Output ('代理: ' + $Script:Proxy + ' (' + $Script:ProxySource + ')')
Write-Output ('出口: ' + $eg.ip + ' / ' + $eg.country + '  代理: ' + $ie.ProxyEnable + '  公网DNS: ' + (($dns | ForEach-Object { $_.servers }) -join ' ; '))
Write-Output ('IPv6: ' + $(if ($v6.Count) { $v6 -join ',' } else { 'none' }) + '  浏览器: ' + (($browsers | ForEach-Object { $_.name + '=' + $_.webrtc }) -join ' , '))
Write-Output ('ClaudeCode: loggedIn=' + $baseline.claudeAuth.loggedIn + ' 桌面端: ' + $(if ($desk) { $desk.Version + ' webrtc=' + $(if ($desk.WebRtcHits) { $desk.WebRtcHits } else { 'none' }) } else { 'not installed' }) + ' 路由规则=' + $claudeRule)
exit 0
