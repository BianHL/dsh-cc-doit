# CC_Doit 冒烟测试：解析全部脚本 + 只读运行基线
$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
$files = @(Get-ChildItem (Join-Path $root 'scripts') -Filter '*.ps1') + @(Get-ChildItem (Join-Path $root 'tests') -Filter '*.ps1')
$fail = 0
foreach ($f in $files) {
  $errs = $null
  [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$errs) | Out-Null
  if ($errs -and $errs.Count -gt 0) {
    $fail++
    Write-Output ('PARSE_FAIL ' + $f.Name + ' :: ' + ($errs[0].Message))
  } else {
    Write-Output ('PARSE_OK   ' + $f.Name)
  }
}
if ($fail -gt 0) { Write-Output ('SMOKE=FAIL (' + $fail + ')'); exit 1 }
Write-Output 'SMOKE=PARSE_PASS'
# 只读运行基线（不改配置）
$out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'scripts\cc-baseline.ps1') 2>&1
$out | Select-Object -First 3 | ForEach-Object { Write-Output ('BASELINE> ' + $_) }
if ($LASTEXITCODE -ne 0) { Write-Output 'BASELINE=RUN_FAIL'; exit 1 }
Write-Output 'SMOKE=PASS'
exit 0
