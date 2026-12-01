# CC_Doit 兜底配置：检测并固化代理 / v2rayN 目录 / 期望出口国家
param([ValidateSet('Detect', 'Save', 'Show', 'Clear')][string]$Action = 'Detect')
. (Join-Path $PSScriptRoot 'cc-common.ps1')

function Show-State {
  Write-Output ('代理地址 : ' + $Script:Proxy + '  (来源: ' + $Script:ProxySource + ')')
  Write-Output ('v2rayN   : ' + $(if ($Script:V2DIR) { $Script:V2DIR } else { '(未找到)' }))
  Write-Output ('期望国家 : ' + $Script:ExpectCountry)
  Write-Output ('状态目录 : ' + $StateRoot)
  Write-Output ('配置文件 : ' + $Script:ConfigFile + ' 存在=' + (Test-Path -LiteralPath $Script:ConfigFile))
}

if ($Action -eq 'Detect') { Show-State; exit 0 }
if ($Action -eq 'Show') {
  if (Test-Path -LiteralPath $Script:ConfigFile) { Get-Content -LiteralPath $Script:ConfigFile -Raw } else { Write-Output '(无配置)' }
  exit 0
}
if ($Action -eq 'Clear') {
  if (Test-Path -LiteralPath $Script:ConfigFile) { Remove-Item -LiteralPath $Script:ConfigFile -Force }
  Write-Output 'CONFIG_CLEARED'
  exit 0
}
$savedProxy = ''
if ($Script:ProxySource -notin @('system-proxy', '(未检测到)')) { $savedProxy = $Script:Proxy }
$obj = [pscustomobject]@{
  proxy         = $savedProxy
  v2dir         = [string]$Script:V2DIR
  expectCountry = $Script:ExpectCountry
  savedAt       = (Get-Date).ToString('o')
}
$obj | ConvertTo-Json | Set-Content -LiteralPath $Script:ConfigFile -Encoding UTF8
Write-Output ('CONFIG_SAVED=' + $Script:ConfigFile)
Show-State
exit 0
