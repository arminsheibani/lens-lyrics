'use strict';

const RELAY = 'https://ntfy.sh';
const LYRICS = 'https://lrclib.net/api';
const SIZES = [36, 46, 56, 68];
const GAP = 5;            // an instrumental break longer than this shows the dots
const STALE_AFTER = 8;    // seconds past the end of a song before we stop trusting it

const $ = (id) => document.getElementById(id);
const store = {
  get(k) { try { return localStorage.getItem('ll.' + k); } catch { return null; } },
  set(k, v) { try { localStorage.setItem('ll.' + k, v); } catch { /* storage may be unavailable */ } },
};

// ---------- lyrics ----------

function parseLrc(lrc) {
  const lines = [];
  for (const row of lrc.split('\n')) {
    const stamps = [...row.matchAll(/\[(\d+):(\d+(?:[.:]\d+)?)\]/g)];
    if (!stamps.length) continue;
    const text = row.replace(/\[[^\]]*\]/g, '').replace(/<\d+:[\d.]+>/g, '').trim();
    for (const s of stamps) lines.push({ at: +s[1] * 60 + parseFloat(s[2].replace(':', '.')), text });
  }
  return lines.sort((a, b) => a.at - b.at);
}

// Blank lines mark breaks. Keep the long ones as dots and drop the rest.
function withBreaks(lines, duration) {
  const out = [];
  if (lines.length && lines[0].at > 1) lines = [{ at: 0, text: '' }, ...lines];
  lines.forEach((line, i) => {
    const end = lines[i + 1]?.at ?? duration;
    if (line.text) out.push(line);
    else if (i + 1 < lines.length && end - line.at > GAP) out.push({ at: line.at, end, dots: true });
  });
  return out;
}

const plain = (s) => s.normalize('NFKD').replace(/\p{M}/gu, '').toLowerCase().replace(/[^\p{L}\p{N}]+/gu, ' ').trim();
const bareTitle = (s) => s
  .replace(/\s+[-–]\s+.*\b(remaster(ed)?|version|edit|mix|mono|stereo|live|single|bonus)\b.*$/i, '')
  .replace(/\s*[([](feat|ft|with|from|remaster)[^)\]]*[)\]]/gi, '')
  .trim() || s;

async function ask(path, params) {
  const res = await fetch(`${LYRICS}/${path}?${new URLSearchParams(params)}`, {
    headers: { 'Lrclib-Client': 'Lens Lyrics v1.1 (https://github.com/arminsheibani/lens-lyrics)' },
    signal: AbortSignal.timeout?.(12000),
  });
  if (res.status === 404) return null;
  if (!res.ok) throw new Error('lyrics ' + res.status);
  return res.json();
}

const cache = new Map();
async function findLyrics(song) {
  if (cache.has(song.id)) return cache.get(song.id);
  let hit = await ask('get', { track_name: song.t, artist_name: song.a, album_name: song.al || '', duration: Math.round(song.d) });
  if (!hit?.syncedLyrics && !hit?.instrumental) {
    const title = bareTitle(song.t);
    const found = await ask('search', { track_name: title, artist_name: song.a.split(',')[0] }) || [];
    // Another recording's timings would drift, so length and title must both agree.
    hit = found
      .filter((r) => r.syncedLyrics && Math.abs(r.duration - song.d) <= 3 && plain(bareTitle(r.trackName)) === plain(title))
      .sort((a, b) => Math.abs(a.duration - song.d) - Math.abs(b.duration - song.d))[0] || hit;
  }
  const result = hit?.instrumental ? { instrumental: true }
    : { lines: hit?.syncedLyrics ? withBreaks(parseLrc(hit.syncedLyrics), song.d) : [] };
  if (cache.size > 30) cache.delete(cache.keys().next().value);
  cache.set(song.id, result);
  return result;
}

// ---------- display ----------

let state = null;       // last update from the Mac
let lines = null;       // lines on screen, or null when a message card is showing
let current = -1;
let timer = 0;
let nudge = parseFloat(store.get('nudge')) || 0;
let size = Math.min(SIZES.length - 1, Math.max(0, parseInt(store.get('size') ?? '1', 10) || 0));
let skew = 0;           // only used if this device's clock is behind the Mac's

