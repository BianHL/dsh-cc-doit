param(
  [switch]$Force,
  [switch]$InstallSchedule
)
# CC_Doit 一键安装：把本目录安装为 DSH 技能 cc-doit
$ErrorActionPreference = 'Stop'
$src = $PSScriptRoot
$dst = Join-Path $env:USERPROFILE '.dsh\skills\cc-doit'
Write-Output ('源目录: ' + $src)
Write-Output ('目标  : ' + $dst)
if ((Test-Path -LiteralPath $dst) -and (-not $Force)) {
  Write-Output '目标已存在。加 -Force 覆盖安装（状态目录 %LOCALAPPDATA%\CC_Doit 不受影响）。'
  exit 2
}
New-Item -ItemType Directory -Force -Path $dst | Out-Null
Get-ChildItem -LiteralPath $src | ForEach-Object {
  Copy-Item -LiteralPath $_.FullName -Destination $dst -Recurse -Force
}
Write-Output '文件已复制'
$smoke = Join-Path $dst 'tests\smoke-test.ps1'
if (Test-Path -LiteralPath $smoke) {
  Write-Output '--- 运行包自检 ---'
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $smoke
}
$setup = Join-Path $dst 'scripts\cc-setup.ps1'
if (Test-Path -LiteralPath $setup) {
  Write-Output '--- 检测并保存兜底配置 ---'
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $setup -Action Save
}
if ($InstallSchedule) {
  $sched = Join-Path $dst 'scripts\cc-schedule.ps1'
  Write-Output '--- 安装周检计划任务 ---'
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $sched -Action install
}
Write-Output ''
Write-Output '安装完成。下一步：'
Write-Output ('  powershell -NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $dst 'scripts\cc-baseline.ps1') + '"')
Write-Output ('  powershell -NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $dst 'scripts\cc-verify.ps1') + '"')
Write-Output '在 DSH 中说「用 cc-doit 校验 Claude 网络环境」即可加载。'
exit 0
