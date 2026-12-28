# Installs codex-hold-to-talk: hold Space in Codex CLI to dictate. Safe to run again.
param([switch]$Yes)   # -Yes: do not ask, for scripts and agents
. "$PSScriptRoot\lib\common.ps1"

$ModelFile = 'whisper-large-v3-turbo-Q8_0.gguf'
$ModelId = "handy-computer/whisper-large-v3-turbo-gguf/$ModelFile"
$ModelUrl = "https://huggingface.co/handy-computer/whisper-large-v3-turbo-gguf/resolve/18ada752005f5fddef499256f9a458d0b37a203a/$ModelFile"
$ModelSha256 = '257aa7ec9121c22c167d5e2c49e3e76b4ba0e6e27ebc13074eba0a80f8190220'

if (-not (Get-Command codex -ErrorAction SilentlyContinue)) { throw 'codex is not on PATH. Install Codex CLI first.' }

$hasHerdr = [bool](Get-Command herdr-app -ErrorAction SilentlyContinue)
Write-Host "`ncodex-hold-to-talk will:"
if (-not (Test-Path $HandyExe)) { Write-Host '  - install Handy (open source, offline speech-to-text) with winget' }
Write-Host '  - download the speech model Whisper Large v3 Turbo (845 MB), unless Handy already has a model'
Write-Host "  - set Handy's shortcut to F20, its mode to push-to-talk and its paste keys to Ctrl+Shift+V"
Write-Host "  - compile helper\HoldToTalk.cs to $HelperExe"
Write-Host "  - start it when you sign in: $StartupLink"
Write-Host "  - add `"app-name`" to tui.terminal_title in $CodexConfig"
if ($hasHerdr) { Write-Host "  - add a small mod to the Herdr app in $AppHome" }
Write-Host 'No administrator rights. uninstall.ps1 undoes it.'
if (-not $Yes -and (Read-Host "`nContinue? [y/N]") -notmatch '^(y|yes)$') { Write-Host 'Nothing was changed.'; exit 0 }

if (-not (Test-Path $HandyExe)) {
  Write-Step 'Installing Handy, the offline speech-to-text app'
  winget install --id cjpais.Handy -e --silent --accept-package-agreements --accept-source-agreements
  if (-not (Test-Path $HandyExe)) { throw "Handy was not installed to $HandyExe" }
}
if (-not (Test-Path $HandySettings)) {
  Start-Process $HandyExe -ArgumentList '--start-hidden'
  for ($i = 0; $i -lt 40 -and -not (Test-Path $HandySettings); $i++) { Start-Sleep -Milliseconds 500 }
  if (-not (Test-Path $HandySettings)) { throw 'Handy did not create its settings. Open Handy once, then run this again.' }
  Start-Sleep 1
}

$store = Read-Json $HandySettings
if (-not $store.settings.selected_model) {
  $model = Join-Path $HandyData "models\$ModelFile"
  if (-not (Test-Path $model)) {
    Write-Step 'Downloading the speech model, Whisper Large v3 Turbo (845 MB)'
    New-Item -ItemType Directory -Force (Split-Path $model) | Out-Null
    curl.exe -fL --retry 3 --progress-bar -o "$model.part" $ModelUrl
    if ($LASTEXITCODE -ne 0) { throw 'The model download failed. Run this again.' }
    if ((Get-FileHash "$model.part" -Algorithm SHA256).Hash -ne $ModelSha256) {
      Remove-Item "$model.part"
      throw 'The downloaded model is damaged. Run this again.'
    }
    Move-Item "$model.part" $model
  }
}

New-Item -ItemType Directory -Force $HelperDir | Out-Null
$isReady = $store.settings.bindings.transcribe.current_binding -eq 'f20' -and $store.settings.shortcut_activation -eq 'push_to_talk' -and
  $store.settings.paste_method -eq 'ctrl_shift_v' -and $store.settings.selected_model
if (-not $isReady) {
  Write-Step 'Setting up Handy (your old shortcut is saved for uninstall.ps1)'
  Stop-Handy
  $store = Read-Json $HandySettings
  $before = Set-HandyForDictation $store.settings $ModelId
  if (-not (Test-Path $HandyBefore)) { Write-Json $HandyBefore $before }
  Write-Json $HandySettings $store
}

Write-Step 'Building the keyboard helper from source'
$built = Join-Path $HelperDir 'HoldToTalk.new.exe'
Invoke-Csc "$PSScriptRoot\helper\HoldToTalk.cs" $built 'winexe'
Stop-Helper
Start-Sleep -Milliseconds 300
Move-Item $built $HelperExe -Force
$link = (New-Object -ComObject WScript.Shell).CreateShortcut($StartupLink)
$link.TargetPath = $HelperExe
$link.Description = 'Hold Space in Codex CLI to dictate'
$link.Save()
Start-Process $HelperExe
Start-Sleep 1
if (-not (Get-Process HoldToTalk -ErrorAction SilentlyContinue)) { throw "The helper does not run: $HelperExe" }

Write-Step 'Letting Codex name itself in the terminal title'
$toml = if (Test-Path $CodexConfig) { [IO.File]::ReadAllText($CodexConfig) } else { '' }
$newToml = Add-CodexTitle $toml
if ($null -eq $newToml) {
  Write-Warning "Add `"app-name`" to tui.terminal_title in $CodexConfig yourself: the file writes [tui] in a way this script does not edit."
} elseif ($newToml -ne $toml) {
  Write-Text $CodexConfig $newToml
  codex features list | Out-Null
  if ($LASTEXITCODE -ne 0) {
    Write-Text $CodexConfig $toml
    throw 'Codex did not accept the changed config.toml, so it was put back.'
  }
  Write-Text $TitleMarker ''
}

if ($hasHerdr) { & "$PSScriptRoot\lib\install-herdr-mod.ps1" }

Write-Host "`nDone. Start a new Codex session, hold Space and talk." -ForegroundColor Green
