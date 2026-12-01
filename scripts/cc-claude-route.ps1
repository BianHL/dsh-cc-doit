# CC_Doit S1：Claude 专属路由规则（status|apply|rollback）
# apply/rollback 需要能读写 v2rayN 的 SQLite（自动检测 python）。没有 python 时输出 GUI 操作步骤。
param([ValidateSet('status','apply','rollback')][string]$Action = 'status')
. (Join-Path $PSScriptRoot 'cc-common.ps1')
$V2 = $Script:V2DIR
$DB = Join-Path $V2 'guiConfigs\guiNDB.db'
$XCFG = Join-Path $V2 'binConfigs\config.json'
$V2EXE = Join-Path $V2 'v2rayN.exe'
if (-not (Test-Path -LiteralPath $DB)) { Write-Output 'V2RAYN=not-found'; exit 0 }

function Get-RuleStatus {
  $ok = $false
  if (Test-Path -LiteralPath $XCFG) { $ok = (Get-Content -LiteralPath $XCFG -Raw).Contains('anthropic.com') }
  return $ok
}
if ($Action -eq 'status') {
  $ok = Get-RuleStatus
  Write-Output ('CLAUDE_ROUTE=' + $ok)
  Write-Output ('XRAY_CONFIG=' + $XCFG)
  if (-not $ok) { Write-Output 'HINT=运行 scripts\cc-claude-route.ps1 -Action apply' }
  if (-not $ok) { exit 1 }
  exit 0
}

$py = (Get-Command python -ErrorAction SilentlyContinue).Source
$gui = @'
没有检测到 python，无法自动改 v2rayN 的 SQLite。请手工操作（2 分钟）：
1) 打开 v2rayN -> 路由 -> 选中当前配置 -> 编辑规则
2) 新增规则：Remarks=Claude 专属走代理
   Domain=domain:anthropic.com, domain:claude.ai, domain:claude.com, domain:claudeusercontent.com
   Outbound=proxy
3) 把该规则拖到列表最上方，保存
4) 重启 v2rayN，然后运行 scripts\cc-claude-route.ps1 -Action status 验证
'@
if (-not $py) { Write-Output 'PYTHON=not-found'; Write-Output $gui; exit 2 }

$pyFile = Join-Path $StateDir 'cc-route-edit.py'
$pyCode = @'
# -*- coding: utf-8 -*-
import os, sys, json, sqlite3, shutil, datetime, time
V2 = r"__V2__"
DB = os.path.join(V2, "guiConfigs", "guiNDB.db")
CFG = os.path.join(V2, "guiConfigs", "guiNConfig.json")
BAK = r"__BAK__"
action = sys.argv[1]
cfg = json.load(open(CFG, encoding="utf-8-sig"))
active = str(cfg["RoutingBasicItem"]["RoutingIndexId"])
con = sqlite3.connect(DB); con.text_factory = lambda b: b.decode("utf-8", "replace")
cur = con.cursor()
cur.execute("select RuleSet from RoutingItem where Id=?", (active,))
rules = json.loads(cur.fetchone()[0])
name = "Claude 专属走代理"
rules = [r for r in rules if r.get("Remarks") != name]
if action == "apply":
    rules.insert(0, {"Id": "7656928227149020999", "OutboundTag": "proxy",
        "Domain": ["domain:anthropic.com", "domain:claude.ai", "domain:claude.com", "domain:claudeusercontent.com"],
        "Enabled": True, "Remarks": name})
cur.execute("update RoutingItem set RuleSet=?, RuleNum=? where Id=?", (json.dumps(rules, ensure_ascii=False), len(rules), active))
con.commit(); con.close()
print("PY_ROUTE_OK rules=%d action=%s" % (len(rules), action))
'@
$pyCode = $pyCode.Replace('__V2__', $V2).Replace('__BAK__', (Join-Path $StateDir 'backups'))
Set-Content -LiteralPath $pyFile -Value $pyCode -Encoding UTF8

$bkDir = Join-Path $StateDir 'backups'
New-Item -ItemType Directory -Force -Path $bkDir | Out-Null
$stamp = (Get-Date).ToString('yyyyMMdd-HHmmss')
Copy-Item -LiteralPath $DB -Destination (Join-Path $bkDir ('guiNDB-' + $stamp + '.db')) -Force
Get-Process v2rayN, xray -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Seconds 3
$out = & $py $pyFile $Action 2>&1
Write-Output ($out | Out-String).Trim()
Start-Process -FilePath $V2EXE -WorkingDirectory $V2
$up = $false
for ($i = 0; $i -lt 20; $i++) {
  Start-Sleep -Seconds 2
  if ($Script:ProxyPort -gt 0) {
    if (Get-NetTCPConnection -State Listen -LocalPort $Script:ProxyPort -ErrorAction SilentlyContinue) { $up = $true; break }
  } elseif (Get-Process xray -ErrorAction SilentlyContinue) { $up = $true; break }
}
Write-Output ('V2RAYN_RESTARTED=' + $up + ' BACKUP=' + $bkDir)
$ok = Get-RuleStatus
Write-Output ('CLAUDE_ROUTE_AFTER=' + $ok)
if (-not $up -or -not $ok) { exit 1 }
exit 0
