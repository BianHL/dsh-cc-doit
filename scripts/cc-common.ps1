# CC_Doit 公共库（由其他脚本 dot-source）
$ErrorActionPreference = 'SilentlyContinue'
$Script:SkillRoot = Split-Path -Parent (Split-Path -Parent $PSCommandPath)
if ($env:CC_DOIT_STATE) { $Script:StateRoot = $env:CC_DOIT_STATE } else { $Script:StateRoot = Join-Path $env:LOCALAPPDATA 'CC_Doit' }
$Script:StateDir  = Join-Path $StateRoot 'state'
$Script:LogDir    = Join-Path $StateRoot 'logs'
$Script:ReportDir = Join-Path $StateRoot 'reports'
New-Item -ItemType Directory -Force -Path $StateDir, $LogDir, $ReportDir | Out-Null

$Script:ConfigFile = Join-Path $StateRoot 'config.json'
$Script:Config = [pscustomobject]@{ proxy = ''; v2dir = ''; expectCountry = '' }
if (Test-Path -LiteralPath $Script:ConfigFile) {
  try {
    $jc = Get-Content -LiteralPath $Script:ConfigFile -Raw | ConvertFrom-Json
    if ($jc.proxy) { $Script:Config.proxy = [string]$jc.proxy }
    if ($jc.v2dir) { $Script:Config.v2dir = [string]$jc.v2dir }
    if ($jc.expectCountry) { $Script:Config.expectCountry = [string]$jc.expectCountry }
  } catch { }
}

function Find-V2RayNDir {
  $cands = @()
  if ($env:CC_DOIT_V2DIR) { $cands += $env:CC_DOIT_V2DIR }
  if ($Script:Config.v2dir) { $cands += $Script:Config.v2dir }
  $cands += @(
    (Join-Path $env:LOCALAPPDATA 'v2rayN\v2rayN-windows-64'),
    (Join-Path $env:ProgramFiles 'v2rayN\v2rayN-windows-64'),
    (Join-Path $env:ProgramFiles 'v2rayN')
  )
  foreach ($drv in @(Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue)) {
    if (-not $drv.Root) { continue }
    foreach ($name in @('v2rayN', 'v2rayN-windows-64', 'v2rayN-Core')) {
      $p = Join-Path $drv.Root $name
      if (Test-Path -LiteralPath $p) { $cands += $p; $cands += (Join-Path $p 'v2rayN-windows-64') }
    }
    foreach ($d in @(Get-ChildItem -LiteralPath $drv.Root -Directory -Filter '*v2ray*' -ErrorAction SilentlyContinue | Select-Object -First 8)) {
      $cands += $d.FullName
      $cands += (Join-Path $d.FullName 'v2rayN-windows-64')
      foreach ($sub in @(Get-ChildItem -LiteralPath $d.FullName -Directory -ErrorAction SilentlyContinue | Select-Object -First 8)) {
        $cands += $sub.FullName
        $cands += (Join-Path $sub.FullName 'v2rayN-windows-64')
      }
    }
  }
  foreach ($c in $cands) {
    if ($c -and (Test-Path -LiteralPath (Join-Path $c 'guiConfigs\guiNConfig.json'))) { return $c }
  }
  return $null
}

function Get-ListeningProxyPort {
  $names = @('xray', 'v2ray', 'v2rayN', 'sing-box', 'mihomo', 'clash', 'clash-verge', 'verge', 'naive', 'trojan', 'hysteria', 'tuic', 'ss-local', 'shadowsocks', 'nekoray', 'nekobox', 'matsuri', 'qv2ray', 'flclash', 'hysteria2')
  foreach ($c in @(Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue)) {
    $addr = $null
    try { $addr = [System.Net.IPAddress]::Parse([string]$c.LocalAddress) } catch { continue }
    if (-not $addr -or -not $addr.IsLoopback) { continue }
    $proc = Get-Process -Id $c.OwningProcess -ErrorAction SilentlyContinue
    if (-not $proc) { continue }
    foreach ($n in $names) { if ($proc.ProcessName -like ('*' + $n + '*')) { return [int]$c.LocalPort } }
  }
  return 0
}

