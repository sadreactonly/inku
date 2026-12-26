const vscode = require('vscode');
const fs = require('node:fs/promises');
const { createReadStream, createWriteStream } = require('node:fs');
const { createHash } = require('node:crypto');
const path = require('node:path');
const https = require('node:https');
const { pipeline } = require('node:stream/promises');
const { execFile, spawn } = require('node:child_process');
const { promisify } = require('node:util');

const run = promisify(execFile);
const sdkUrl = 'https://github.com/sadreactonly/inku/releases/latest/download/inku-macos-arm64.zip';
const downloadHosts = new Set(['github.com', 'release-assets.githubusercontent.com', 'objects.githubusercontent.com']);

async function chooseFolder(label, defaultPath) {
  const selection = await vscode.window.showOpenDialog({
    openLabel: label,
    canSelectFiles: false,
    canSelectFolders: true,
    canSelectMany: false,
    defaultUri: defaultPath ? vscode.Uri.file(defaultPath) : undefined,
  });
  return selection?.[0]?.fsPath;
}

async function cliAt(sdk) {
  if (!sdk) return;
  const cli = path.join(sdk, 'bin', 'inku');
  if ((await fs.stat(cli).catch(() => null))?.isFile()) return cli;
}

function requireLocalMac() {
  if (process.platform !== 'darwin' || vscode.env.remoteName) {
    throw new Error('The Inku simulator needs a local VS Code window on macOS.');
  }
}

async function selectSdk(context) {
  requireLocalMac();
  const sdk = await chooseFolder('Select the Inku SDK', context.globalState.get('sdk'));
  if (!sdk) return;
  if (!await cliAt(sdk)) {
    throw new Error('Choose the SDK folder containing bin/inku.');
  }
  await context.globalState.update('sdk', sdk);
  return sdk;
}

async function download(url, destination, redirects = 0) {
  const source = new URL(url);
  if (source.protocol !== 'https:' || !downloadHosts.has(source.hostname) || redirects > 5) {
    throw new Error('Unexpected destination while downloading the Inku SDK.');
  }
  const response = await new Promise((resolve, reject) => {
    const request = https.get(source, resolve);
    request.on('error', reject);
    request.setTimeout(30_000, () => request.destroy(new Error('Inku SDK download timed out.')));
  });
  if ([301, 302, 303, 307, 308].includes(response.statusCode) && response.headers.location) {
    response.resume();
    return download(new URL(response.headers.location, source), destination, redirects + 1);
  }
  if (response.statusCode !== 200) {
    response.resume();
    throw new Error(`Could not download the Inku SDK (HTTP ${response.statusCode}).`);
  }
  await pipeline(response, createWriteStream(destination, { flags: 'wx' }));
}

async function downloadSdk(context) {
  requireLocalMac();
  if (process.arch !== 'arm64') {
    throw new Error('The downloadable Inku SDK requires an Apple Silicon Mac.');
  }
  const storage = context.globalStorageUri.fsPath;
  const sdk = path.join(storage, 'inku');
  if (!await cliAt(sdk)) {
    await vscode.window.withProgress({
      location: vscode.ProgressLocation.Notification,
      title: 'Downloading Inku SDK',
    }, async () => {
      await fs.mkdir(storage, { recursive: true });
      const staging = await fs.mkdtemp(path.join(storage, 'download-'));
      try {
        const zip = path.join(staging, 'sdk.zip');
        const checksum = path.join(staging, 'sdk.zip.sha256');
        await download(sdkUrl + '.sha256', checksum);
        await download(sdkUrl, zip);
        const expected = (await fs.readFile(checksum, 'utf8')).trim().split(/\s+/, 1)[0];
        const hash = createHash('sha256');
        for await (const chunk of createReadStream(zip)) hash.update(chunk);
        if (!/^[a-f0-9]{64}$/i.test(expected) || hash.digest('hex') !== expected.toLowerCase()) {
          throw new Error('The Inku SDK download did not match its published SHA-256 checksum.');
        }
        await run('/usr/bin/ditto', ['-x', '-k', zip, staging]);
        const unpacked = path.join(staging, 'inku');
        if (!await cliAt(unpacked)) {
          throw new Error('The Inku SDK download does not contain bin/inku.');
        }
        try {
          await fs.rename(unpacked, sdk);
        } catch (error) {
          if (!await cliAt(sdk)) throw error;
        }
      } finally {
        await fs.rm(staging, { recursive: true, force: true });
      }
    });
  }
  await context.globalState.update('sdk', sdk);
  return sdk;
}

