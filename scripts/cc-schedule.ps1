# CC_Doit S5：周检计划任务（status|install|remove）
param([ValidateSet('status','install','remove')][string]$Action = 'status')
. (Join-Path $PSScriptRoot 'cc-common.ps1')
$task = 'CC_Doit-WeeklyVerify'
$verify = Join-Path $SkillRoot 'scripts\cc-verify.ps1'
$vbs = Join-Path $StateRoot 'run-verify.vbs'
if ($Action -eq 'status') {
  $q = schtasks.exe /Query /TN $task 2>&1
  Write-Output ('TASK=' + $(if ($LASTEXITCODE -eq 0) { 'installed' } else { 'missing' }))
  Write-Output ('VERIFY_SCRIPT=' + $verify)
  if ($LASTEXITCODE -ne 0) { exit 1 }
  exit 0
}
if ($Action -eq 'install') {
  $lines = @(
    'Set sh = CreateObject("WScript.Shell")',
    ('sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""' + $verify + '""", 0, True')
  )
  [System.IO.File]::WriteAllText($vbs, ($lines -join [Environment]::NewLine), (New-Object System.Text.UnicodeEncoding($false, $true)))
  schtasks.exe /Delete /TN $task /F 2>&1 | Out-Null
  $tr = 'wscript.exe //B //Nologo "' + $vbs + '"'
  $r = schtasks.exe /Create /TN $task /SC WEEKLY /D MON /ST 10:00 /F /TR $tr 2>&1
  Write-Output ($r | Out-String).Trim()
  Write-Output ('TASK_INSTALLED=' + ($LASTEXITCODE -eq 0))
  exit $LASTEXITCODE
}
if ($Action -eq 'remove') {
  schtasks.exe /Delete /TN $task /F 2>&1 | Out-Null
  if (Test-Path -LiteralPath $vbs) { Remove-Item -LiteralPath $vbs -Force }
  Write-Output 'TASK_REMOVED'
  exit 0
}
