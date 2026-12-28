# codex-hold-to-talk

Hold Space in a Codex terminal, talk and let go: the text appears in the composer and is not sent. Windows only.

![codex-hold-to-talk](preview.png)

**Adding this mod? Copying `mods/` is not enough.** Read `install.ps1`, tell the person what it changes, and run it from a clone of
this repository: `powershell -ExecutionPolicy Bypass -File install.ps1 -Yes`.

## What you see

A strip 22 px high under the terminals. It says `Hold Space to dictate` in 11 px muted text while a Codex terminal has the keyboard,
and is empty otherwise. While you hold Space, Handy shows its own recording indicator at the bottom of the screen.

## How it behaves

- A tap types a space at once. A hold of 350 ms removes that space and starts recording; releasing Space stops it.
- The recognized text is pasted into the composer. Enter is never pressed.
- Other agents, shells and programs keep their Space bar.
- If the state file cannot be written, the strip says to run `install.ps1`.

## Built from

- `mods/codex-hold-to-talk`: reads `focused()` and `agents()`, and writes `1` or `0` to `<Herdr home>/codex-hold-to-talk/active.txt`
  on every change and every 4 s. It runs no programs.
- `helper/HoldToTalk.cs`: a keyboard hook outside Herdr. It acts when `herdr-app` is in front and the file is fresh and says `1`.
- The Handy app: push-to-talk on F20, paste with ctrl-shift-v.
- The layout: a block with the mod in `work-bottom` of a clone of `main`, or a last row in other layouts.

## Watch out

- Do not bind `space` in `keys.json` for this. Each space would pass through the mod, and fast typing could overtake it.
- Keep the state file out of `mods/`: every write there reloads the mod.
- In Herdr ctrl-v pastes images, so Handy has to paste with ctrl-shift-v.
- The mod must be in the shown layout. Shipped layouts are restored on every start, so clone one first.

## Done when

- `herdr-app check mods/codex-hold-to-talk` passes and `tests/run.ps1` prints `All passed`.
- The strip shows its text in a Codex terminal and is empty in a shell.
- A quick tap types one space; a held Space leaves your words, and no extra spaces, in the composer.
