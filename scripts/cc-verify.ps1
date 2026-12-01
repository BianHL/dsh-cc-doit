# CC_Doit 校验矩阵（只读）
param([switch]$Json)
. (Join-Path $PSScriptRoot 'cc-common.ps1')
$rows = New-Object System.Collections.ArrayList
function AddR([string]$n, [bool]$ok, [string]$d, [string]$l) { [void]$rows.Add([pscustomobject]@{ name = $n; ok = $ok; level = $l; detail = $d }) }

$proxyOk = [bool]$Script:Proxy
$ie = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction SilentlyContinue
AddR '本地代理' $proxyOk ('来源=' + $Script:ProxySource + ' 地址=' + $Script:Proxy + ' 系统代理开关=' + $ie.ProxyEnable) 'critical'

if ($proxyOk) {
  $eg = Get-Egress
  AddR '代理出口' ($eg.country -eq $Script:ExpectCountry) ('IP=' + $eg.ip + ' 国家=' + $eg.country + ' 期望=' + $Script:ExpectCountry + ' 来源=' + $eg.source) $(if ($eg.country) { 'critical' } else { 'warn' })
  $via = & curl.exe -s --max-time 20 -x $Script:Proxy 'https://myip.ipip.net/' 2>$null
  $dir = & curl.exe -s --max-time 20 'https://myip.ipip.net/' 2>$null
  AddR '国内直连分流' ([bool]($via -and $dir -and ($via -eq $dir))) '经代理访问国内站点应与直连一致' 'warn'
} else {
  AddR '代理出口' $false '未检测到本地代理（设置 CC_DOIT_PROXY 或开启系统代理）' 'warn'
  AddR '国内直连分流' $false '跳过（未检测到本地代理）' 'warn'
}

foreach ($b in @('Chrome', 'Edge')) {
  $pref = Get-BrowserPrefs $b
  if ($pref -and (Test-Path -LiteralPath $pref)) {
    $v = Get-WebRtcPolicy $pref
    AddR ($b + ' WebRTC') ($v -eq 'disable_non_proxied_udp') ('ip_handling_policy=' + $v) 'critical'
  } else { AddR ($b + ' WebRTC') $false '未安装或找不到配置' 'info' }
}

if ($proxyOk) {
  $api = Get-HttpStatus 'https://api.anthropic.com/v1/models'
  AddR 'Claude 域名走代理' ($api -eq '401') ('api.anthropic.com=' + $api + '（401=正常鉴权拦截）') 'critical'
} else { AddR 'Claude 域名走代理' $false '跳过（未检测到本地代理）' 'warn' }

$rr = Test-ClaudeRouteRule
AddR 'Claude 专属路由规则' $rr.ok ('来源=' + $rr.source) 'warn'

$auth = (& cmd.exe /c ('"' + (Join-Path $env:APPDATA 'npm\claude.cmd') + '" auth status') 2>$null | Out-String)
$ok = ($auth -match '"loggedIn"\s*:\s*true') -and ($auth -match '"authMethod"\s*:\s*"claude.ai"') -and ($auth -match '"subscriptionType"\s*:\s*"pro"')
AddR 'Claude Code 登录' $ok ('firstPartyOAuth=' + ($auth -match '"authMethod"\s*:\s*"claude.ai"') + ' pro=' + ($auth -match '"subscriptionType"\s*:\s*"pro"')) 'critical'

$desk = Get-ClaudeDesktop
$rules = Get-ClaudeUdpRules
$pub = Get-PublicFirewallEnabled
if ($desk) {
  $verFile = Join-Path $StateDir 'desktop-version.txt'
  $prev = ''
  if (Test-Path -LiteralPath $verFile) { $prev = (Get-Content -LiteralPath $verFile -Raw).Trim() }
  if ($prev -and ($prev -ne $desk.Version)) { AddR '桌面端版本变化' $false ('old=' + $prev + ' new=' + $desk.Version + ' -> 需重跑 S3') 'warn' }
  else { AddR '桌面端版本' $true ($desk.Version) 'info' }
  Set-Content -LiteralPath $verFile -Value $desk.Version -Encoding UTF8
  $mitigated = (($rules.Count -gt 0) -and $pub)
  if ($desk.WebRtcHits) { AddR '桌面端 WebRTC 能力' $mitigated ('version=' + $desk.Version + ' hits=' + $desk.WebRtcHits + ' | UDP阻断=' + $rules.Count + ' 公用防火墙=' + $pub) $(if ($mitigated) { 'info' } else { 'warn' }) }
  else { AddR '桌面端 WebRTC 能力' $true ('version=' + $desk.Version + ' hits=none') 'info' }
  AddR '桌面端 UDP 阻断' ($rules.Count -gt 0) ('rules=' + $rules.Count + ' 公用防火墙=' + $pub) 'warn'
} else { AddR '桌面端' $true '未安装' 'info' }

$tunCfg = $false
if ($Script:V2DIR) {
  $cfgFile = Join-Path $Script:V2DIR 'guiConfigs\guiNConfig.json'
  if (Test-Path -LiteralPath $cfgFile) { $g = Get-Content -LiteralPath $cfgFile -Raw | ConvertFrom-Json; $tunCfg = [bool]$g.TunModeItem.EnableTun }
}
AddR 'TUN 模式' $true ('config=' + $tunCfg + '（本 skill 不启用 TUN）') 'info'

$cf = @($rows | Where-Object { (-not $_.ok) -and $_.level -eq 'critical' })
$wf = @($rows | Where-Object { (-not $_.ok) -and $_.level -eq 'warn' })
$overall = if ($cf.Count -gt 0) { 'FAIL' } elseif ($wf.Count -gt 0) { 'WARN' } else { 'PASS' }
$rep = Write-Report 'CC_Doit-verify' $rows $overall ('> 状态目录：' + $StateRoot)
$rec = [pscustomobject]@{ ts = (Get-Date).ToString('o'); overall = $overall; report = $rep; checks = $rows }
($rec | ConvertTo-Json -Depth 5 -Compress) | Add-Content -LiteralPath (Join-Path $LogDir 'verify.jsonl') -Encoding UTF8
if ($Json) { $rec | ConvertTo-Json -Depth 5 } else {
  Write-Output ('OVERALL=' + $overall)
  foreach ($r in $rows) { Write-Output ('[' + $(if ($r.ok) { 'OK' } else { 'NG' }) + '] ' + $r.name + ' :: ' + $r.detail) }
  Write-Output ('REPORT=' + $rep)
}
if ($overall -eq 'FAIL') { exit 1 }
exit 0
