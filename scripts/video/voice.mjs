#!/usr/bin/env node
// Records the narration of the explainer video with ElevenLabs, one file per scene of narration.json.
//
// node scripts/video/voice.mjs BUILD_DIR                 lists the scenes to record and their characters; sends nothing
// node scripts/video/voice.mjs BUILD_DIR --apply BUDGET  records them; refuses when they exceed BUDGET characters
//
// Paid and online, so run it by hand only. The key is read from ~/.config/elevenlabs/api_key and never printed. A scene
// whose text and voice did not change since its last recording in BUILD_DIR is kept. Each scene gives <id>.mp3 and
// <id>.json, the start and end time of every character, which render.mjs turns into captions and animation cues.
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const VOICE = {
  id: 'nPczCjzI2devNBz1zQrb', // Brian, a stock ElevenLabs voice
  model_id: 'eleven_v4',
  language_code: 'en',
  voice_settings: { stability: 0.5, similarity_boost: 0.8, style: 0.15, use_speaker_boost: true, speed: 1 },
};

const [build, apply, budget] = process.argv.slice(2);
if (!build || (apply && (apply !== '--apply' || !/^\d+$/.test(budget ?? '')))) {
  console.error('usage: node scripts/video/voice.mjs BUILD_DIR [--apply BUDGET]');
  process.exit(2);
}
mkdirSync(build, { recursive: true });

const scenes = JSON.parse(readFileSync(new URL('narration.json', import.meta.url), 'utf8'));
const jobs = scenes
  .map(({ id, text }) => ({ id, text: text.replace(/\{\w+\}/g, '') }))
  .filter(({ id, text }) => {
    const file = path.join(build, `${id}.json`);
    if (!existsSync(file) || !existsSync(path.join(build, `${id}.mp3`))) return true;
    const old = JSON.parse(readFileSync(file, 'utf8'));
    return old.text !== text || JSON.stringify(old.voice) !== JSON.stringify(VOICE);
  });
const total = jobs.reduce((n, j) => n + j.text.length, 0);
for (const j of jobs) console.log(`${j.id}: ${j.text.length} characters`);
console.log(`${jobs.length} scene(s) to record, ${total} characters`);
if (!apply || !jobs.length) process.exit(0);
if (total > Number(budget)) {
  console.error(`voice: ${total} characters exceed the budget of ${budget}`);
  process.exit(1);
}

const key = readFileSync(path.join(os.homedir(), '.config/elevenlabs/api_key'), 'utf8').trim();
// fetch would quote a value it refuses as a header in its error.
if (!/^[\x21-\x7e]+$/.test(key)) {
  console.error('voice: ~/.config/elevenlabs/api_key does not hold one key on one line');
  process.exit(1);
}
for (const { id, text } of jobs) {
  const { id: voiceId, ...settings } = VOICE;
  const res = await fetch(
    `https://api.elevenlabs.io/v1/text-to-speech/${voiceId}/with-timestamps?output_format=mp3_44100_128`,
    {
      method: 'POST',
      headers: { 'xi-api-key': key, 'content-type': 'application/json' },
      body: JSON.stringify({ text, ...settings }),
      signal: AbortSignal.timeout(120000),
    }
  );
  if (!res.ok) {
    console.error(`voice: ${id}: ElevenLabs ${res.status}: ${(await res.text()).slice(0, 300)}`);
    process.exit(1);
  }
  const { audio_base64: audio, alignment } = await res.json();
  if (!audio || alignment?.characters?.join('') !== text) {
    console.error(`voice: ${id}: the answer has no audio, or its timings do not match the text`);
    process.exit(1);
  }
  writeFileSync(path.join(build, `${id}.mp3`), Buffer.from(audio, 'base64'));
  writeFileSync(
    path.join(build, `${id}.json`),
    JSON.stringify({
      text,
      voice: VOICE,
      start: alignment.character_start_times_seconds,
      end: alignment.character_end_times_seconds,
    })
  );
  console.log(`recorded ${id}`);
}
