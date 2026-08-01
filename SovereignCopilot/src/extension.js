const vscode = require("vscode");
const { exec, execFile } = require("child_process");
const path = require("path");
const fs = require("fs");

let diagnosticCollection;
let debounceTimer = null;
let watcherEnabled = true;
let statusBarItem;

function activate(context) {
  console.log("[Sovereign] Extension active.");

  diagnosticCollection = vscode.languages.createDiagnosticCollection("sovereign");
  context.subscriptions.push(diagnosticCollection);

  statusBarItem = vscode.window.createStatusBarItem(vscode.StatusBarAlignment.Right, 100);
  statusBarItem.text = "$(shield) Sovereign";
  statusBarItem.tooltip = "Sovereign Copilot Engine — Zero-Dependency Healer";
  statusBarItem.show();
  context.subscriptions.push(statusBarItem);

  const healCmd = vscode.commands.registerCommand("sovereign.inlineHeal", () => {
    const editor = vscode.window.activeTextEditor;
    if (!editor) return;
    runHealer(editor);
  });
  context.subscriptions.push(healCmd);

  const toggleCmd = vscode.commands.registerCommand("sovereign.toggleWatcher", () => {
    watcherEnabled = !watcherEnabled;
    vscode.window.showInformationMessage(`Sovereign background watcher ${watcherEnabled ? "enabled" : "disabled"}.`);
    statusBarItem.text = watcherEnabled ? "$(shield) Sovereign" : "$(shield) Sovereign (off)";
  });
  context.subscriptions.push(toggleCmd);

  const dashCmd = vscode.commands.registerCommand("sovereign.showDashboard", () => {
    const panel = vscode.window.createWebviewPanel("sovereignDash", "Sovereign Dashboard", vscode.ViewColumn.Beside, {});
    panel.webview.html = renderDashboard();
  });
  context.subscriptions.push(dashCmd);

  const changeDisposable = vscode.workspace.onDidChangeTextDocument((event) => {
    if (!watcherEnabled) return;
    const cfg = vscode.workspace.getConfiguration("sovereign");
    if (!cfg.get("enableAutoHeal", true)) return;
    if (event.document.uri.scheme !== "file") return;

    if (debounceTimer) clearTimeout(debounceTimer);
    const delay = cfg.get("debounceMs", 500);
    debounceTimer = setTimeout(() => {
      const editor = vscode.window.activeTextEditor;
      if (editor && editor.document === event.document) {
        runHealer(editor);
      }
    }, delay);
  });
  context.subscriptions.push(changeDisposable);

  const saveDisposable = vscode.workspace.onDidSaveTextDocument((doc) => {
    if (!watcherEnabled) return;
    const editor = vscode.window.activeTextEditor;
    if (editor && editor.document === doc) {
      runHealer(editor);
    }
  });
  context.subscriptions.push(saveDisposable);
}

function runHealer(editor) {
  const cfg = vscode.workspace.getConfiguration("sovereign");
  const healerPath = cfg.get("healerPath");
  const filePath = editor.document.fileName;

  if (!fs.existsSync(healerPath)) {
    vscode.window.showWarningMessage(`Sovereign: Healer script not found at ${healerPath}`);
    return;
  }

  statusBarItem.text = "$(sync~spin) Sovereign healing...";

  const escaped = filePath.replace(/'/g, "''");
  const cmd = `pwsh -NoProfile -ExecutionPolicy Bypass -File "${healerPath}" -TargetScriptPath '${escaped}'`;

  exec(cmd, { timeout: 10000 }, (err, stdout, stderr) => {
    if (err) {
      statusBarItem.text = "$(shield) Sovereign (error)";
      vscode.window.showErrorMessage(`Sovereign heal failed: ${stderr || err.message}`);
      return;
    }

    const lines = (stdout || "").trim().split(/\r?\n/);
    const healed = lines.some((l) => l.includes("[SUCCESS]") || l.includes("[HEALED]"));
    const stable = lines.some((l) => l.includes("stable") || l.includes("No changes needed"));

    if (healed) {
      vscode.window.showInformationMessage("Sovereign: Code buffer healed.");
      reloadEditor(editor);
    } else if (stable) {
      statusBarItem.text = "$(shield) Sovereign";
    } else {
      statusBarItem.text = "$(shield) Sovereign";
    }
  });
}

function reloadEditor(editor) {
  const filePath = editor.document.fileName;
  fs.readFile(filePath, "utf8", (err, data) => {
    if (err) return;
    editor.edit((editBuilder) => {
      const fullRange = new vscode.Range(
        editor.document.positionAt(0),
        editor.document.positionAt(editor.document.getText().length)
      );
      editBuilder.replace(fullRange, data);
    }).then(() => {
      statusBarItem.text = "$(shield) Sovereign";
    });
  });
}

function renderDashboard() {
  return `<!DOCTYPE html>
<html>
<head>
<meta charset="UTF-8">
<title>Sovereign Dashboard</title>
<style>
body { font-family: 'Segoe UI', sans-serif; background: #0f172a; color: #e2e8f0; padding: 24px; }
.card { background: #1e293b; border-radius: 12px; padding: 20px; margin-bottom: 16px; border: 1px solid #334155; }
h1 { color: #38bdf8; margin-top: 0; }
.metric { font-size: 28px; font-weight: bold; }
.label { font-size: 13px; color: #94a3b8; }
.grid { display: grid; grid-template-columns: repeat(3, 1fr); gap: 16px; }
.ok { color: #4ade80; }
</style>
</head>
<body>
<div class="card">
<h1>Sovereign Copilot Engine</h1>
<p>Zero-Dependency Local Healer — No external models, no network calls.</p>
<div class="grid">
<div><div class="metric ok">ONLINE</div><div class="label">Engine State</div></div>
<div><div class="metric">AST</div><div class="label">Parser Mode</div></div>
<div><div class="metric">0ms</div><div class="label">Network Latency</div></div>
</div>
</div>
<div class="card">
<h3>Active Protections</h3>
<ul>
<li>Quote boundary healing (single + double)</li>
<li>Brace scope unwinding ({ } stack)</li>
<li>Parenthesis balancing ( )</li>
<li>Bracket balancing [ ]</li>
<li>Native PowerShell AST validation</li>
</ul>
</div>
</body>
</html>`;
}

function deactivate() {
  if (debounceTimer) clearTimeout(debounceTimer);
  if (statusBarItem) statusBarItem.dispose();
}

module.exports = { activate, deactivate };