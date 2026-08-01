# ==============================================================================
# SECTION 33: VS CODE / CURSOR EXTENSION - EDITOR LOGIC INTERFACE
# ==============================================================================
const vscode = require("vscode");
const { exec } = require("child_process");
const path = require("path");

function activate(context) {
    console.log("Sovereign Copilot active.");

    let disposable = vscode.commands.registerCommand("sovereign.inlineHeal", function () {
        const editor = vscode.window.activeTextEditor;
        if (!editor) return;

        let documentCode = editor.document.getText();
        let filePath = editor.document.fileName;

        vscode.window.showInformationMessage("Sovereign Copilot: Running semantic healing pass...");

        exec(`pwsh -ExecutionPolicy Bypass -Command "Invoke-SovereignLocalHealer -TargetScriptPath \\"${filePath}\\""`, (err, stdout, stderr) => {
            if (!err) {
                vscode.window.showInformationMessage("Sovereign Copilot: Code compilation stabilized.");
            } else {
                vscode.window.showErrorMessage("Sovereign Copilot: Healing failed - " + stderr);
            }
        });
    });

    context.subscriptions.push(disposable);
}

function deactivate() {}

module.exports = { activate, deactivate };