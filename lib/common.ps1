# Shared by install.ps1, uninstall.ps1 and the tests.
$ErrorActionPreference = 'Stop'
$ModName = 'codex-hold-to-talk'
$ShippedLayouts = 'main', 'terminals', 'win98'
$AppHome = if ($env:HERDR_APP_HOME) { $env:HERDR_APP_HOME } else { Join-Path $env:USERPROFILE '.config\herdr-app' }
$HerdrStateDir = Join-Path $AppHome $ModName
$HelperDir = Join-Path $env:LOCALAPPDATA $ModName
$HelperExe = Join-Path $HelperDir 'HoldToTalk.exe'
$StartupLink = Join-Path ([Environment]::GetFolderPath('Startup')) "$ModName.lnk"
$CodexConfig = Join-Path $(if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE '.codex' }) 'config.toml'
$TitleMarker = Join-Path $HelperDir 'codex-title-added'   # uninstall removes only what install added
$TitleLine = 'terminal_title = ["activity", "thread-name", "project-name", "app-name"]'
$HandyExe = Join-Path $env:LOCALAPPDATA 'Handy\handy.exe'
$HandyData = Join-Path $env:APPDATA 'com.pais.handy'
$HandySettings = Join-Path $HandyData 'settings_store.json'
$HandyBefore = Join-Path $HelperDir 'handy-before.json'

function Write-Text([string]$Path, [string]$Text) {
  [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding $false))
}

function Write-Step([string]$Text) { Write-Host "==> $Text" -ForegroundColor Cyan }

function Read-Json([string]$Path) { [IO.File]::ReadAllText($Path) | ConvertFrom-Json }

# Windows PowerShell adds a BOM with -Encoding utf8, which Herdr and Handy need not accept.
function Write-Json([string]$Path, $Value) {
  $temp = "$Path.tmp"
  Write-Text $temp ($Value | ConvertTo-Json -Depth 100)
  Move-Item -LiteralPath $temp -Destination $Path -Force
}

function Set-Field($Object, [string]$Name, $Value) {
  $Object | Add-Member -NotePropertyName $Name -NotePropertyValue $Value -Force
}

function Get-LayoutNodes($Node) {
  $Node
  foreach ($child in @($Node.children)) { if ($child) { Get-LayoutNodes $child } }
}

function Test-LayoutHasMod($Layout) {
  [bool](Get-LayoutNodes $Layout | Where-Object { $_.content -and $_.content.mod -eq $ModName })
}

# Adds the one-line strip that keeps the mod alive. Returns $false when it is already there.
function Add-ModToLayout($Layout) {
  if (Test-LayoutHasMod $Layout) { return $false }
  $size = [pscustomobject]@{ px = 22 }
  $content = [pscustomobject]@{ mod = $ModName }
  $margin = Get-LayoutNodes $Layout | Where-Object { $_.id -eq 'work-bottom' -and @($_.children).Count -eq 0 } | Select-Object -First 1
  if ($margin) {
    # Clones of the main layout have an empty 8 px row under the terminals. Use it.
    $margin.type = 'block'
    $margin.size = $size
    $margin.PSObject.Properties.Remove('children')
    Set-Field $margin 'content' $content
    return $true
  }
  $strip = [pscustomobject]@{ id = $ModName; type = 'block'; size = $size; content = $content }
  if ($Layout.type -eq 'column') {
    $Layout.children = @($Layout.children) + $strip
  } else {
    $body = [pscustomobject]@{ id = "$ModName-body"; type = $Layout.type; children = @($Layout.children) }
    $Layout.type = 'column'
    $Layout.children = @($body, $strip)
  }
  return $true
}

