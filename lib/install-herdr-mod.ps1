# Adds the mod to the Herdr app: its window title does not say which terminal has the keyboard.
. "$PSScriptRoot\common.ps1"

$status = herdr-app status | Out-String
if ($LASTEXITCODE -ne 0) {
  Write-Warning 'The Herdr app is installed but not open. Open it and run install.ps1 again to use dictation there.'
  return
}
$layoutName = ($status | ConvertFrom-Json).layout

Write-Step 'Adding the mod to Herdr'
$modDir = Join-Path $AppHome "mods\$ModName"
New-Item -ItemType Directory -Force $modDir, $HerdrStateDir | Out-Null
Copy-Item "$PSScriptRoot\..\mods\$ModName\*" $modDir -Force

if ($ShippedLayouts -contains $layoutName) {
  # Herdr restores its own layouts on every start, so the strip has to live in a copy.
  $copy = 'voice'
  if (Test-Path (Join-Path $AppHome "layouts\$copy.json")) { herdr-app do layout.switch --name $copy | Out-Null }
  else { herdr-app do layout.clone --name $layoutName --as $copy | Out-Null }
  if ($LASTEXITCODE -ne 0) { throw "Could not copy the layout '$layoutName'." }
  $layoutName = $copy
  Start-Sleep 1
}
$layoutPath = Join-Path $AppHome "layouts\$layoutName.json"
$original = [IO.File]::ReadAllText($layoutPath)
$layout = $original | ConvertFrom-Json
if (Add-ModToLayout $layout) {
  Write-Json $layoutPath $layout
  Start-Sleep 2
  $problem = Join-Path $AppHome "layouts\$layoutName.error"
  if (Test-Path $problem) {
    $why = [IO.File]::ReadAllText($problem)
    Write-Text $layoutPath $original
    throw "Herdr refused the changed layout, so it was put back: $why"
  }
}
