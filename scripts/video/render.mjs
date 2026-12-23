#!/usr/bin/env node
// Renders the explainer video from narration.json, film.html and the recordings voice.mjs left in BUILD_DIR.
//
// node scripts/video/render.mjs BUILD_DIR [OUTPUT_DIR]        the video, its captions, poster and thumbnail
//                                                             (OUTPUT_DIR defaults to site/assets/video)
// node scripts/video/render.mjs BUILD_DIR --still SECONDS...  only PNG frames at those times, into BUILD_DIR
//
// Offline. Needs Node 22 or later, ffmpeg, and Chrome or Chromium (CHROME overrides the path). It counts the skills,
// agents and hook scripts in plugin/ and stops when the narration says another number.
import { spawn, spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const FPS = 30;
const LEAD = 0.5; // silence before a scene's narration
const TAIL = 0.8; // and after it
const WORKERS = 4;
const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../..');

const die = (message) => {
  console.error(`video: ${message}`);
  process.exit(1);
};
const run = (cmd, args) => {
  const p = spawnSync(cmd, args, { encoding: 'utf8', maxBuffer: 1 << 26 });
  if (p.status !== 0) throw new Error(`${cmd} failed: ${p.error?.message ?? p.stderr.slice(-600)}`);
  return p.stdout;
};

const [build, ...rest] = process.argv.slice(2);
if (!build) {
  console.error('usage: node scripts/video/render.mjs BUILD_DIR [OUTPUT_DIR | --still SECONDS...]');
  process.exit(2);
}
const stills = rest[0] === '--still' ? rest.slice(1).map(Number) : null;
const out = path.resolve(stills ? build : (rest[0] ?? path.join(root, 'site/assets/video')));
mkdirSync(out, { recursive: true });

const counts = {
  skills: readdirSync(path.join(root, 'plugin/skills')).filter((d) => existsSync(path.join(root, 'plugin/skills', d, 'SKILL.md'))).length,
  agents: readdirSync(path.join(root, 'plugin/agents')).filter((f) => f.endsWith('.md')).length,
  hooks: new Set(readFileSync(path.join(root, 'plugin/hooks/hooks.json'), 'utf8').match(/[\w-]+\.py/g)).size,
};

// The timeline: each scene lasts its recording plus LEAD and TAIL; a {mark} is the start time of the character after it.
const scenes = JSON.parse(readFileSync(path.join(here, 'narration.json'), 'utf8'));
const ONES = ' one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen'.split(' ');
const word = (n) => (n < 20 ? ONES[n] : ' - twenty thirty forty fifty sixty seventy eighty ninety'.split(' ')[Math.floor(n / 10)] + (n % 10 ? `-${ONES[n % 10]}` : ''));
const spoken = scenes.map((s) => s.text.replace(/\{\w+\}/g, '')).join(' ').toLowerCase();
for (const [pattern, n] of [['skills', counts.skills], ['agents', counts.agents], ['small hooks', counts.hooks]]) {
  if (!spoken.includes(`${word(n)} ${pattern}`)) die(`narration.json does not say "${word(n)} ${pattern}", the count in plugin/`);
}
const timeline = [];
const cues = [];
let clock = 0;
for (const { id, text } of scenes) {
  const file = path.join(build, `${id}.json`);
  if (!existsSync(file)) die(`${file} is missing; run voice.mjs first`);
  const voice = JSON.parse(readFileSync(file, 'utf8'));
  const plain = text.replace(/\{\w+\}/g, '');
  if (voice.text !== plain) die(`${id}: the recording is of another text; run voice.mjs again`);
  const seconds = Number(run('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', path.join(build, `${id}.mp3`)]));
  const from = clock + LEAD;
  const beats = {};
  let cut = 0;
  for (const m of text.matchAll(/\{(\w+)\}/g)) {
    beats[m[1]] = from + voice.start[m.index - cut];
    cut += m[0].length;
  }
  // Whole frames, so the picture and the sound of a scene start together however many scenes came before.
  const length = Math.ceil((seconds + LEAD + TAIL) * FPS) / FPS;
  timeline.push({ id, start: clock, length, beats });
  // A caption is a sentence, cut at a comma or a space when it is over 84 characters.
  let at = 0;
  for (const sentence of plain.match(/[^.?!:]+[.?!:]+(?:\s|$)|\S.*$/g)) {
    for (const part of split(sentence.trimEnd())) {
      const begin = plain.indexOf(part, at);
      at = begin + part.length;
      cues.push([from + voice.start[begin], from + voice.end[at - 1], part]);
    }
  }
  clock += length;
}
function split(s) {
  if (s.length <= 84) return [s];
  const half = s.length / 2;
  const near = (re) => [...s.matchAll(re)].map((m) => m.index + m[0].length).filter((i) => i > 20 && i < s.length - 20)
    .sort((a, b) => Math.abs(a - half) - Math.abs(b - half))[0];
  const i = near(/, /g) ?? near(/ /g);
  return [...split(s.slice(0, i).trimEnd()), ...split(s.slice(i))];
}

