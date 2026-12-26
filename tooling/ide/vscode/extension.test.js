const assert = require('node:assert/strict');
const { EventEmitter } = require('node:events');
const { createHash } = require('node:crypto');
const fs = require('node:fs/promises');
const os = require('node:os');
const path = require('node:path');
const { Readable } = require('node:stream');
const { test } = require('node:test');
const vm = require('node:vm');

const zip = Buffer.from('test SDK archive');
const checksum = createHash('sha256').update(zip).digest('hex');

async function harness(t, options = {}) {
  const base = await fs.mkdtemp(path.join(os.tmpdir(), 'inku-extension-'));
  t.after(() => fs.rm(base, { recursive: true, force: true }));
  const sdk = path.join(base, 'storage', 'inku');
  const project = path.join(base, 'my_app');
  await fs.mkdir(project);
  await fs.writeFile(path.join(project, 'ink.json'), '{}');
  const folder = { name: 'my_app', uri: { fsPath: project, scheme: 'file' } };
  const state = new Map();
  const handlers = new Map();
  const calls = [];
  const errors = [];
  const stubEvent = () => ({ dispose() {} });
  const host = {
    env: {},
    workspace: {
      isTrusted: options.trusted ?? true,
      workspaceFolders: [folder],
      createFileSystemWatcher: () => ({ onDidCreate: stubEvent, onDidDelete: stubEvent, dispose() {} }),
      onDidChangeWorkspaceFolders: stubEvent,
    },
    commands: {
      registerCommand: (name, callback) => handlers.set(name, callback),
      executeCommand: (...args) => calls.push(args),
    },
    window: {
      createOutputChannel: () => ({ append() {}, appendLine() {} }),
      showInformationMessage: () => 'Download Inku SDK',
      showErrorMessage: message => errors.push(message),
      withProgress: (_, run) => run(),
    },
    ProgressLocation: { Notification: 1 },
  };
  const mocks = {
    vscode: host,
    'node:https': {
      get: (url, callback) => {
        const request = new EventEmitter();
        request.setTimeout = () => {};
        const response = Readable.from(url.pathname.endsWith('.sha256')
          ? [(options.badChecksum ? '0'.repeat(64) : checksum) + '  ink-sdk.zip\n']
          : [zip]);
        response.statusCode = 200;
        queueMicrotask(() => callback(response));
        return request;
      },
    },
    'node:child_process': {
      execFile: (program, args, callback) => {
        assert.equal(program, '/usr/bin/ditto');
        const extracted = path.join(args.at(-1), 'inku', 'bin');
        fs.mkdir(extracted, { recursive: true })
          .then(() => fs.writeFile(path.join(extracted, 'inku'), ''))
          .then(() => callback(null), callback);
      },
      spawn: (program, args, spawnOptions) => {
        calls.push(['spawn', program, args, spawnOptions.cwd]);
        const child = new EventEmitter();
        child.stdout = new EventEmitter();
        child.stderr = new EventEmitter();
        return child;
      },
    },
  };
  const module = { exports: {} };
  const source = await fs.readFile(path.join(__dirname, 'extension.js'), 'utf8');
  vm.runInNewContext(source, {
    module,
    require: name => mocks[name] ?? require(name),
    process: { arch: 'arm64', platform: 'darwin' },
    URL,
  });
  await module.exports.activate({
    subscriptions: [],
    globalStorageUri: { fsPath: path.dirname(sdk) },
    globalState: { get: key => state.get(key), update: (key, value) => state.set(key, value) },
  });
  return { handlers, calls, errors, project, sdk, state };
}

test('first simulator run downloads the SDK and uses the workspace as its working directory', async t => {
  const { handlers, calls, project, sdk, state, errors } = await harness(t);
  assert.deepEqual(calls[0], ['setContext', 'inku.hasProject', true]);
  await handlers.get('inkUi.run')();
  await handlers.get('inkUi.run')();
  assert.equal(state.get('sdk'), sdk);
  assert.equal(calls.length, 2);
  assert.equal(calls[1][0], 'spawn');
  assert.equal(calls[1][1], path.join(sdk, 'bin', 'inku'));
  assert.equal(calls[1][2][0], 'run');
  assert.equal(calls[1][3], project);
  assert.deepEqual(errors, []);
});

test('corrupt downloads never become the active SDK', async t => {
  const { handlers, calls, errors, state, sdk } = await harness(t, { badChecksum: true });
  await handlers.get('inkUi.run')();
  assert.match(errors[0], /did not match its published SHA-256 checksum/);
  assert.equal(calls.length, 1);
  assert.equal(state.has('sdk'), false);
  assert.deepEqual(await fs.readdir(path.dirname(sdk)), []);
});

test('the simulator uses workspace trust even when invoked directly', async t => {
  const { handlers, calls, errors, state } = await harness(t, { trusted: false });
  await handlers.get('inkUi.run')();
  assert.match(errors[0], /Trust this workspace/);
  assert.equal(calls.length, 1);
  assert.equal(state.has('sdk'), false);
});
