# Treebits

**English** · [Українська](README.uk.md)

**A tiny always-on-top macOS widget that shows what your coding agents are doing.**
Treebits watches every Claude Code session (terminal, Cursor / VS Code, Claude Desktop) plus Codex CLI, Cursor, Gemini CLI and Grok, and turns their state into a pixel character and a traffic-light counter: red when an agent needs your permission, yellow when it answered in chat, green when the job is done, blue while it works. Click a session to jump to its terminal or window. Four looks: Treebits (light / dark / system), Asgard, Cyberpunk and Matrix. The UI speaks English and Ukrainian.

![Treebits in four styles](docs/styles.png)

**Quick start** (macOS 13+, Xcode Command Line Tools):

```bash
git clone https://github.com/saltar-ua/Treebits.git treebits && cd treebits
./install.sh      # builds ~/Applications/Treebits.app and adds hooks to Claude Code (and Cursor / Codex / Gemini if installed)
./uninstall.sh    # removes the hooks, the login item and the app
```

Nothing leaves your Mac: Treebits only reads local hook events and Claude Code transcripts.

## Housing and character

Each agent has its own housing, stacked in the order Claude, Codex, Cursor, Gemini, Grok. Claude's housing is always visible; the others appear only while that agent has sessions. Below the stack sits one shared settings button. Housings never change size, and panels open beside the stack, level with the housing you clicked.

Characters: a bear for Claude, a ghost with a wavy hem for Codex, an owl for Cursor and Grok, a jellyfish for Gemini. Moods and their animations are the same for everyone.

- **The LED matrix** shows the agent's animated character. Its mood follows the most important state among that agent's sessions:

| Mood | Colour | When |
|---|---|---|
| confused (?) | 🔴 red | a blocking question: a permission prompt, `AskUserQuestion`, an MCP dialog |
| dizzy | 🟠 orange | the session stopped on an API error and needs a restart |
| waving | 🟡 yellow | Claude replied or asked in chat, or prepared a plan |
| happy | 🟢 green | the job is done: files changed or commands ran, and all subagents finished |
| working | 🔵 blue | Claude is working or waiting for subagents |
| sleeping (z) | ⚪ grey | no active tasks |
| looking at a cloud | 🟣 violet | a session driven by a Claude cloud conversation (Remote Control) asked you there and is waiting for a reply; counted with the grey ones, no sounds or banners |

When no agent is running at all, Claude's housing shows the bear asleep in its den with the caption “Nobody's working”.

### State transitions

Hooks switch the states; timers are only a safety net, and they check before acting.

- 🔵 **Working**: a new prompt or a tool call. Leaves on `Stop` (🟢, or 🟡 if Claude ended with a question; but while a background task started in this task is still running, the session stays 🔵 with “Waiting on a background task”, because Claude carries on when it finishes; the same if Claude only reported in chat without a question. A question, a plan or an error stays 🟡. A background task’s completion notice continues the same task rather than starting a new one), on a permission prompt (🔴) or on an API error (🟠). Safety net: 5 min with no hook events, an unchanged transcript and no CPU load from the process and its commands. The session then turns grey with “Possibly stuck”.
- 🔴 **Question**: stays until you answer (a tool call or a new prompt turns it 🔵). No timer.
- 🟡 **In chat** and 🟢 **Done**: stay until you open that session's window or tab, click its row or send a new prompt. No blind timer.
- 🟠 **API error**: clears with the first successful reply.
- 🟣 **Waiting on cloud** (Remote Control sessions only): a report to the cloud without a question just ends the task (🟢 or grey). Violet appears only if the report ends with a question for you. It leaves on a new instruction from the cloud (🔵), a click on the row (grey) or when the session is archived in Claude Desktop (the row disappears). Safety net: if the last instruction came more than 30 min ago, the session turns grey.
- When the process exits (`SessionEnd` or a dead pid) the row disappears at once.

Each row shows how long the current state has lasted, e.g. “Waiting on cloud · 3 min”.

