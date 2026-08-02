const vscode = require('vscode');
const { exec } = require('child_process');
const path = require('path');

function activate(context) {
    const statusBar = vscode.window.createStatusBarItem(vscode.StatusBarAlignment.Left, 100);
    statusBar.text = "$(shield) Sovereign";
    statusBar.tooltip = "Sovereign Recovery Harness";
    statusBar.command = 'sovereign.showStatus';
    statusBar.show();
    context.subscriptions.push(statusBar);

    const treeProvider = new SovereignNodeProvider();
    vscode.window.registerTreeDataProvider('sovereignNodes', treeProvider);

    context.subscriptions.push(
        vscode.commands.registerCommand('sovereign.showStatus', () => {
            vscode.window.showInformationMessage('Sovereign Harness Active');
        }),
        vscode.commands.registerCommand('sovereign.healFile', async () => {
            const editor = vscode.window.activeTextEditor;
            if (!editor) return;
            const filePath = editor.document.fileName;
            const harnessPath = path.join(__dirname, 'SovereignLocalHealer.ps1');
            exec(`pwsh -NoProfile -ExecutionPolicy Bypass -File "${harnessPath}" -ScriptPath "${filePath}"`, (err, stdout) => {
                if (err) vscode.window.showErrorMessage(`Heal failed: ${err.message}`);
                else vscode.window.showInformationMessage(`Healed: ${filePath}`);
            });
        }),
        vscode.commands.registerCommand('sovereign.deploySwarm', () => {
            const oneClick = path.join(__dirname, 'SovereignOneClick.ps1');
            exec(`pwsh -NoProfile -ExecutionPolicy Bypass -File "${oneClick}"`, (err) => {
                if (err) vscode.window.showErrorMessage(`Deploy failed: ${err.message}`);
                else vscode.window.showInformationMessage('Swarm deployed');
            });
        })
    );
}

class SovereignNodeProvider {
    constructor() { this._onDidChange = new vscode.EventEmitter(); }
    get onDidChangeTreeData() { return this._onDidChange.event; }
    getTreeItem(element) { return element; }
    getChildren() {
        return [
            new vscode.TreeItem('NODE-01', vscode.TreeItemCollapsibleState.None),
            new vscode.TreeItem('NODE-02', vscode.TreeItemCollapsibleState.None),
            new vscode.TreeItem('NODE-03', vscode.TreeItemCollapsibleState.None)
        ];
    }
}

function deactivate() {}
module.exports = { activate, deactivate };
