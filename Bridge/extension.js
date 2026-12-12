// Treebits Bridge: слухає команди від застосунку Treebits (~/.claude/treebits/cmd/*.cmd.json).
// Кожне вікно Cursor / VS Code перевіряє, чи сесія claude належить йому:
//  - термінал, чий процес-шел є предком claude → показує термінал / пише туди текст;
//  - сам extension host є предком claude (панель розширення Claude Code) → фокусує панель Claude.
const vscode = require('vscode');
const fs = require('fs');
const path = require('path');
const os = require('os');

const DIR = path.join(os.homedir(), '.claude', 'treebits', 'cmd');
const seen = new Set();

function activate(context) {
  try { fs.mkdirSync(DIR, { recursive: true }); } catch (_) {}
  const scan = () => {
    let files = [];
    try { files = fs.readdirSync(DIR); } catch (_) { return; }
    for (const f of files) {
      if (f.endsWith('.cmd.json') && !seen.has(f)) { seen.add(f); handle(f); }
    }
  };
  let watcher;
  try { watcher = fs.watch(DIR, scan); } catch (_) {}
  const timer = setInterval(scan, 400);
  context.subscriptions.push({ dispose() { clearInterval(timer); if (watcher) watcher.close(); } });
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function handle(file) {
  const full = path.join(DIR, file);
  let cmd;
  try { cmd = JSON.parse(fs.readFileSync(full, 'utf8')); } catch (_) { return; }
  if (Date.now() / 1000 - (cmd.created || 0) > 15) return;

  const ancestors = new Set(cmd.ancestors || []);
  let terminal;
  for (const t of vscode.window.terminals) {
    let pid;
    try { pid = await t.processId; } catch (_) {}
    if (pid && ancestors.has(pid)) { terminal = t; break; }
  }
  const ownsPanel = !terminal && ancestors.has(process.pid);
  if (!terminal && !ownsPanel) return;            // не наша сесія — мовчимо

  const folders = (vscode.workspace.workspaceFolders || []).map((f) => f.name);
  const res = {
    ok: true,
    mode: terminal ? 'terminal' : 'panel',
    workspace: vscode.workspace.name || folders[0] || '',
    folders,
  };
  try {
    if (terminal) {
      if (cmd.action === 'focus') terminal.show(false);
      if (cmd.action === 'restore') {
        terminal.sendText(cmd.text || 'продовжуй', false);
        await sleep(150);
        terminal.sendText('\r', false);
      }
    } else {
      const all = await vscode.commands.getCommands(true);
      // саме ця розмова: розширення Claude Code відкриває вкладку сесії за її id (або показує вже відкриту)
      if (cmd.action === 'focus' && cmd.session && all.includes('claude-vscode.editor.open')) {
        await vscode.commands.executeCommand('claude-vscode.editor.open', cmd.session);
        res.focusCommand = 'claude-vscode.editor.open';
      } else {
        const prefer = ['claude-vscode.focus', 'claude-code.focus', 'claude-vscode.sidebar.open', 'claude-vscode.editor.openLast'];
        const pick = prefer.find((c) => all.includes(c)) || all.find((c) => /claude/i.test(c) && /focus/i.test(c));
        if (pick) await vscode.commands.executeCommand(pick);
        res.focusCommand = pick || null;
      }
    }
  } catch (e) {
    res.ok = false;
    res.error = String(e);
  }
  try { fs.writeFileSync(full.replace(/\.cmd\.json$/, '.result.json'), JSON.stringify(res)); } catch (_) {}
}

function deactivate() {}

module.exports = { activate, deactivate };
