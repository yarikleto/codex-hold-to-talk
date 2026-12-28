# Offline tests: no Herdr, Handy or keyboard needed.
. "$PSScriptRoot\..\lib\common.ps1"
$script:failed = 0
function Check([string]$Name, [bool]$Ok) {
  Write-Host "$(if ($Ok) { 'ok  ' } else { 'FAIL' }) $Name"
  if (-not $Ok) { $script:failed++ }
}
function Copy-Json($Text) { $Text | ConvertFrom-Json }

$main = '{"id":"root","type":"row","options":{"a":{"choices":[{"value":"off"}]}},"children":[{"id":"side","type":"block","content":{"mod":"spaces"}},{"id":"work","type":"column","children":[{"id":"main","type":"block","content":{"tab":"active"}},{"id":"work-bottom","type":"row","size":{"px":8},"children":[]}]}]}'
$column = '{"id":"root","type":"column","children":[{"id":"main","type":"block","content":{"tab":"active"}}]}'
$row = '{"id":"root","type":"row","children":[{"id":"main","type":"block","content":{"tab":"active"}}]}'
foreach ($case in @(@('main clone', $main), @('column', $column), @('row', $row))) {
  $layout = Copy-Json $case[1]
  Check "$($case[0]): the strip is added" ((Add-ModToLayout $layout) -and (Test-LayoutHasMod $layout))
  Check "$($case[0]): the terminals stay" (@(Get-LayoutNodes $layout | Where-Object { $_.content.tab -eq 'active' }).Count -eq 1)
  Check "$($case[0]): a second run changes nothing" (-not (Add-ModToLayout $layout))
  $layout = $layout | ConvertTo-Json -Depth 100 | ConvertFrom-Json
  Check "$($case[0]): the strip is removed" ((Remove-ModFromLayout $layout) -and -not (Test-LayoutHasMod $layout))
}
$layout = Copy-Json $main
Add-ModToLayout $layout | Out-Null; Remove-ModFromLayout $layout | Out-Null
Check 'main clone: removing restores it exactly' (($layout | ConvertTo-Json -Depth 100 -Compress) -eq ((Copy-Json $main) | ConvertTo-Json -Depth 100 -Compress))

$handy = '{"bindings":{"transcribe":{"current_binding":"ctrl+space"}},"shortcut_activation":"hold_or_toggle","paste_method":"ctrl_v","selected_model":"","onboarding_completed":false}'
$settings = Copy-Json $handy
$before = Set-HandyForDictation $settings 'the-model'
Check 'Handy listens to F20 and pastes with ctrl-shift-v' ($settings.bindings.transcribe.current_binding -eq 'f20' -and $settings.paste_method -eq 'ctrl_shift_v')
Check 'a new Handy gets the model' ($settings.selected_model -eq 'the-model')
Restore-Handy $settings $before
Check 'uninstall restores the old shortcut' ($settings.bindings.transcribe.current_binding -eq 'ctrl+space' -and $settings.paste_method -eq 'ctrl_v')
$settings = Copy-Json ($handy -replace '"selected_model":""', '"selected_model":"mine"')
Set-HandyForDictation $settings 'the-model' | Out-Null
Check 'a model you chose is kept' ($settings.selected_model -eq 'mine')

$tomls = @{
  'empty config' = ''
  'no tui table' = "model = `"x`"`n`n[features]`na = true`n"
  'tui table' = "[tui]`nrecap = true`n`n[tui.nux]`nb = 1`n"
  'own title' = "[tui]`nterminal_title = [`"project-name`"]`n"
}
foreach ($name in $tomls.Keys) {
  $changed = Add-CodexTitle $tomls[$name]
  Check "Codex title, $($name): app-name is added once" (([regex]::Matches($changed, '"app-name"')).Count -eq 1 -and (Add-CodexTitle $changed) -eq $changed)
  Check "Codex title, $($name): it can be removed" (-not (Remove-CodexTitle $changed).Contains('app-name'))
}
Check 'Codex title: the table and your own items are restored exactly' (
  (Remove-CodexTitle (Add-CodexTitle $tomls['tui table'])) -eq $tomls['tui table'] -and (Remove-CodexTitle (Add-CodexTitle $tomls['own title'])) -eq $tomls['own title'])
Check 'Codex title: inline tables are left to you' ($null -eq (Add-CodexTitle 'tui = { theme = "x" }'))

$exe = Join-Path ([IO.Path]::GetTempPath()) "hold-to-talk-test-$PID.exe"
try {
  Invoke-Csc "$PSScriptRoot\..\helper\HoldToTalk.cs" $exe 'exe'
  & $exe --test
  $script:failed += $LASTEXITCODE
} finally { Remove-Item $exe -ErrorAction SilentlyContinue }
if ($script:failed) { Write-Host "$script:failed failed" -ForegroundColor Red; exit 1 }
Write-Host 'All passed' -ForegroundColor Green
