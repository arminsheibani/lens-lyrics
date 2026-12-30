// Turns real screenshots into short looping "click here" clips.
// node clips/make.mjs [name]   Screenshots live in clips/screens, results go to guide/.
import { createRequire } from 'node:module';
import { execFileSync, execSync } from 'node:child_process';
import { readFileSync, mkdirSync, rmSync, statSync } from 'node:fs';
import os from 'node:os';
const need = createRequire('/tmp/ll/');
const { chromium } = need('playwright-core');
const ffmpeg = need('ffmpeg-static');
const here = decodeURIComponent(new URL('./', import.meta.url).pathname);
const W = 640, H = 480, FPS = 15, BAR = 64;
const clips = JSON.parse(readFileSync(here + 'clips.json'));
const only = process.argv[2];
const shell = execSync(`ls -d "${os.homedir()}"/Library/Caches/ms-playwright/chromium_headless_shell-*/*/*shell | tail -1`).toString().trim();
const browser = await chromium.launch({ executablePath: shell });

for (const [name, clip] of Object.entries(clips)) {
  if (only && only !== name) continue;
  const scenes = clip.scenes.map((s) => ({ secs: 2.6, ...s, src: 'data:image/png;base64,' + readFileSync(here + 'screens/' + s.img).toString('base64') }));
  const page = await browser.newPage({ viewport: { width: W, height: H } });
  await page.setContent(`<!doctype html><style>
    *{box-sizing:border-box;margin:0}body{width:${W}px;height:${H}px;overflow:hidden;background:${clip.bg || '#f6f8fa'};font-family:system-ui}
    #view{position:absolute;inset:0 0 ${BAR}px;overflow:hidden}#cam{position:absolute;transform-origin:0 0}
    #cam img{display:block}#extra{position:absolute;inset:0}
    #ring{position:absolute;border:4px solid #E9841B;border-radius:12px;box-shadow:0 0 0 5px #E9841B33}
    #cur{position:absolute;width:44px;height:44px;left:0;top:0;filter:drop-shadow(0 2px 3px #0006)}
    #bar{position:absolute;inset:auto 0 0;height:${BAR}px;background:#17181c;color:#fff;display:flex;align-items:center;gap:14px;padding:0 20px;font-size:21px;font-weight:500}
    #bar i{flex:none;width:32px;height:32px;border-radius:50%;background:#E9841B;color:#17181c;font:700 18px/32px system-ui;text-align:center}
    #bar b{font-weight:700}</style>
    <div id=view><div id=cam><img><div id=extra></div></div><div id=ring></div>
    <svg id=cur viewBox="0 0 24 24"><path d="M4 2l15.5 11.2-7 .9 4.2 7.1-3 1.7-4-7.2L4 20.300z" fill="#111" stroke="#fff" stroke-width="1.5" stroke-linejoin="round"/></svg></div>
    <div id=bar><i></i><span></span></div>`);
  await page.evaluate(async ({ scenes, W, VH }) => {
    const $ = (q) => document.querySelector(q);
    for (const s of scenes) { const im = new Image(); im.src = s.src; await im.decode(); s.w = im.naturalWidth / 2; s.h = im.naturalHeight / 2; }
    const ease = (x) => { x = Math.max(0, Math.min(1, x)); return x * x * (3 - 2 * x); };
    const mix = (a, b, t) => a + (b - a) * t;
    let shown = -1;
    window.draw = (n, t) => {
      const s = scenes[n];
      if (shown !== n) {
        shown = n;
        $('#cam img').src = s.src; $('#cam img').style.width = s.w + 'px';
        $('#extra').innerHTML = s.extra || '';
        $('#bar i').textContent = s.step; $('#bar span').innerHTML = s.caption;
      }
      // from/to are [centre x, centre y, zoom] in screenshot points
      const c0 = s.from, c1 = s.to || s.from, k = ease((t - 0.35) / 0.8);
      const z = mix(c0[2], c1[2], k);
      const tx = W / 2 - mix(c0[0], c1[0], k) * z, ty = VH / 2 - mix(c0[1], c1[1], k) * z;
      $('#cam').style.transform = `translate(${tx}px,${ty}px) scale(${z})`;
      const T = s.target;
      $('#ring').style.display = $('#cur').style.display = T ? '' : 'none';
      for (const el of document.querySelectorAll('[data-at]')) el.style.visibility = t >= +el.dataset.at ? '' : 'hidden';
      if (!T) return;
      const [x, y, w, h] = T, pad = 6;
      const r = $('#ring').style;
      r.left = tx + x * z - pad + 'px'; r.top = ty + y * z - pad + 'px'; r.width = w * z + pad * 2 + 'px'; r.height = h * z + pad * 2 + 'px';
      r.opacity = ease((t - 0.9) / 0.3);
      const m = ease((t - 0.5) / 0.8), px = tx + (x + w * (s.aim ?? 0.5)) * z, py = ty + (y + h * 0.55) * z;
      const press = s.click === false ? 1 : 1 - 0.22 * Math.max(0, 1 - Math.abs(t - (s.secs - 0.55)) / 0.16);
      const fx = n ? W * 0.62 : W * 0.8, fy = VH * 0.9;
      $('#cur').style.transform = `translate(${mix(fx, px, m) - 7}px,${mix(fy, py, m) - 4}px) scale(${press})`;
    };
    await document.fonts.ready;
  }, { scenes, W, VH: H - BAR });

  const dir = `/tmp/ll/frames-${name}`;
  rmSync(dir, { recursive: true, force: true }); mkdirSync(dir, { recursive: true });
  let f = 0;
  for (let n = 0; n < scenes.length; n++) for (let i = 0; i < scenes[n].secs * FPS; i++) {
    await page.evaluate(([n, t]) => draw(n, t), [n, i / FPS]);
    await page.screenshot({ path: `${dir}/${String(f++).padStart(4, '0')}.png` });
  }
  await page.close();
  const out = here + `../guide/${name}.gif`;
  execFileSync(ffmpeg, ['-y', '-loglevel', 'error', '-framerate', FPS, '-i', `${dir}/%04d.png`, '-vf',
    'split[a][b];[a]palettegen=max_colors=128:stats_mode=diff[p];[b][p]paletteuse=dither=none:diff_mode=rectangle', out]);
  console.log(name, (f / FPS).toFixed(1) + 's', Math.round(statSync(out).size / 1024) + ' KB');
}
await browser.close();
