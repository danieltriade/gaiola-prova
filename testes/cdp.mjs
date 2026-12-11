// Cliente CDP mínimo (Node 22, sem dependências): Chrome headless com WebGL2 por software.
import { spawn } from 'node:child_process';
import { setTimeout as sleep } from 'node:timers/promises';
import { writeFileSync } from 'node:fs';
export { sleep };

export async function launch(port = 9444, extra = []) {
  const proc = spawn('google-chrome', ['--headless=new', `--remote-debugging-port=${port}`, '--no-first-run',
    '--no-default-browser-check', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist',
    '--user-data-dir=/tmp/chrome-gaiola-' + port, ...extra, 'about:blank'], { stdio: 'ignore' });
  let ver;
  for (let i = 0; i < 150; i++) { try { ver = await (await fetch(`http://127.0.0.1:${port}/json/version`)).json(); break; } catch (e) { await sleep(200); } }
  const ws = new WebSocket(ver.webSocketDebuggerUrl);
  await new Promise(r => ws.addEventListener('open', r));
  let id = 0; const pend = new Map(), handlers = [];
  ws.addEventListener('message', ev => {
    const m = JSON.parse(ev.data);
    if (m.id && pend.has(m.id)) { const { ok, ko } = pend.get(m.id); pend.delete(m.id); m.error ? ko(new Error(m.error.message)) : ok(m.result); }
    else handlers.forEach(h => h(m));
  });
  const send = (method, params = {}, sessionId) => new Promise((ok, ko) => { const i = ++id; pend.set(i, { ok, ko }); ws.send(JSON.stringify({ id: i, method, params, sessionId })); });
  return { proc, send, on: h => handlers.push(h), close: () => { try { ws.close(); } catch (e) {} proc.kill('SIGKILL'); } };
}

const KEYS = { KeyW: 87, KeyA: 65, KeyS: 83, KeyD: 68, KeyK: 75, KeyJ: 74, KeyE: 69, KeyT: 84, KeyR: 82, Space: 32, ShiftLeft: 16, ArrowUp: 38, ArrowDown: 40, ArrowLeft: 37, ArrowRight: 39, F3: 114, F2: 113 };

export async function page(b, { w = 960, h = 720 } = {}) {
  const { targetId } = await b.send('Target.createTarget', { url: 'about:blank' });
  const { sessionId } = await b.send('Target.attachToTarget', { targetId, flatten: true });
  const s = (m, p) => b.send(m, p, sessionId);
  const P = { s, console: [], errors: [], bytes: 0, bad: [] };
  b.on(m => {
    if (m.sessionId !== sessionId) return;
    if (m.method === 'Runtime.consoleAPICalled') { const t = m.params.args.map(a => a.value ?? a.description).join(' '); P.console.push(t); if (m.params.type === 'error') P.errors.push(t); }
    if (m.method === 'Runtime.exceptionThrown') P.errors.push('EXC ' + (m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text));
    if (m.method === 'Network.loadingFinished') P.bytes += m.params.encodedDataLength;
    if (m.method === 'Network.responseReceived' && m.params.response.status >= 400) P.bad.push(m.params.response.status + ' ' + m.params.response.url);
  });
  await s('Runtime.enable'); await s('Network.enable'); await s('Page.enable');
  await s('Network.setCacheDisabled', { cacheDisabled: true });
  await s('Emulation.setDeviceMetricsOverride', { width: w, height: h, deviceScaleFactor: 1, mobile: false });
  P.eval = async (expr) => { const r = await s('Runtime.evaluate', { expression: expr, awaitPromise: true, returnByValue: true }); if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text); return r.result.value; };
  P.goto = async (url) => { await s('Page.navigate', { url }); };
  P.state = () => P.eval('window.gaiolaState || null');
  P.cmd = async (c) => { await P.eval(`window.gaiolaCmd=${JSON.stringify(c)}`); await sleep(600); };
  P.key = async (code, type) => s('Input.dispatchKeyEvent', { type, code, key: code.replace(/^Key/, '').toLowerCase(), windowsVirtualKeyCode: KEYS[code], nativeVirtualKeyCode: KEYS[code] });
  P.down = (code) => P.key(code, 'keyDown');
  P.up = (code) => P.key(code, 'keyUp');
  P.press = async (code, ms = 120) => { await P.down(code); await sleep(ms); await P.up(code); };
  P.click = async (x, y) => { for (const type of ['mousePressed', 'mouseReleased']) await s('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 }); };
  P.mouse = async (type, x, y, button = 'none') => s('Input.dispatchMouseEvent', { type, x, y, button: type === 'mouseMoved' ? (button === 'none' ? 'none' : button) : button, buttons: button === 'right' && type !== 'mouseReleased' ? 2 : 0, clickCount: type === 'mouseMoved' ? 0 : 1 });
  P.shot = async (file) => { const r = await s('Page.captureScreenshot', { format: 'png' }); writeFileSync(file, Buffer.from(r.data, 'base64')); };
  P.waitFor = async (expr, ms = 60000) => { const t0 = Date.now(); while (Date.now() - t0 < ms) { try { if (await P.eval(expr)) return true; } catch (e) {} await sleep(200); } throw new Error('timeout: ' + expr); };
  return P;
}