const chrome = [process.env.CHROME, '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', '/Applications/Chromium.app/Contents/MacOS/Chromium',
  '/usr/bin/chromium', '/usr/bin/google-chrome'].find((c) => c && existsSync(c)) ?? die('no Chrome or Chromium found; set CHROME');
const browsers = [];
// A browser of its own per worker: Chrome does not draw a tab in the background, so its screenshot would never come.
async function browse() {
  const profile = mkdtempSync(path.join(os.tmpdir(), 'dos-video-'));
  const browser = spawn(chrome, ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profile}`, '--no-first-run', '--hide-scrollbars',
    '--allow-file-access-from-files', '--force-color-profile=srgb', 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
  browsers.push([browser, profile]);
  const endpoint = await new Promise((ok, no) => {
    let log = '';
    browser.stderr.on('data', (d) => {
      log += d;
      const m = log.match(/ws:\/\/([\d.:]+)\//);
      if (m) ok(`http://${m[1]}`);
    });
    browser.once('exit', () => no(new Error(`Chrome ended: ${log.slice(-400)}`)));
  });
  return tab(endpoint);
}
// Each step is bounded: Chrome can ignore SIGTERM, and its helpers can still write to the profile after it ends.
const stop = () => Promise.all(browsers.map(async ([browser, profile]) => {
  if (browser.exitCode === null && browser.signalCode === null) {
    const ended = new Promise((ok) => browser.once('exit', ok));
    browser.kill();
    const hard = setTimeout(() => browser.kill('SIGKILL'), 3000);
    await ended;
    clearTimeout(hard);
  }
  for (let i = 0; i < 10; i++) {
    try {
      await rm(profile, { recursive: true, force: true });
      return;
    } catch {
      await new Promise((ok) => setTimeout(ok, 300));
    }
  }
  console.error(`video: could not delete ${profile}`);
}));

// One tab: the few DevTools calls the render needs.
async function tab(endpoint) {
  const { webSocketDebuggerUrl } = await (await fetch(`${endpoint}/json/new?about:blank`, { method: 'PUT' })).json();
  const ws = new WebSocket(webSocketDebuggerUrl);
  await new Promise((ok, no) => { ws.onopen = ok; ws.onerror = no; });
  const waiting = new Map();
  let id = 0, loaded;
  ws.onmessage = ({ data }) => {
    const m = JSON.parse(data);
    if (m.method === 'Page.loadEventFired') loaded?.();
    if (!waiting.has(m.id)) return;
    const [ok, no] = waiting.get(m.id);
    waiting.delete(m.id);
    if (m.error) no(new Error(m.error.message)); else ok(m.result);
  };
  const send = (method, params = {}) => new Promise((ok, no) => {
    const late = setTimeout(() => no(new Error(`Chrome did not answer ${method} within 30 s`)), 30000);
    const end = (f) => (v) => { clearTimeout(late); f(v); };
    waiting.set(++id, [end(ok), end(no)]);
    ws.send(JSON.stringify({ id, method, params }));
  });
  const evaluate = async (expression) => {
    const r = await send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true });
    if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description ?? r.exceptionDetails.text);
    return r.result.value;
  };
  await send('Page.enable');
  await send('Emulation.setDeviceMetricsOverride', { width: 1920, height: 1080, deviceScaleFactor: 1, mobile: false });
  const load = new Promise((ok) => { loaded = ok; });
  await send('Page.navigate', { url: new URL('film.html', import.meta.url).href });
  await load;
  const ids = await evaluate(`setup(${JSON.stringify(timeline)}, ${JSON.stringify(counts)})`);
  if (ids.join() !== timeline.map((s) => s.id).join()) throw new Error('film.html and narration.json list different scenes');
  return {
    seek: (t) => evaluate(`seek(${t})`),
    shot: async (format) => Buffer.from((await send('Page.captureScreenshot', { format, ...(format === 'jpeg' ? { quality: 95 } : {}) })).data, 'base64'),
  };
}