function Find-LocalProxy {
  if ($env:CC_DOIT_PROXY) { return [pscustomobject]@{ url = $env:CC_DOIT_PROXY; source = 'env:CC_DOIT_PROXY' } }
  if ($Script:Config.proxy) { return [pscustomobject]@{ url = $Script:Config.proxy; source = 'config:config.json' } }
  $ie = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction SilentlyContinue
  if ($ie -and $ie.ProxyEnable -eq 1 -and $ie.ProxyServer) {
    $srv = ([string]$ie.ProxyServer -split ';')[0]
    if ($srv -match '^([^:]+):(\d+)$') { return [pscustomobject]@{ url = ('http://' + $Matches[1] + ':' + $Matches[2]); source = 'system-proxy' } }
    if ($srv -match '=(?:https?|socks)=?([^:]+):(\d+)$') { return [pscustomobject]@{ url = ('http://' + $Matches[1] + ':' + $Matches[2]); source = 'system-proxy' } }
  }
  if ($Script:V2DIR) {
    $cfgf = Join-Path $Script:V2DIR 'guiConfigs\guiNConfig.json'
    if (Test-Path -LiteralPath $cfgf) {
      try {
        $j = Get-Content -LiteralPath $cfgf -Raw | ConvertFrom-Json
        foreach ($in in @($j.Inbound)) {
          if ($in -and $in.LocalPort) {
            $loop = [System.Net.IPAddress]::Loopback.ToString()
            return [pscustomobject]@{ url = ('http://' + $loop + ':' + $in.LocalPort); source = ('v2rayN:' + $in.Protocol) }
          }
        }
      } catch { }
    }
  }
  foreach ($v in @('HTTPS_PROXY', 'HTTP_PROXY', 'ALL_PROXY')) {
    $val = [Environment]::GetEnvironmentVariable($v)
    if ($val) { return [pscustomobject]@{ url = $val; source = ('env:' + $v) } }
  }
  $pp = Get-ListeningProxyPort
  if ($pp -gt 0) {
    $loop = [System.Net.IPAddress]::Loopback.ToString()
    return [pscustomobject]@{ url = ('http://' + $loop + ':' + $pp); source = 'listening-proxy-client' }
  }
  return [pscustomobject]@{ url = ''; source = '(未检测到)' }
}

$Script:V2DIR = Find-V2RayNDir
$pInfo = Find-LocalProxy
$Script:Proxy = $pInfo.url
$Script:ProxySource = $pInfo.source
$Script:ProxyPort = 0
if ($Script:Proxy -match ':(\d+)/?$') { $Script:ProxyPort = [int]$Matches[1] }
if ($env:CC_DOIT_EXPECT_COUNTRY) { $Script:ExpectCountry = $env:CC_DOIT_EXPECT_COUNTRY }
elseif ($Script:Config.expectCountry) { $Script:ExpectCountry = $Script:Config.expectCountry }
else { $Script:ExpectCountry = 'JP' }

