#!/usr/bin/env node
// Drive the web UI in headless Chromium. Needs Node 22+ and Chromium.
//   node tests/ui-test.mjs [URL] [screenshot directory]
import { spawn } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';

const url = process.argv[2] ?? 'http://127.0.0.1:5001';
const shots = process.argv[3];
const examples = join(dirname(import.meta.dirname), 'examples');
const profile = mkdtempSync(join(tmpdir(), 'hkt-ui-'));
const browser = spawn(process.env.CHROMIUM ?? 'chromium', [
  '--headless=new', '--no-sandbox', '--disable-gpu', '--window-size=1200,800',
  '--remote-debugging-port=0', `--user-data-dir=${profile}`, 'about:blank',
]);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let failed = false;

try {
  const port = await new Promise((resolve, reject) => {
    let log = '';
    browser.stderr.on('data', (d) => {
      const m = (log += d).match(/DevTools listening on ws:\/\/[^:]+:(\d+)/);
      if (m) resolve(m[1]);
    });
    browser.on('exit', () => reject(new Error(`Chromium exited: ${log}`)));
  });
  const pages = await (await fetch(`http://127.0.0.1:${port}/json`)).json();
  const ws = new WebSocket(pages.find((p) => p.type === 'page').webSocketDebuggerUrl);
  await new Promise((r) => (ws.onopen = r));
  let id = 0;
  const waiting = new Map();
  const pageErrors = [];
  ws.onmessage = ({ data }) => {
    const m = JSON.parse(data);
    if (m.id) waiting.get(m.id)(m);
    if (m.method === 'Runtime.exceptionThrown') pageErrors.push(m.params.exceptionDetails.exception?.description);
  };
  const send = (method, params = {}) =>
    new Promise((r) => { waiting.set(++id, r); ws.send(JSON.stringify({ id, method, params })); });
  const evaluate = async (expression) => {
    const r = await send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true });
    if (r.result.exceptionDetails) throw new Error(JSON.stringify(r.result.exceptionDetails));
    return r.result.result.value;
  };
  const text = () => evaluate('document.body.innerText');
  const until = async (what, check, ms = 30000) => {
    for (const end = Date.now() + ms; Date.now() < end; await sleep(100)) if (await check()) return;
    throw new Error(`timed out waiting for ${what}; page shows:\n${await text()}`);
  };
  const shows = (s) => until(JSON.stringify(s), async () => (await text()).includes(s));
  const click = async (label) => {
    const find = `[...document.querySelectorAll('button')].find(b => b.innerText.trim().split('\\n')[0].toLowerCase() === ${JSON.stringify(label.toLowerCase())} || b.title === ${JSON.stringify(label)})`;
    await until(`button ${label}`, () => evaluate(`!!${find}`));
    await evaluate(`${find}.click()`);
  };
  const open = async (path) => {
    await send('Page.navigate', { url: url + path });
    await until('the page', () => evaluate(`document.readyState === 'complete' && !!document.querySelector('main #playground')?.innerText`));
  };
  const shot = async (name) => {
    if (!shots) return;
    const r = await send('Page.captureScreenshot', { format: 'png' });
    writeFileSync(join(shots, `${name}.png`), Buffer.from(r.result.data, 'base64'));
  };
  const test = async (name, body) => {
    try { await body(); console.log(`ok   ${name}`); }
    catch (e) { failed = true; console.log(`FAIL ${name}\n     ${e.message}`); await shot(`FAIL-${name.replaceAll(' ', '-')}`); }
  };
  // The main button repeats the last action, so choose Run from the menu.
  const run = async () => {
    await click('Select what to build');
    await click('Run');
  };
  const withCode = (code) => open(`/?code=${encodeURIComponent(code)}`);

  await send('Runtime.enable');
  await send('Page.enable');

  await test('starting example runs', async () => {
    await open('/');
    await click('Run');
    await shows('Some(21)');
    await shows('[0.5, 1.0, 1.5]');
    await shot('run');
  });
  await test('menu has exactly the wanted tools', async () => {
    await click('Select what to build');
    await shows('Equivalent to cargo test');
    const t = await text();
    for (const s of ['Test', 'ASM', 'LLVM IR', 'MIR', 'HIR']) if (!t.includes(s)) throw new Error(`missing ${s}`);
    for (const s of ['WebAssembly', 'Nightly', 'TOOLS', 'Clippy']) if (t.includes(s)) throw new Error(`unexpected ${s}`);
    await shot('menu');
  });
  await test('HIR', async () => {
    await click('HIR');
    await shows('std::prelude::rust_2021');
    await shot('hir');
  });
  for (const [label, expected] of [['MIR', 'fn main() -> ()'], ['LLVM IR', 'source_filename'], ['ASM', 'main:']]) {
    await test(label, async () => {
      await click('Select what to build');
      await click(label);
      await shows(expected);
    });
  }
  await test('compiler crash is explained', async () => {
    await withCode(readFileSync(join(examples, 'compiler-crash.rs'), 'utf8'));
    await run();
    await shows('the experimental HKT compiler crashed');
    await shot('crash');
  });
  await test('session works after a crash', async () => {
    // Change the code without reloading, so that the same session is used.
    await until('the editor', () => evaluate(`!!document.querySelector('.ace_text-input')`));
    await evaluate(`document.querySelector('.ace_text-input').focus()`);
    const key = { key: 'a', code: 'KeyA', windowsVirtualKeyCode: 65, modifiers: 2, commands: ['selectAll'] };
    await send('Input.dispatchKeyEvent', { type: 'keyDown', ...key });
    await send('Input.dispatchKeyEvent', { type: 'keyUp', ...key });
    await send('Input.insertText', { text: 'fn main() { println!("still {}", "alive"); } //' });
    await shows('"alive"');
    await run();
    await shows('still alive');
  });
  await test('endless program can be stopped', async () => {
    await withCode('fn main() { println!("started"); loop {} }');
    await run();
    await shows('started');
    await until('a stop button', () => evaluate(`[...document.querySelectorAll('button')].some(b => /kill|stop/i.test(b.innerText))`));
    await evaluate(`[...document.querySelectorAll('button')].find(b => /kill|stop/i.test(b.innerText)).click()`);
    await shows('SIGKILL');
  });
  await test('help page', async () => {
    await open('/help');
    await shows('Higher-kinded types');
    await shot('help');
  });
  await test('no JavaScript errors', async () => {
    if (pageErrors.length) throw new Error(pageErrors.join('\n'));
  });
} catch (e) {
  failed = true;
  console.error(e);
} finally {
  browser.removeAllListeners('exit');
  browser.kill();
  await sleep(500);
  rmSync(profile, { recursive: true, force: true, maxRetries: 5 });
}
process.exit(failed ? 1 : 0);