try {
  if (stills) {
    const page = await browse();
    for (const t of stills) {
      await page.seek(t);
      writeFileSync(path.join(out, `still-${t}.png`), await page.shot('png'));
    }
  } else {
    const total = Math.round(clock * FPS);
    const frames = new Array(total);
    await Promise.all(Array.from({ length: WORKERS }, async (_, w) => {
      const page = await browse();
      let last, picture;
      for (let f = Math.floor((total * w) / WORKERS); f < Math.floor((total * (w + 1)) / WORKERS); f++) {
        const key = await page.seek(f / FPS);
        if (key !== last) picture = await page.shot('jpeg');
        last = key;
        frames[f] = picture;
      }
    }));
    const inputs = timeline.flatMap(({ id }) => ['-i', path.join(build, `${id}.mp3`)]);
    const delayed = timeline.map(({ start }, i) => `[${i + 1}:a]aresample=48000,adelay=${Math.round((start + LEAD) * 1000)}:all=1[a${i}]`);
    const mix = `${delayed.join(';')};${timeline.map((_, i) => `[a${i}]`).join('')}amix=inputs=${timeline.length}:normalize=0,loudnorm=I=-16:TP=-1.5:LRA=11,apad[a]`;
    const ff = spawn('ffmpeg', ['-v', 'error', '-y', '-f', 'image2pipe', '-framerate', String(FPS), '-c:v', 'mjpeg', '-i', '-', ...inputs,
      '-filter_complex', mix, '-map', '0:v', '-map', '[a]', '-t', String(clock), '-vf', 'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p',
      '-c:v', 'libx264', '-preset', 'medium', '-tune', 'animation', '-crf', '21', '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709',
      '-c:a', 'aac', '-b:a', '96k', '-ar', '48000', '-movflags', '+faststart', path.join(out, 'developer-os-explainer.mp4')], { stdio: ['pipe', 'inherit', 'inherit'] });
    const done = new Promise((ok, no) => ff.once('exit', (code) => (code === 0 ? ok() : no(new Error(`ffmpeg exited ${code}`)))));
    for (const f of frames) if (!ff.stdin.write(f)) await new Promise((ok) => ff.stdin.once('drain', ok));
    ff.stdin.end();
    await done;

    const stamp = (t) => new Date(Math.round(t * 1000)).toISOString().slice(11, 23);
    writeFileSync(path.join(out, 'explainer.en.vtt'),
      `WEBVTT\n${cues.map(([a, b, text], i) => `\n${i + 1}\n${stamp(a)} --> ${stamp(b)}\n${text}\n`).join('')}`);

    // The poster is the finished title; the README thumbnail adds a play button.
    const first = path.join(build, 'title.jpg');
    writeFileSync(first, frames[Math.floor((timeline[0].length - 0.5) * FPS)]);
    run('ffmpeg', ['-v', 'error', '-y', '-i', first, '-vf', 'scale=1280:-2', '-q:v', '3', path.join(out, 'explainer-poster.jpg')]);
    const disc = "if(lte(hypot(X-W/2,Y-H/2),W/2-1),%,0)";
    run('ffmpeg', ['-v', 'error', '-y', '-i', first, '-f', 'lavfi', '-i', 'color=0x8fb3ff:s=150x150,format=rgba', '-filter_complex',
      `[1]geq=r=if(between(X\\,56\\,108)*lte(abs(Y-75)\\,(108-X)*0.62)\\,11\\,143):g=if(between(X\\,56\\,108)*lte(abs(Y-75)\\,(108-X)*0.62)\\,18\\,179):b=if(between(X\\,56\\,108)*lte(abs(Y-75)\\,(108-X)*0.62)\\,32\\,255):a=${disc.replace('%', '255').replaceAll(',', '\\,')}[p];[0]scale=1280:-2[v];[v][p]overlay=W-w-70:H-h-90`,
      '-frames:v', '1', '-q:v', '3', path.join(out, 'explainer-thumb.jpg')]);
    console.log(`${out}: ${clock.toFixed(1)} s, ${new Set(frames).size} pictures for ${total} frames, ${cues.length} captions`);
  }
  await stop();
  process.exit(0); // an open DevTools socket would keep Node running
} catch (e) {
  await stop();
  die(e.message);
}