- **Four counters under the matrix** (for this agent's sessions only): “Needs attention” (questions, “in chat”, API errors; red, or yellow if it's only “in chat”), “Done”, “Working”, “Idle”. Zeros are dimmed. **Clicking a counter** opens the panel with just those sessions. Click it again, or the “×” on the FILTER tag in the header, to clear the filter.
- **The wrench button** under the stack opens Settings.
- **Clicking the matrix** opens the panel with that agent's sessions (“CODEX · SESSIONS 2”), and the chosen housing lights up slightly. Clicking another housing switches the panel to it; clicking the same one again collapses it.
- **Clicking outside the window** (in another app or on the desktop) collapses an open sessions or settings panel.
- **⌘ + ⇧ + K** from any app shows or hides the panel. No Accessibility permission needed.

## Sessions panel

- Sessions are split into sections, like the counters under the matrix: “Needs attention” (questions, “in chat”, API errors), “Done”, “Working”, “Idle”. Each section has a header with a coloured dot and a count, and idle sessions are dimmed. When all sessions fall into one section (for example, with a filter), there is no header. Within a section, red comes before yellow and the newest are on top.
- **A session row:** when the state changed, the project and the session title (from `/rename`, the automatic summary or the first prompt), the state with a timer (“Working 12 min”, “Waiting 3 min”, “Done · 5 min ago”). Below them is what Claude is doing right now, and at the bottom the model, git branch, context size and output tokens.
- **Context:** at 80% or more an orange “CONTEXT 85%” tag appears, and one notification suggests running `/compact`.
- **Hovering a row** shows “OPEN” (go to the session's terminal) and “FOLDER” (open the project in Finder).
- **Clicking a session** switches to its tab or window. A green or yellow session then turns grey. It also clears when you switch to its tab yourself.
- **Right click:** mark as idle, open the folder, copy the path.
- **Subagents** are split into “Working” (expanded) and “Done” (collapsed). A running agent shows what it's doing, its model and type. A finished one shows its duration, tokens, model and type, e.g. “2m 38s · 70.2k tokens · Sonnet 5.5 · implementer”.
- **Background tasks** (Bash with `run_in_background`, or a command Claude Code moved to the background after a timeout) appear under the subagent that started them, or under the session. If a subagent has finished but its task is still running, the task moves under the session. The last line of output shows under the title; a click opens the output file in your text editor. After a task ends it shows the result for 3 min (“✓ done” or “✗ exit 1”) and then disappears. The group collapses.
- **Network drops:** a session with an API error has a restart button, and the header has “RESTART ALL”. Restoring types “continue” + Enter into the session (“продовжуй” when the UI is in Ukrainian).

## Settings

Four tabs; the last one you opened is remembered.

| Tab | What's there |
|---|---|
| LOOK | style (Treebits, Asgard, Cyberpunk, Matrix), theme for Treebits (light / dark / system), mode: ALWAYS ON TOP (always visible) or IMPORTANT (the housing hides behind the screen edge, leaving a thin strip in the colour of the most important state; it slides out when a session turns red, yellow or green, when you hover the strip or press ⌘ + ⇧ + K, and hides again 3 s after nothing needs you), size S / M / L, screen edge (left, right, top, bottom; you can drag the housing along the edge), display (the main one or any connected display; you can also drag the housing onto another display; if the chosen display is disconnected, the housing moves to the main one and comes back when it is reconnected) |
| NOTIFICATIONS | macOS banners; a sound when a state changes (short system chimes); quiet hours — no sounds within a time range (e.g. 23:00–08:00), banners arrive silently |
| HOOKS | for each agent: whether the hook is installed and where, install / reinstall / remove buttons, coloured dots for the states that agent can report |
| SYSTEM | launch at login (on by default), the ⌘ + ⇧ + K hotkey, language (System, Українська, English; switches instantly), Accessibility status (a green or red dot and a button that opens the right pane of System Settings), the data folder in Finder, version and a GitHub link, quit |

The same state of the same session isn't announced again within 2 minutes. A state has to hold for 3 seconds, so quick flips don't chime. Red is announced immediately.

### Styles

The STYLE row opens a list of four looks. State colours are the same in every style; only the background, lines, fonts and the settings icon change. The housing size doesn't depend on the style.

- **Treebits** (default): like a regular macOS app: the system font, rounded corners, states in coloured pills, a gear. An extra THEME row: light, dark or system (follows macOS appearance).
- **Asgard**: carved stone and gold: a gold frame with a second inner outline, Elder Futhark rune strips on the housing, a serif small-caps agent name, round LEDs, a thin muted rainbow (Bifröst) under the titles, sessions as stone slabs with a glowing rune for their state (ᚱ working, ᚾ question, ᚨ in chat, ᛏ done, ᛁ idle, ᛚ cloud, ᚺ API error). Characters wear a horned helmet. A golden horn instead of the wrench.
- **Cyberpunk**: dark violet background, magenta and cyan neon, chamfered corners with a gradient frame, the housing gently “breathes” with light, square LEDs with scanlines and random glitches. The character's right eye is a magenta implant. Under the agent name sits an “SV-01//NODE” tag that flashes a red “ALERT” when there's a question. A session row has a neon stripe in the state's colour, a red session's title occasionally splits, and new activity text is “typed” with a cursor. A microchip instead of the wrench.
- **Matrix**: black background, green glowing phosphor, faint katakana rain behind the panel rows. On the matrix, digital rain falls behind the character and follows its mood: fast while working, frozen when done, twitchy on a question, sparse while asleep, swirling when dizzy. The character wears black glasses with a glint. An old monitor with a cursor instead of the wrench.

## Installation

```bash
cd treebits
./install.sh
```

You need the Xcode Command Line Tools; if they're missing, the script offers to install them.

What `install.sh` does:

- builds `~/Applications/Treebits.app` (macOS 13+, arm64 and x86_64) and the hook binary `~/.claude/treebits/bin/treebits-hook`. If a version under an earlier name is installed, it removes its login item and the app and carries the settings and data over to Treebits;
- the app identifier is the `BUNDLE_ID` variable at the top of `install.sh` (default `io.github.saltar-ua.treebits`), the version comes from the `VERSION` file;
- **adds hooks to `~/.claude/settings.json`**: `SessionStart`, `SessionEnd`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `Notification`, `Stop`, `SubagentStop`. Your existing hooks stay untouched, key order and indentation are preserved, and a copy `~/.claude/settings.json.treebits-backup` is made first. Safe to run again;
- builds the Treebits Bridge extension from `Bridge/` and installs it into Cursor / VS Code if present (the app is found by bundle id, so a renamed one or one outside `/Applications` works too; reload the editor window afterwards: Developer: Reload Window). With it a click opens exactly the right window and terminal, and restoring types into the right terminal without stealing focus. In windows that were already open, run “Developer: Restart Extension Host”;
- launches Treebits. Restart `claude` sessions started before installation: hooks are picked up at start.

Permissions:

- **Automation** (Terminal / iTerm2): switching to the exact tab of a session by its tty.
- **Accessibility** (System Settings → Privacy & Security → Accessibility → Treebits): raising the exact window of a session in other terminals and editors. Each `./install.sh` gives the app a new signature, so toggle Treebits off and on in that list again. The switch stays on even when the old permission no longer applies, so check the ACCESS row in the SYSTEM tab: a red dot means it does not work.
- **Notifications:** macOS asks on first launch.

### Troubleshooting

If the build stops with `external macro implementation type 'SwiftUIMacros.StateMacro' could not be found` (or `plugin for module 'SwiftUIMacros' not found`), the Command Line Tools don't match the macOS SDK. `install.sh` checks this first and switches to `/Applications/Xcode.app` when it's installed. Otherwise run `sudo xcode-select -s /Applications/Xcode.app`, or reinstall the tools: `sudo rm -rf /Library/Developer/CommandLineTools && xcode-select --install`, then run `./install.sh` again.

## Other agents

`install.sh` adds a hook only to tools that are installed on the Mac and never touches other entries. A `*.treebits-backup` copy stays next to each config, and `uninstall.sh` removes only its own entries.

| Agent | Where the hook goes | What's visible | Limits |
|---|---|---|---|
| Cursor | `~/.cursor/hooks.json` | prompt, tools (after they run), thinking, done / in chat, stopped, error | Cursor doesn't report that it's waiting for your permission, so its character never turns red. Permission hooks (`preToolUse`, `beforeShellExecution`) are deliberately not registered so nothing gets blocked or approved on your behalf |
| Codex CLI | `~/.codex/hooks.json` | prompt, tools, permission prompt (red), subagents, done / in chat | Codex runs new hooks only after review: open `/hooks` in Codex once and mark the Treebits hook (`treebits-hook`) as trusted |
| Gemini CLI | `~/.gemini/settings.json` | prompt, tools, permission prompt (red), done / in chat | — |
| Grok | no hooks | running `grok` processes: “working” while the process uses CPU, otherwise “idle” | only these two states |

### What Treebits sees per agent

| Agent | Working | Done | Permission (red) | Question (yellow) | API error (orange) | Waiting on cloud (violet) |
|---|---|---|---|---|---|---|
| Claude Code | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Cursor | ✅ | ✅ | — Cursor doesn't report permission prompts | ✅ | — | — |
| Codex CLI | ✅ | ✅ | ✅ | ✅ | — | — |
| Gemini CLI | ✅ | ✅ | ✅ | ✅ | — | — |
| Grok | ✅ by CPU load of the `grok` process | — | — | — | — | — |

The same coverage is shown as coloured dots next to each agent in the Hooks tab; hovering them explains what isn't visible.

If Codex or Gemini CLI shows up later, add its hook with the button in the Hooks tab or run `./install.sh` again. Subagents, background tasks, context and restart after an API error exist only for Claude, because they need the Claude Code transcript. Notifications and sounds work for every agent, and the notification title names the agent.

## How it works

Hooks call `treebits-hook` (other agents with `--vendor codex|cursor|gemini`), which writes each session's state to `~/.claude/treebits/sessions/<id>.json` with a `vendor` field. The app reads these files every second, plus Claude Code transcripts in `~/.claude/projects/`, where it finds subagents, background tasks, tokens and API errors. The activity text the hook writes follows the UI language (the app keeps it in `~/.claude/treebits/lang`).

## Building

`./install.sh` builds a universal (arm64 + x86_64) app with `swiftc`. For development `swift build -c release` works too (targets `Treebits` and `TreebitsHook` in `Package.swift`). `swift test` checks how Claude Code transcripts are parsed, against fixtures in `Tests/TreebitsTests/Fixtures.swift` (needs Xcode); when Claude Code changes its format, add the new variant there. Sources live in `Sources/Treebits` (the app: `Store`, `Views`, `Themes`, `Sprites`, `Notify`, `System`) and `Sources/TreebitsHook` (the hook binary that also installs, removes and reports hooks: `treebits-hook install|uninstall|status [agent]`). UI strings: `Sources/Treebits/Support/Localization.swift`. The icon is drawn by `swift tools/icon/make-icon.swift`.

## Uninstalling

```bash
./uninstall.sh
```

The script removes the hooks from `~/.claude/settings.json`, `~/.cursor/hooks.json`, `~/.codex/hooks.json` and `~/.gemini/settings.json` (only its own entries; a `~/.cursor/hooks.json` left empty is deleted), the extension, the login item and the app. From `~/.claude/treebits` it deletes only the hook binary and session states right away. Any other data in that folder is listed and deleted only after you answer `y`; without an answer it stays. The `*.treebits-backup` config copies stay next to the configs.

## Privacy

- Treebits sends nothing over the network: no analytics, no updates, no server requests.
- The hook writes each session's state to `~/.claude/treebits/sessions/<id>.json` in your home folder. These files hold, in plain text: the first and the last prompt (up to 300 characters), the agent's question (up to 300), the end of other agents' last reply (up to 2000 characters), the tool name and a short description of the action, the project folder, the model and tokens.
- A session file is deleted as soon as the session closes (`SessionEnd`) or its process ends. Idle Cursor and Grok sessions leave the list after 3 h, and files without a process stop being shown after 12 h.
- The app also reads (never changes) Claude Code transcripts in `~/.claude/projects/` and Claude Desktop session records to show subagents, API errors and Remote Control state.

## License

MIT, see [LICENSE](LICENSE). Treebits isn't affiliated with Anthropic, OpenAI, Anysphere, Google or xAI; agent names are used only to describe the supported tools.