async function getCli(context) {
  const cli = await cliAt(context.globalState.get('sdk'));
  if (cli) return cli;
  const installed = await cliAt(path.join(context.globalStorageUri.fsPath, 'inku'));
  if (installed) return installed;

  const actions = process.arch === 'arm64'
    ? ['Download Inku SDK', 'Select Local SDK']
    : ['Select Local SDK'];
  const action = await vscode.window.showInformationMessage('Set up the Inku SDK to continue.', ...actions);
  const sdk = action === 'Download Inku SDK'
    ? await downloadSdk(context)
    : action === 'Select Local SDK' ? await selectSdk(context) : undefined;
  return cliAt(sdk);
}

async function createProject(context) {
  requireLocalMac();
  const cli = await getCli(context);
  if (!cli) return;
  const name = await vscode.window.showInputBox({
    title: 'New Inku Project',
    prompt: 'Enter the Dart package name',
    placeHolder: 'my_reader',
    validateInput: (value) => /^[a-z][a-z0-9_]{0,39}$/.test(value)
      ? undefined
      : 'Use up to 40 lowercase letters, digits and underscores, starting with a letter.',
  });
  if (!name) return;
  const parent = await chooseFolder('Select the project’s parent folder', context.globalState.get('parent'));
  if (!parent) return;
  const project = path.join(parent, name);
  await vscode.window.withProgress({
    location: vscode.ProgressLocation.Notification,
    title: 'Creating Inku project',
  }, () => run(cli, ['create', project]));
  await context.globalState.update('parent', parent);
  await vscode.commands.executeCommand('vscode.openFolder', vscode.Uri.file(project), true);
}

async function projectFolders() {
  const folders = (vscode.workspace.workspaceFolders ?? []).filter(folder => folder.uri.scheme === 'file');
  const found = await Promise.all(folders.map(async folder => {
    const manifest = await fs.stat(path.join(folder.uri.fsPath, 'ink.json')).catch(() => null);
    return manifest?.isFile() ? folder : undefined;
  }));
  return found.filter(Boolean);
}

async function chooseProject() {
  const projects = await projectFolders();
  if (!projects.length) throw new Error('Open an Inku project folder to run the simulator.');
  if (projects.length === 1) return projects[0];
  const active = vscode.window.activeTextEditor?.document.uri;
  const folder = active && vscode.workspace.getWorkspaceFolder(active);
  if (folder && projects.includes(folder)) return folder;
  const apps = projects.map(project => ({ label: project.name, description: project.uri.fsPath, project }));
  return (await vscode.window.showQuickPick(apps, { placeHolder: 'Choose an Inku project' }))?.project;
}

function activate(context) {
  const output = vscode.window.createOutputChannel('Inku');
  const processes = new Map();
  async function refreshProjectContext() {
    const projects = await projectFolders();
    await vscode.commands.executeCommand('setContext', 'inku.hasProject', projects.length > 0);
  }

  function register(command, callback) {
    context.subscriptions.push(vscode.commands.registerCommand(command, async () => {
      try {
        await callback();
      } catch (error) {
        vscode.window.showErrorMessage(error.stderr?.trim() || error.message);
      }
    }));
  }

  register('inkUi.createProject', () => createProject(context));
  register('inkUi.downloadSdk', async () => {
    const sdk = await downloadSdk(context);
    vscode.window.showInformationMessage(`Inku SDK ready at ${sdk}`);
  });
  register('inkUi.selectSdk', () => selectSdk(context));
  register('inkUi.run', async () => {
    requireLocalMac();
    if (!vscode.workspace.isTrusted) {
      throw new Error('Trust this workspace before running its Inku app.');
    }
    const project = await chooseProject();
    if (!project) return;
    const cwd = project.uri.fsPath;
    if (processes.has(cwd)) return;
    const cli = await getCli(context);
    if (!cli || processes.has(cwd)) return;

    output.appendLine(`Running Inku from ${cwd}`);
    const child = spawn(cli, ['run'], { cwd, stdio: ['ignore', 'pipe', 'pipe'] });
    processes.set(cwd, child);
    child.stdout.on('data', chunk => output.append(chunk.toString()));
    child.stderr.on('data', chunk => output.append(chunk.toString()));
    child.on('error', error => vscode.window.showErrorMessage(error.message));
    child.on('close', (code, signal) => {
      processes.delete(cwd);
      if (code !== null && code !== 0 && !signal) {
        output.show(true);
        vscode.window.showErrorMessage(`The Inku simulator stopped with exit code ${code}.`);
      }
    });
  });

  const watcher = vscode.workspace.createFileSystemWatcher('**/ink.json', false, true, false);
  context.subscriptions.push(output, watcher, watcher.onDidCreate(refreshProjectContext),
    watcher.onDidDelete(refreshProjectContext), vscode.workspace.onDidChangeWorkspaceFolders(refreshProjectContext),
    { dispose: () => { for (const child of processes.values()) child.kill(); } });
  return refreshProjectContext();
}

module.exports = { activate };
