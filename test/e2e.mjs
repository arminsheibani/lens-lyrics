// End-to-end check: fake Spotify event -> real Mac app -> real relay -> glasses page at 600x600.
// Needs /tmp/ll with the app built by test/build.sh, the `fake` binary and playwright-core.
import http from 'node:http';
import { readFile } from 'node:fs/promises';
import { execFileSync, spawn, execSync } from 'node:child_process';
import { createRequire } from 'node:module';
import path from 'node:path';
import os from 'node:os';

const tmp = '/tmp/ll';
const { chromium } = createRequire(tmp + '/')('playwright-core');
const web = new URL('../docs/', import.meta.url);
const types = { '.html': 'text/html', '.js': 'text/javascript', '.png': 'image/png', '.svg': 'image/svg+xml', '.json': 'application/json' };
const server = http.createServer(async (q, r) => {
  const p = new URL(q.url, 'http://x').pathname.replace(/^\/$/, '/index.html');
  try {
    const body = await readFile(new URL('.' + p, web));
    r.writeHead(200, { 'content-type': types[path.extname(p)] });
    r.end(body);
  } catch { r.writeHead(404); r.end(); }
}).listen(8765);

const shell = execSync(`ls -d "${os.homedir()}"/Library/Caches/ms-playwright/chromium_headless_shell-*/*/*shell | tail -1`).toString().trim();
const browser = await chromium.launch({ executablePath: shell });
const page = await browser.newPage({ viewport: { width: 600, height: 600 } });
const errors = [];
page.on('pageerror', (e) => errors.push(e.message));
page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text()); });
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const shot = (n) => page.screenshot({ path: `${tmp}/${n}.png` });
const fake = (...a) => execFileSync(tmp + '/fake', a.map(String));
let failed = 0;
const check = (name, ok, extra = '') => { if (!ok) failed++; console.log(ok ? 'PASS' : 'FAIL', name, extra); };
const now = () => page.evaluate(() => ({
  index: current, pos: state && position(), at: lines?.[current]?.at, next: lines?.[current + 1]?.at,
  card: lines ? null : document.getElementById('title').textContent + ' | ' + document.getElementById('detail').textContent,
  shown: [...document.querySelectorAll('#track p.on')].length,
  inView: (() => { const p = document.querySelector('#track p.on'); if (!p) return null; const b = p.getBoundingClientRect(); return b.top >= 0 && b.bottom <= innerHeight && b.right <= innerWidth; })(),
}));
const until = async (fn, ms = 12000) => { const end = Date.now() + ms; while (Date.now() < end) { if (await page.evaluate(fn)) return true; await wait(100); } return false; };
const synced = (s) => s.at <= s.pos + 0.05 && (s.next === undefined || s.next > s.pos - 0.15);

// 1. Pairing screen and demo
await page.goto('http://localhost:8765/');
await shot('1-pair');
await page.goto('http://localhost:8765/?demo');
await wait(2500); await shot('2-demo-dots');
await wait(8500); await shot('3-demo-lines');
const d = await now();
check('demo is on the right line', synced(d) && d.inView, JSON.stringify(d));

await page.evaluate(() => show([{ at: 0, text: 'سلام دنیا' }, { at: 90, text: 'Hello' }]));
check('right-to-left lines sit on the right', await page.evaluate(() => [...document.querySelectorAll('#track p')].map((p) => {
  const r = document.createRange(); r.selectNodeContents(p); const b = r.getBoundingClientRect(); return b.left > innerWidth / 2 ? 'R' : 'L'; }).join('') === 'RL'));

// 2. The real Mac app
const mac = spawn(`${tmp}/Lens Lyrics.app/Contents/MacOS/LensLyrics`, { env: { ...process.env, LENS_LYRICS_TEST: '1', LENS_LYRICS_URL: 'http://localhost:8765/' } });
await wait(2000);
const code = execSync('defaults read uk.co.archii.lenslyrics.test code').toString().trim();
await page.goto('http://localhost:8765/?x#' + code);
await wait(1500);
check('waits for a song', (await now()).card?.startsWith('Play a song'));

const t0 = Date.now();
fake('The Chain - 2004 Remaster', 'Fleetwood Mac', 'Rumours', 270, 60, 'Playing');
check('song reaches the page', await until(() => !!lines), (Date.now() - t0) + 'ms');
let s = await now();
check('line matches position', synced(s) && s.inView && s.shown === 1, JSON.stringify(s));
await wait(9000);
s = await now();
check('still in step 9s later', synced(s) && s.pos > 68 && s.pos < 73, JSON.stringify(s));

fake('The Chain - 2004 Remaster', 'Fleetwood Mac', 'Rumours', 270, 72, 'Paused');
check('pause arrives', await until(() => state.playing === false));
const a = await now(); await wait(2500); const b = await now();
check('pause holds the line', a.pos === b.pos && a.index === b.index && b.pos === 72);

fake('The Chain - 2004 Remaster', 'Fleetwood Mac', 'Rumours', 270, 200, 'Playing');
check('jump arrives', await until(() => state.playing && position() > 199));
s = await now(); check('jump lands on the right line', synced(s), JSON.stringify(s));

await page.keyboard.press('ArrowRight'); await page.keyboard.press('ArrowUp'); await page.keyboard.press('ArrowUp');
await wait(500);
check('timing and size controls', await page.evaluate(() => nudge === 0.25 && size === 3));
await page.evaluate(() => { let w = 0, n = 0; lines.forEach((l, i) => { if ((l.text || '').length > w) { w = l.text.length; n = i; } }); state.playing = false; state.pos = lines[n].at - nudge; tick(); });
await wait(500);
check('longest line fits at the largest size', (await now()).inView);

fake('Zzqx Not A Real Song', 'Nobody Qqzx', 'None', 200, 5, 'Playing');
check('missing lyrics explained', await until(() => document.getElementById('detail').textContent.startsWith('No timed')));
await shot('4-missing');
fake('x', 'x', 'x', 1, 0, 'Stopped');
check('stop clears the lens', await until(() => document.getElementById('title').textContent.startsWith('Play a song')));

// 3. Opening the page mid-song, then quitting the Mac app
fake('The Chain - 2004 Remaster', 'Fleetwood Mac', 'Rumours', 270, 100, 'Playing');
await wait(4000);
await page.goto('http://localhost:8765/?y#' + code);
check('opening mid-song catches up', await until(() => !!lines && position() > 103));
s = await now(); check('and is in step', synced(s), JSON.stringify(s));
mac.kill('SIGKILL');

const real = errors.filter((e) => !/404/.test(e));   // a 404 from the lyrics search is an expected answer
check('no page errors', !real.length, real.join('; '));
await browser.close(); server.close();
console.log(failed ? `${failed} failed` : 'All passed');
process.exit(failed ? 1 : 0);
