# Treebits

[![Version](https://img.shields.io/badge/version-0.2.2-blue)](CHANGELOG.md) [![Swift](https://img.shields.io/badge/Swift-5.7-F05138?logo=swift&logoColor=white)](Package.swift) [![macOS](https://img.shields.io/badge/macOS-13%2B-lightgrey?logo=apple)](#installation)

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

Each agent has its own housing, stacked in the order Claude, Codex, Cursor, Gemini, Grok. Claude's housing is always visible; the others appear only while that agent has sessions. Above the stack sits a shared header, “Treebits” with the settings gear opposite the name: it belongs to no agent, and you can drag the window by it. Housings never change size, and panels open beside the stack, their top edge level with the top of the housing you clicked (Settings: with the top of the stack, the header), and grow downwards (they move up only when the screen runs out).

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

- 🔵 **Working**: a new prompt or a tool call. Leaves on `Stop` (🟢, or 🟡 if Claude ended with a question; but while a background task of this task (or one started in the previous task up to 30 min ago, if you asked something in between) is still running, the session stays 🔵 with “Waiting on a background task”, because Claude carries on when it finishes; the same if Claude only reported in chat without a question. A question, a plan or an error stays 🟡. A background task’s completion notice continues the same task rather than starting a new one), on a permission prompt (🔴) or on an API error (🟠). Safety net: 5 min with no hook events, an unchanged transcript and no CPU load from the process and its commands. The session then turns grey with “Possibly stuck”.
- 🔴 **Question**: stays until you answer (a tool call or a new prompt turns it 🔵). No timer.
- 🟡 **In chat** and 🟢 **Done**: stay until you open that session's window or tab, click its row or send a new prompt. No blind timer.
- 🟠 **API error**: clears with the first successful reply.
- 🟣 **Waiting on cloud** (Remote Control sessions only): a report to the cloud without a question just ends the task (🟢 or grey). Violet appears only if the report ends with a question for you. It leaves on a new instruction from the cloud (🔵), a click on the row (grey) or when the session is archived in Claude Desktop (the row disappears). Safety net: if the last instruction came more than 30 min ago, the session turns grey.
- When the process exits (`SessionEnd` or a dead pid) the row disappears at once.

Each row shows how long the current state has lasted, e.g. “Waiting on cloud · 3 min”.

- **Four counters under the matrix** (for this agent's sessions only): “Needs attention” (questions, “in chat”, API errors; red, or yellow if it's only “in chat”), “Done”, “Working”, “Idle”. Zeros are dimmed. Paused sessions count as grey. **Clicking a counter** opens the panel on that tab (the grey one opens “Paused” when nothing is idle); clicking it again collapses the panel.
- **Two chips under the counters:** ⑂ subagents working and >_ background tasks running (dimmed at zero). A click opens the “Working” tab.
- **The gear** in the header opens Settings. The app version is in the tooltip of the name and the gear, at the top of the menu-bar menu and in Settings → System.
- **Clicking the matrix** opens the panel with that agent's sessions (“CODEX · SESSIONS”), and the chosen housing lights up slightly. Clicking another housing switches the panel to it; clicking the same one again collapses it.
- **Clicking outside the window** (in another app or on the desktop) collapses an open sessions or settings panel.
- **⌘ + ⇧ + K** from any app shows or hides the panel. No Accessibility permission needed.

## Sessions panel

- **Tabs** split the sessions: “Attention” (questions, “in chat”, API errors), “Working”, “Done”, “Paused” (paused and stopped), “Idle”. Each tab shows its count; “Attention” appears only when something needs you, and a new session there opens it by itself. The tab you pick is remembered; when it empties, the panel moves to the first tab that isn't empty. The panel is as tall as the tab's sessions, up to 8, and scrolls beyond that. The header sums up the agent: ● sessions working, ⑂ subagents working, >_ background tasks running. Idle sessions are dimmed and have no tree, except background tasks that still run; within a tab, red comes before yellow and the newest are on top.
- **A session row:** when the state changed, the project and the session title (from `/rename`, the automatic summary or the first prompt), the state with a timer (“Working 12 min”, “Waiting 3 min”, “Done · 5 min ago”). Below them is what Claude is doing right now, and at the bottom the model, git branch, context size and output tokens.
- **Live signals** on a working session: a coloured bar on the left, a pulsing dot before the current action, a line running along the bottom, and how long ago the agent last did something (“4s ago”); running subagents show the same “ago”. They stop when the screen sleeps.
- **Context:** at 80% or more an orange “CONTEXT 85%” tag appears, and one notification suggests running `/compact`.
- **Hovering a row** shows two icon buttons: an arrow (go to the session's terminal) and a folder (open the project in Finder). Their names are in the tooltips.
- **The model** is a tag next to the project name and next to each subagent.
- **The project is always the repository**, not the folder the agent happens to work in: for a git worktree (`git worktree add`, a subagent's `.claude/worktrees/agent-…`, even after it is deleted) it's the main repository; for a clone in a folder named after a branch, the name from `origin`; for a subfolder, the repository root. The branch is shown separately, in the bottom line (⎇).
- **Clicking a session** switches to its tab or window. A green or yellow session then turns grey. It also clears when you switch to its tab yourself.
- **Right click:** mark as idle, open the folder, copy the path.
- **Under each session is a tree** with two groups: “Working” (expanded) and “Done” (collapsed). Every group header shows the same summary: ⑂ the number of subagents, >_ the number of background tasks and, if any failed, ✕ with how many. A running subagent shows what it's doing; a finished one shows ✓ with its duration, then tokens and type, e.g. “70.2k tokens · implementer · 3 min ago”.
- **Background tasks** (Bash with `run_in_background`, or a command Claude Code moved to the background after a timeout) hang under the subagent that started them, or sit in the session's own groups. If a subagent has finished but its task is still running, the task moves under the session. The icon shows the state: >_ with a blinking dot while it runs, a green ✓ or a red ✕ when it ends. The last line of output shows under the title; a click opens the output file in your text editor. After a task ends it shows the result for 3 min (“done” or “exit 1”) and then disappears. A subagent's tasks fold with the chevron in front of its icon; folded, the subagent shows the state icons with counts on the right.
- **Pause, stop, resume** (Claude Code only). Hovering a working session shows ⏸ and ■; they are also in the right-click menu.
  - **Pause** lets the agent finish the step in progress, then stops the session (“Pausing after this step…”). If the agent is still choosing its next tool, that tool doesn't run. If the agent ends its turn before any step, the request is dropped.
  - **Stop** freezes the `claude` process and everything it started (`SIGSTOP`) right away. Commands, tests and servers stop where they are.
  - A paused or stopped session goes to the “Paused” section and gets a green “▶ RESUME” button. After a pause, Resume types “continue” into the session, like the restart button (needs Accessibility). After a stop, Resume unfreezes the processes (`SIGCONT`) and the work goes on from the same place. Freezes of up to 10 minutes have been tested, even in the middle of a reply; a much longer one can drop the API connection, and then the session shows an API error with a restart button.
  - **A subagent** gets ⏸ on hover. Its next tool call is refused with a note that it was paused, so the subagent wraps up and reports back, and the main agent carries on. ▶ asks the session to continue that subagent. Subagents have no separate stop: freezing one would freeze the whole session.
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
- builds the Treebits Bridge extension from `Bridge/` and installs it into Cursor / VS Code if present (the app is found by bundle id, so a renamed one or one outside `/Applications` works too; reload the editor window afterwards: Developer: Reload Window). With it a click opens exactly the right window and terminal (for a session in the Claude Code panel, that very conversation), and restoring types into the right terminal without stealing focus. In windows that were already open, run “Developer: Restart Extension Host”;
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

Hooks call `treebits-hook` (other agents with `--vendor codex|cursor|gemini`), which writes each session's state to `~/.claude/treebits/sessions/<id>.json` with a `vendor` field. The app reads these files every second, plus Claude Code transcripts in `~/.claude/projects/`, where it finds subagents, background tasks, tokens and API errors. The activity text the hook writes follows the UI language (the app keeps it in `~/.claude/treebits/lang`). Pause requests go the other way: the app writes `~/.claude/treebits/control/<id>.json`, and the hook answers Claude Code's next `PreToolUse` or `PostToolUse` event with “stop” (or refuses the tool for a subagent).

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