function Get-HttpStatus([string]$url, [int]$timeoutSec = 20) {
  $xa = @()
  if ($Script:Proxy) { $xa = @('-x', $Script:Proxy) }
  $r = & curl.exe -s -o NUL -w '%{http_code}' --max-time $timeoutSec @xa $url 2>$null
  return ($r | Out-String).Trim()
}
function Get-HttpBody([string]$url, [int]$timeoutSec = 20) {
  $xa = @()
  if ($Script:Proxy) { $xa = @('-x', $Script:Proxy) }
  $r = & curl.exe -s --max-time $timeoutSec @xa $url 2>$null
  return ($r | Out-String).Trim()
}
function Get-Egress {
  $o = [pscustomobject]@{ ip = ''; country = ''; source = '' }
  $body = Get-HttpBody 'http://ip-api.com/json/?fields=query,countryCode'
  if ($body -match '"countryCode"\s*:\s*"([A-Z]{2})"') { $o.country = $Matches[1]; $o.source = 'ip-api' }
  if ($body -match '"query"\s*:\s*"([0-9\.]+)"') { $o.ip = $Matches[1] }
  if (-not $o.country) {
    $trace = Get-HttpBody 'https://www.cloudflare.com/cdn-cgi/trace'
    if ($trace -match 'loc=([A-Z]{2})') { $o.country = $Matches[1]; $o.source = 'cloudflare' }
    if (-not $o.ip -and $trace -match 'ip=([0-9\.]+)') { $o.ip = $Matches[1] }
  }
  if (-not $o.ip) { $o.ip = (Get-HttpBody 'https://api.ipify.org') }
  return $o
}
function Get-WebRtcPolicy([string]$prefsPath) {
  if (-not (Test-Path -LiteralPath $prefsPath)) { return '(no prefs file)' }
  $raw = Get-Content -LiteralPath $prefsPath -Raw
  $m = [regex]::Match($raw, '"webrtc"\s*:\s*\{[^}]{0,400}?"ip_handling_policy"\s*:\s*"([a-z_]+)"')
  if ($m.Success) { return $m.Groups[1].Value }
  return '(not set)'
}
function Get-BrowserPrefs([string]$name) {
  if ($name -eq 'Chrome') { return (Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data\Default\Preferences') }
  if ($name -eq 'Edge')   { return (Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\User Data\Default\Preferences') }
  return $null
}
function Get-ClaudeDesktop {
  $pkg = Get-AppxPackage -Name 'Claude'
  if (-not $pkg) { return $null }
  $asar = Join-Path $pkg.InstallLocation 'app\resources\app.asar'
  $hits = @()
  if (Test-Path -LiteralPath $asar) {
    $txt = [System.Text.Encoding]::ASCII.GetString([System.IO.File]::ReadAllBytes($asar))
    foreach ($k in @('RTCPeerConnection', 'getUserMedia', 'iceServers', 'stun:')) { if ($txt.Contains($k)) { $hits += $k } }
  }
  return [pscustomobject]@{ Version = [string]$pkg.Version; InstallPath = $pkg.InstallLocation; Asar = $asar; WebRtcHits = ($hits -join ',') }
}
function Get-ClaudeUdpRules {
  return @(Get-NetFirewallRule -DisplayName 'Claude Desktop UDP Block*' -ErrorAction SilentlyContinue | Where-Object { $_.Enabled -eq 'True' -and $_.Action -eq 'Block' })
}
function Get-PublicFirewallEnabled {
  $pf = Get-NetFirewallProfile -Profile Public -ErrorAction SilentlyContinue
  if ($pf) { return [bool]$pf.Enabled }
  return $false
}
function Test-IsAdmin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  $pr = New-Object Security.Principal.WindowsPrincipal($id)
  return $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
function Get-XrayConfigCandidates {
  $paths = @()
  if ($Script:V2DIR) {
    $paths += @(
      (Join-Path $Script:V2DIR 'binConfigs\config.json'),
      (Join-Path $Script:V2DIR 'bin\xray\config.json'),
      (Join-Path $Script:V2DIR 'config.json'),
      (Join-Path $Script:V2DIR 'guiConfigs\config.json')
    )
    Get-ChildItem -Path $Script:V2DIR -Recurse -Depth 2 -Filter 'config.json' -File -ErrorAction SilentlyContinue | ForEach-Object { $paths += $_.FullName }
  }
  Get-ChildItem -Path $env:TEMP -Directory -Filter '*v2ray*' -ErrorAction SilentlyContinue | Select-Object -First 5 | ForEach-Object { $paths += (Join-Path $_.FullName 'config.json') }
  return ($paths | Select-Object -Unique)
}
function Test-ClaudeRouteRule {
  foreach ($p in Get-XrayConfigCandidates) {
    if ($p -and (Test-Path -LiteralPath $p)) {
      try { $t = Get-Content -LiteralPath $p -Raw } catch { continue }
      if ($t -and $t.Contains('anthropic.com')) { return [pscustomobject]@{ ok = $true; source = $p } }
    }
  }
  if (-not $Script:V2DIR) { return [pscustomobject]@{ ok = $false; source = 'v2rayN-not-found' } }
  $db = Join-Path $Script:V2DIR 'guiConfigs\guiNDB.db'
  $cfg = Join-Path $Script:V2DIR 'guiConfigs\guiNConfig.json'
  $py = (Get-Command python -ErrorAction SilentlyContinue).Source
  if ($py -and (Test-Path -LiteralPath $db) -and (Test-Path -LiteralPath $cfg)) {
    $pyFile = Join-Path $Script:StateDir 'cc-route-check.py'
    $code = @'
import sqlite3, json
DB = r"__DB__"
CFG = r"__CFG__"
try:
    cfg = json.load(open(CFG, encoding="utf-8-sig"))
    active = str(cfg["RoutingBasicItem"]["RoutingIndexId"])
    con = sqlite3.connect(DB); con.text_factory = lambda b: b.decode("utf-8", "replace")
    cur = con.cursor(); cur.execute("select RuleSet from RoutingItem where Id=?", (active,))
    rules = json.loads(cur.fetchone()[0]); con.close()
    print("HAS_RULE=" + str(any("Claude" in (r.get("Remarks") or "") for r in rules)).lower())
except Exception:
    print("HAS_RULE=error")
'@
    $code = $code.Replace('__DB__', $db).Replace('__CFG__', $cfg)
    Set-Content -LiteralPath $pyFile -Value $code -Encoding UTF8
    $out = (& $py $pyFile 2>$null | Out-String)
    if ($out -match 'HAS_RULE=true') { return [pscustomobject]@{ ok = $true; source = 'v2rayN-DB' } }
    if ($out -match 'HAS_RULE=false') { return [pscustomobject]@{ ok = $false; source = 'v2rayN-DB' } }
  }
  return [pscustomobject]@{ ok = $false; source = 'not-found' }
}
function Write-Report([string]$name, [object[]]$rows, [string]$overall, [string]$extra = '') {
  $nl = [Environment]::NewLine
  $sb = New-Object System.Text.StringBuilder
  [void]$sb.AppendLine('# ' + $name)
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('- 时间：' + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))
  [void]$sb.AppendLine('- 结论：**' + $overall + '**')
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('| 检查项 | 结果 | 详情 |')
  [void]$sb.AppendLine('|---|---|---|')
  foreach ($r in $rows) {
    $mark = if ($r.ok) { 'OK' } elseif ($r.level -eq 'critical') { 'FAIL' } else { 'WARN' }
    [void]$sb.AppendLine('| ' + $r.name + ' | ' + $mark + ' | ' + ($r.detail -replace '\|', '/') + ' |')
  }
  if ($extra) { [void]$sb.AppendLine(''); [void]$sb.AppendLine($extra) }
  $ts = (Get-Date).ToString('yyyyMMdd-HHmmss')
  $p = Join-Path $ReportDir ($name + '-' + $ts + '.md')
  [System.IO.File]::WriteAllText($p, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))
  return $p
}