function Remove-ModFromLayout($Layout) {
  $changed = $false
  foreach ($node in @(Get-LayoutNodes $Layout)) {
    if ($node.id -eq 'work-bottom' -and $node.content -and $node.content.mod -eq $ModName) {
      $node.type = 'row'
      $node.size = [pscustomobject]@{ px = 8 }
      $node.PSObject.Properties.Remove('content')
      Set-Field $node 'children' @()
      $changed = $true
    } elseif ($node.children) {
      $kept = @($node.children | Where-Object { -not ($_.content -and $_.content.mod -eq $ModName -and $_.id -eq $ModName) })
      if ($kept.Count -ne @($node.children).Count) { $node.children = $kept; $changed = $true }
    }
  }
  return $changed
}

# Applies what dictation needs and returns the old values, so that uninstall can put them back.
function Set-HandyForDictation($Settings, [string]$ModelId) {
  $before = [pscustomobject]@{
    transcribe = $Settings.bindings.transcribe.current_binding
    shortcut_activation = $Settings.shortcut_activation
    paste_method = $Settings.paste_method
  }
  $Settings.bindings.transcribe.current_binding = 'f20'
  Set-Field $Settings 'shortcut_activation' 'push_to_talk'
  Set-Field $Settings 'paste_method' 'ctrl_shift_v'   # ctrl-v pastes images in Herdr
  if (-not $Settings.selected_model) {
    Set-Field $Settings 'selected_model' $ModelId
    Set-Field $Settings 'onboarding_completed' $true
  }
  return $before
}

function Restore-Handy($Settings, $Before) {
  $Settings.bindings.transcribe.current_binding = $Before.transcribe
  Set-Field $Settings 'shortcut_activation' $Before.shortcut_activation
  Set-Field $Settings 'paste_method' $Before.paste_method
}

# Adds "app-name" to the title items of Codex, keeping its defaults. $null: the person has to do it.
function Add-CodexTitle([string]$Toml) {
  $list = [regex]::Match($Toml, '(?m)^[ \t]*(tui\.)?terminal_title[ \t]*=[ \t]*\[([^\]]*)\]')
  if ($list.Success) {
    $items = $list.Groups[2]
    if ($items.Value -match '"app-name"') { return $Toml }
    $kept = $items.Value.TrimEnd().TrimEnd(',')
    $new = if ($kept.Trim()) { "$kept, `"app-name`"" } else { '"app-name"' }
    return $Toml.Remove($items.Index, $items.Length).Insert($items.Index, $new)
  }
  $header = [regex]::Match($Toml, '(?m)^\[tui\][ \t]*(#[^\r\n]*)?(\r?\n|\z)')
  if ($header.Success) {
    $gap = if ($header.Value.EndsWith("`n")) { '' } else { "`n" }
    return $Toml.Insert($header.Index + $header.Length, "$gap$TitleLine`n")
  }
  if ($Toml -match '(?m)^[ \t]*(tui[ \t]*[.=]|terminal_title)') { return $null }
  $gap = if ($Toml.Trim()) { "`n`n" } else { '' }
  return $Toml.TrimEnd() + "$gap[tui]`n$TitleLine`n"
}

# Undoes Add-CodexTitle, also when other settings changed meanwhile.
function Remove-CodexTitle([string]$Toml) {
  $line = '(?m)^' + [regex]::Escape($TitleLine) + '[ \t]*(\r?\n|\z)'
  if ($Toml -match $line) { return [regex]::Replace($Toml, $line, '') }
  return [regex]::Replace($Toml, '(terminal_title[ \t]*=[ \t]*\[[^\]]*?)(,[ \t]*)?"app-name"', '$1')
}

function Stop-Helper {
  Get-Process HoldToTalk -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$HelperDir\*" } | Stop-Process -Force
}

function Stop-Handy {
  Get-Process handy -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $HandyExe } | Stop-Process -Force
  Start-Sleep -Milliseconds 800
}

function Invoke-Csc([string]$Source, [string]$Output, [string]$Target) {
  $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
  if (-not (Test-Path $csc)) { throw "The C# compiler of .NET Framework 4 is missing: $csc" }
  & $csc /nologo /platform:x64 "/target:$Target" "/out:$Output" $Source
  if ($LASTEXITCODE -ne 0) { throw "Could not compile $Source" }
}
