# Removes codex-hold-to-talk and puts Handy's old shortcut back. Handy, its models and your layouts stay.
. "$PSScriptRoot\lib\common.ps1"

Write-Step 'Stopping the helper'
if (Test-Path $StartupLink) { Remove-Item $StartupLink }
Stop-Helper

if ((Test-Path $TitleMarker) -and (Test-Path $CodexConfig)) {
  $toml = [IO.File]::ReadAllText($CodexConfig)
  $newToml = Remove-CodexTitle $toml
  if ($newToml -ne $toml) { Write-Step 'Restoring the terminal title of Codex'; Write-Text $CodexConfig $newToml }
}

$layouts = Join-Path $AppHome 'layouts'
if (Test-Path $layouts) {
  Write-Step 'Removing the mod from Herdr'
  foreach ($file in Get-ChildItem $layouts -Filter *.json) {
    $layout = Read-Json $file.FullName
    if (Remove-ModFromLayout $layout) { Write-Json $file.FullName $layout }
  }
  Start-Sleep 1
  foreach ($dir in (Join-Path $AppHome "mods\$ModName"), $HerdrStateDir) {
    if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }
  }
}

if ((Test-Path $HandyBefore) -and (Test-Path $HandySettings)) {
  Write-Step "Restoring Handy's shortcut and paste method"
  Stop-Handy
  $store = Read-Json $HandySettings
  Restore-Handy $store.settings (Read-Json $HandyBefore)
  Write-Json $HandySettings $store
}
Start-Sleep -Milliseconds 500
if (Test-Path $HelperDir) { Remove-Item $HelperDir -Recurse -Force }

Write-Host "`nDone." -ForegroundColor Green
Write-Host 'If the installer made the Herdr layout "voice" for you, go back with: herdr-app do layout.switch --name main'
Write-Host 'To remove Handy too: winget uninstall cjpais.Handy'
