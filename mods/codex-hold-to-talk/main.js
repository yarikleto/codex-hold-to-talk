// Tells the codex-hold-to-talk helper whether a Codex terminal has the keyboard, and shows a hint when it does.
// The helper notices the held Space itself: sending every Space through a mod could reorder fast typing.
import { View, div } from "gpui-kit";
import { h_flex } from "gpui-base";
import * as fs from "fs/promises";
import { agents, appHome, checking, focused, theme } from "herdr";

// Not in the mod's own folder: a write there would reload the mod.
const STATE_FILE = `${appHome()}/codex-hold-to-talk/active.txt`;
const REFRESH_MS = 4000; // the helper ignores a file older than 15 s

function isCodexFocused() {
  const terminal = focused()?.terminal;
  const agent = terminal && agents().find((a) => a.address === terminal);
  return Boolean(agent) && (agent.app === "codex" || agent.program?.key === "codex");
}

export default class CodexHoldToTalk extends View {
  init(_props, cx) {
    this.active = false;
    this.error = null;
    if (checking()) return;
    cx.spawn(async (cx) => {
      for (;;) {
        await this.write();
        await cx.sleep(REFRESH_MS);
      }
    });
  }

  async write() {
    try {
      await fs.writeFile(STATE_FILE, this.active ? "1" : "0");
      this.error = null;
    } catch (error) {
      this.error = `run install.ps1 of codex-hold-to-talk (${error})`;
    }
  }

  render() {
    const t = theme();
    const active = isCodexFocused();
    if (active !== this.active) {
      this.active = active;
      if (!checking()) this.write();
    }
    const text = this.error ?? (active ? "Hold Space to dictate" : "");
    return h_flex().size_full().px(18).items_center()
      .child(div().truncate().text_size(11).text_color(t.muted).child(text));
  }
}