const position = () => state.pos + (state.playing ? (Date.now() + skew - state.at) / 1000 : 0) + nudge;

function card(title, detail = '', pairing = false) {
  lines = null;
  clearTimeout(timer);
  $('lyrics').hidden = true;
  $('card').hidden = false;
  $('title').textContent = title;
  $('detail').textContent = detail;
  $('pair').hidden = !pairing;
}

const idle = () => card('Play a song on Spotify', 'The words will appear here.');

function show(newLines) {
  lines = newLines;
  current = -2;
  $('card').hidden = true;
  $('lyrics').hidden = false;
  $('track').replaceChildren(...lines.map((line) => {
    const p = document.createElement('p');
    p.dir = 'auto';                             // Persian, Arabic and Hebrew sit on the right
    if (line.dots) {
      p.className = 'dots';
      p.append(...[0, 1, 2].map(() => Object.assign(document.createElement('i'), { textContent: '●' })));
    } else p.textContent = line.text;
    return p;
  }));
  // Start on the right line instead of scrolling through the song to reach it.
  $('track').style.transition = 'none';
  tick();
  void $('track').offsetHeight;
  $('track').style.transition = '';
}

function place() {
  const p = $('track').children[Math.max(0, current)];
  if (p) $('track').style.transform = `translateY(${Math.round(innerHeight * 0.36 - p.offsetTop)}px)`;
}

function tick() {
  clearTimeout(timer);
  if (!lines || !state) return;
  const now = position();
  if (state.playing && now - nudge > state.d + STALE_AFTER) return idle();
  document.body.classList.toggle('paused', !state.playing);

  let i = lines.length - 1;
  while (i >= 0 && lines[i].at > now) i--;
  if (i !== current) {
    current = i;
    [...$('track').children].forEach((p, n) => {
      p.classList.toggle('on', n === i);
      p.classList.toggle('next', n === i + 1);
    });
    place();
  }
  const line = lines[i];
  if (line?.dots) {
    const done = (now - line.at) / (line.end - line.at);
    [...$('track').children[i].children].forEach((dot, n) => dot.classList.toggle('lit', done >= n / 3));
  }
  if (state.playing) {
    const next = lines[i + 1] ? (lines[i + 1].at - now) * 1000 : 1000;
    timer = setTimeout(tick, Math.min(500, Math.max(16, next)));
  }
}

async function update(next) {
  if (state && next.at < state.at) return;      // an older update arrived late
  const sameSong = state && state.id === next.id && lines;
  state = next;
  if (state.at > Date.now() + skew + 500) skew = state.at - Date.now();
  if (!state.id || state.id.startsWith('spotify:ad')) return idle();
  if (/^spotify:(episode|show|chapter)/.test(state.id)) return card('No lyrics', 'This is a podcast or audiobook.');
  if (state.playing && position() > state.d + STALE_AFTER) return idle();
  if (sameSong) return tick();

  const { id } = state;
  card(state.t, state.a);
  for (let attempt = 0; attempt < 3; attempt++) {
    try {
      const found = await findLyrics(state);
      if (state.id !== id) return;
      if (found.instrumental) return card(state.t, 'Instrumental. No words in this one.');
      if (!found.lines.length) return card(state.t, 'No timed lyrics found for this song.');
      return show(found.lines);
    } catch {
      await new Promise((r) => setTimeout(r, 1500 * (attempt + 1)));
      if (state.id !== id) return;
    }
  }
  card(state.t, 'Couldn’t load the lyrics. They’ll retry when you pause and play.');
}

let toastTimer = 0;
function toast(text) {
  $('toast').textContent = text;
  $('toast').classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => $('toast').classList.remove('show'), 1600);
}

