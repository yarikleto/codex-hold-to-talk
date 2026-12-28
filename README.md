<h1 align="center">codex-hold-to-talk</h1>

<p align="center">
  <strong>Hold Space in Codex CLI, talk, let go. Your words are in the composer, ready to edit.</strong><br>
  Offline dictation for Windows. Nothing is sent until you press Enter.
</p>

<p align="center">
  <a href="https://github.com/yarikleto/codex-hold-to-talk/actions/workflows/test.yml"><img src="https://github.com/yarikleto/codex-hold-to-talk/actions/workflows/test.yml/badge.svg" alt="Tests"></a>
  <img src="https://img.shields.io/badge/platform-Windows%2010%20%7C%2011-0078d4" alt="Windows 10 and 11">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license"></a>
</p>

<p align="center"><img src="preview.png" alt="Illustration: Codex in a terminal while Space is held, with the dictated text in the composer" width="860"></p>

Codex has `/voice`, but that is a live conversation: what you say goes straight to the model. This gives you
dictation instead, the way Claude Code does it.

- **Edit before you send.** The text lands in the composer. Enter stays yours.
- **Space still types a space.** Only a hold of about a third of a second starts dictation, and typing has no added delay.
- **Only in Codex.** Other tabs and programs keep their Space bar.
- **Offline.** Speech is recognized on your computer by [Handy](https://github.com/cjpais/Handy), a free open source app. No account or API key.
- **Many languages.** The default model, Whisper Large v3 Turbo, detects the language and copes with English terms in other languages.

## Install

You need [Codex CLI](https://github.com/openai/codex), Git and winget. In PowerShell:

```powershell
git clone https://github.com/yarikleto/codex-hold-to-talk
cd codex-hold-to-talk
powershell -ExecutionPolicy Bypass -File install.ps1
```

The installer lists every change and asks before it makes any. Then start a **new** Codex session, hold Space and talk.

## Where it works

| Terminal | How Codex is recognized |
|---|---|
| Windows Terminal, WezTerm, Alacritty | The word `codex` in the title of the active tab |
| [Herdr app](https://herdr.dev) | A small mod, added when Herdr is installed and open |

The terminal of VS Code and the old Windows console are not supported. macOS and Linux are not supported yet.
Tested on Windows 11 with Codex CLI 0.180, Windows Terminal and Herdr 0.1.21.

## What it puts on your computer

No administrator rights, no drivers, no ready-made binary from this repository.

| What | Where | Why |
|---|---|---|
| Handy | installed by winget | Records and recognizes speech |
| Speech model, 845 MB | `%APPDATA%\com.pais.handy\models` | Downloaded only if Handy has no model; the SHA-256 is checked |
| `HoldToTalk.exe`, about 12 KB | `%LOCALAPPDATA%\codex-hold-to-talk` | Notices the held Space. Compiled on your computer from [`helper/HoldToTalk.cs`](helper/HoldToTalk.cs) |
| A shortcut | your Startup folder | Starts the helper when you sign in |
| `"app-name"` in `tui.terminal_title` | `~\.codex\config.toml` | Makes Codex put its name in the tab title |
| Three Handy settings | `%APPDATA%\com.pais.handy` | Shortcut F20, push-to-talk, paste with Ctrl+Shift+V. **They replace your own Handy shortcut**; uninstall brings it back |
| A mod and a line in your layout | `~\.config\herdr-app` | Only with Herdr. A built-in layout is copied to one named `voice` first |

## Is it safe?

A program that watches the keyboard deserves the question. The helper is one short C# file, so you can read all of it:

- It uses a Windows keyboard hook to tell a held Space from a tapped one. For any other key it notes only that a key went down.
- It stores no keys, writes no files or logs, and has no network code.
- It sends two keys: Backspace, to remove the space your hold typed, and F20, to tell Handy to listen.
- It reads the title of the window in front to see whether that is Codex.

Handy keeps your last few recordings in its own history; you can change that in its settings. Handy also uses the network to check for updates.

## How it works

```mermaid
flowchart LR
  A[Hold Space] --> B{Codex in front?}
  B -- no --> C[Just a Space]
  B -- yes --> D[Helper holds F20]
  D --> E[Handy records]
  E -- release --> F[Whisper on your computer]
  F --> G[Text in the composer]
```

## Troubleshooting

- **Nothing happens.** Start a new Codex session: running ones keep their old title. The tab title must contain `codex`.
- **Handy does not listen.** Check that it is in the tray. The helper starts it when you sign in, but not after you quit it.
- **The first phrase is slow.** The model loads on first use and again after a few idle minutes.
- **Wrong words.** Pick another model or add your own terms in Handy's settings.
- **Codex runs as administrator.** Windows does not let normal programs type there. Run Codex without elevation.

## Uninstall

```powershell
powershell -ExecutionPolicy Bypass -File uninstall.ps1
```

This removes the helper, the shortcut, the title item and the mod, and restores your Handy settings. Handy and its model stay,
in case you use them elsewhere: `winget uninstall cjpais.Handy`.

## Development

```powershell
powershell -ExecutionPolicy Bypass -File tests\run.ps1
```

The tests need no Codex, Handy, Herdr or microphone.

## Credits

[Handy](https://github.com/cjpais/Handy) by CJ Pais does the hard part. This is an independent project, not affiliated with OpenAI, Handy or Herdr.
[MIT](LICENSE)