addEventListener('keydown', (e) => {
  if (!lines) return;                           // leave normal navigation alone on other screens
  if (e.key === 'ArrowLeft' || e.key === 'ArrowRight') {
    nudge = Math.round((nudge + (e.key === 'ArrowRight' ? 0.25 : -0.25)) * 100) / 100;
    store.set('nudge', nudge);
    toast(nudge ? `Lyrics ${Math.abs(nudge)}s ${nudge > 0 ? 'earlier' : 'later'}` : 'Normal timing');
    tick();
  } else if (e.key === 'ArrowUp' || e.key === 'ArrowDown') {
    size = Math.min(SIZES.length - 1, Math.max(0, size + (e.key === 'ArrowUp' ? 1 : -1)));
    store.set('size', size);
    resize();
    toast(['Small', 'Medium', 'Large', 'Extra large'][size] + ' text');
  } else return;
  e.preventDefault();
});

function resize() {
  document.documentElement.style.setProperty('--size', SIZES[size] + 'px');
  if (lines) place();
}
addEventListener('resize', resize);

// ---------- link to the Mac ----------

const cleanCode = (s) => (s || '').toLowerCase().replace(/[^a-z0-9]/g, '');
const digest = async (s) => new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s)));

async function listen(code) {
  const topic = 'll' + [...await digest('lens-lyrics/topic/' + code)].slice(0, 20).map((b) => b.toString(16).padStart(2, '0')).join('');
  const key = await crypto.subtle.importKey('raw', await digest('lens-lyrics/key/' + code), 'AES-GCM', false, ['decrypt']);
  let source, lastHeard = 0, everOpened = false;

  const connect = () => {
    source?.close();
    lastHeard = Date.now();
    source = new EventSource(`${RELAY}/${topic}/sse?since=latest`);
    const heard = () => { lastHeard = Date.now(); };
    source.addEventListener('open', () => { heard(); everOpened = true; });
    source.addEventListener('keepalive', heard);
    source.onmessage = async (e) => {
      heard();
      try {
        const raw = Uint8Array.from(atob(JSON.parse(e.data).message), (c) => c.charCodeAt(0));
        const open = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: raw.slice(0, 12) }, key, raw.slice(12));
        update(JSON.parse(new TextDecoder().decode(open)));
      } catch { /* not a message from our Mac */ }
    };
  };

  connect();
  // The relay sends a keepalive about every 45 seconds. Silence means the link dropped.
  setInterval(() => {
    const quiet = Date.now() - lastHeard;
    if (quiet > 110000 || (source.readyState === EventSource.CLOSED && quiet > 5000)) connect();
    if (!everOpened && !state) card('Connecting…', 'Check that the glasses are online.');
  }, 5000);
  document.addEventListener('visibilitychange', () => { if (!document.hidden) { connect(); tick(); } });
}

async function stayAwake() {
  try { if (!document.hidden) await navigator.wakeLock?.request('screen'); } catch { /* not supported everywhere */ }
}

// Original words, written for the demo.
const DEMO = `[00:05.50]This is a test of the words in the light
[00:09.00]Floating in front of the street and the sky
[00:12.50]One line is bright
[00:14.50]And the next one is waiting behind
[00:18.00]Swipe to the side if the timing is wrong
[00:21.50]Swipe up or down till the size is just right
[00:25.00]
[00:32.00]Then play something good and we'll follow along`;

function demo() {
  const start = () => {
    state = { id: 'demo', at: Date.now(), pos: 0, playing: true, d: 38 };
    show(withBreaks(parseLrc(DEMO), 38));
  };
  start();
  setInterval(start, 38000);
}

function boot() {
  resize();
  stayAwake();
  document.addEventListener('visibilitychange', stayAwake);
  if (new URLSearchParams(location.search).has('demo')) return demo();

  const code = cleanCode(location.hash) || store.get('code');
  if (code?.length === 16) {
    store.set('code', code);
    idle();
    listen(code);
    return;
  }
  card('Link to your Mac', 'Open Lens Lyrics on your Mac and choose Link Glasses.', true);
  const tryCode = (e) => {
    e?.preventDefault();
    const typed = cleanCode($('code').value);
    if (typed.length === 16) { location.hash = typed; location.reload(); }
    else if (typed) $('detail').textContent = 'That code should have 16 letters and numbers.';
  };
  $('pair').addEventListener('submit', tryCode);
  $('code').addEventListener('change', tryCode);
}

boot();
