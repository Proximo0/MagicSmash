#!/usr/bin/env node
// HORDE & HEARTH monster-attack and feel sounds, made with the bfxr2 synth (MIT, https://github.com/increpare/bfxr2)
// through bfxr2-mcp's Node wrapper (MIT, https://github.com/avi892nash/bfxr2-mcp). Both are pinned and installed by
// tools/ai/install_ai_tools.sh into ~/.local/share/claude-tools/bfxr2-mcp (docs/ai_tools.md); neither is in the repo.
// The sounds are generated, so they are ours: realm/client/audio/sfx/SOURCES.md lists them.
//
// REGENERATE
//     node tools/sfx/bfxr_sfx.mjs              # writes realm/client/audio/sfx/<name>.wav (16-bit mono 44.1 kHz)
//     node tools/sfx/bfxr_sfx.mjs --list       # the file names
//     node tools/sfx/bfxr_sfx.mjs bx_crit_1    # only these
//     node tools/sfx/bfxr_sfx.mjs --out=DIR
//     BFXR2_MCP_DIR=/path/to/bfxr2-mcp node tools/sfx/bfxr_sfx.mjs
// Each file seeds bfxr's noise (Math.random) from its name, so the same pins give the same bytes.
//
// Tone (Curtis, Dec 2026): dark and organic to sit under the medieval music, less mechanical, fewer bells. So every
// sound is bfxr layers (a body and a noise part) run through a low-pass, a soft saturation and a short stone-room
// reverb. bfxr's pitch is about 3528 * f^2 Hz (f = frequency_start) and an envelope stage lasts about 2.27 * p^2 s.
import fs from 'fs';
import path from 'path';
import os from 'os';
import { fileURLToPath, pathToFileURL } from 'url';

const SR = 44100;
const HERE = path.dirname(fileURLToPath(import.meta.url));
const BFXR_DIR = process.env.BFXR2_MCP_DIR || path.join(os.homedir(), '.local/share/claude-tools/bfxr2-mcp');
const WAVE = { square: 0, saw: 1, sin: 2, white: 3, triangle: 4, rasp: 5, whistle: 7, breaker: 8, bitnoise: 9, fm: 10 };

// A layer: bfxr params (waveType by name), `at` its start (s), `gain`, and `vary`: params moved per variant
// (variant v adds vary[k] * v). A sound: its layers, `n` variants (files <name>_1 .. _n, or <name> when 1), `lp` and
// `hp` (Hz, after the mix), `drive` (soft saturation), `room` (reverb wet) and `peak`.
const SOUNDS = {
	// Enemy archers: a low bowstring thrum with a breath of air leaving it.
	bx_arrow_loose: { n: 3, lp: 3200, hp: 90, drive: 1.6, room: 0.12, peak: 0.8, layers: [
		{ p: { waveType: 'triangle', frequency_start: 0.2, frequency_slide: -0.18, sustainTime: 0.04, decayTime: 0.2,
			sustainPunch: 0.4, vibratoDepth: 0.25, vibratoSpeed: 0.7 }, gain: 0.9, vary: { frequency_start: 0.012 } },
		{ p: { waveType: 'white', frequency_start: 0.55, frequency_slide: -0.22, sustainTime: 0.02, decayTime: 0.22,
			lpFilterCutoff: 0.42, lpFilterCutoffSweep: -0.15, hpFilterCutoff: 0.1 }, at: 0.01, gain: 0.55, vary: { lpFilterCutoff: 0.03 } },
	] },
	// An arrow striking: a dull wooden knock into earth or hide, no ring.
	bx_arrow_hit: { n: 3, lp: 2400, hp: 60, drive: 2.0, room: 0.1, peak: 0.8, layers: [
		{ p: { waveType: 'sin', frequency_start: 0.17, frequency_slide: -0.3, sustainTime: 0.0, decayTime: 0.14, sustainPunch: 0.6 },
			gain: 1.0, vary: { frequency_start: -0.01 } },
		{ p: { waveType: 'white', frequency_start: 0.35, sustainTime: 0.0, decayTime: 0.09, lpFilterCutoff: 0.35,
			lpFilterResonance: 0.4, hpFilterCutoff: 0.05 }, gain: 0.7, vary: { lpFilterCutoff: 0.04 } },
	] },
	// A thrown axe: a heavy blade turning over, whup-whup, falling away.
	bx_axe_throw: { n: 2, lp: 2600, hp: 80, drive: 1.4, room: 0.14, peak: 0.75, layers: [
		{ p: { waveType: 'white', frequency_start: 0.3, frequency_slide: -0.05, sustainTime: 0.3, decayTime: 0.25,
			attackTime: 0.05, lpFilterCutoff: 0.32, lpFilterResonance: 0.55, repeatSpeed: 0.62 }, gain: 1.0, vary: { repeatSpeed: 0.05 } },
		{ p: { waveType: 'triangle', frequency_start: 0.13, frequency_slide: -0.1, sustainTime: 0.25, decayTime: 0.25,
			repeatSpeed: 0.62, attackTime: 0.05 }, gain: 0.35, vary: { repeatSpeed: 0.05 } },
	] },
	// The axe biting into the ground or a shield: a chop with a short iron edge, damped.
	bx_axe_hit: { n: 2, lp: 3000, hp: 70, drive: 2.2, room: 0.16, peak: 0.85, layers: [
		{ p: { waveType: 'square', frequency_start: 0.14, frequency_slide: -0.35, sustainTime: 0.01, decayTime: 0.16,
			sustainPunch: 0.7, squareDuty: 0.35 }, gain: 0.8, vary: { frequency_start: 0.01 } },
		{ p: { waveType: 'white', frequency_start: 0.4, decayTime: 0.12, lpFilterCutoff: 0.5, lpFilterResonance: 0.3 }, gain: 0.8 },
		{ p: { waveType: 'breaker', frequency_start: 0.42, decayTime: 0.16, sustainTime: 0.0, lpFilterCutoff: 0.6 }, at: 0.005, gain: 0.18, vary: { frequency_start: 0.02 } },
	] },
	// A bomb lobbed underarm: a soft low heave of air.
	bx_bomb_toss: { n: 2, lp: 1800, hp: 60, drive: 1.2, room: 0.1, peak: 0.7, layers: [
		{ p: { waveType: 'white', frequency_start: 0.25, frequency_slide: 0.06, attackTime: 0.18, sustainTime: 0.05, decayTime: 0.2,
			lpFilterCutoff: 0.25, lpFilterCutoffSweep: 0.12 }, gain: 1.0, vary: { lpFilterCutoff: 0.03 } },
		{ p: { waveType: 'sin', frequency_start: 0.11, frequency_slide: 0.1, attackTime: 0.12, decayTime: 0.18 }, gain: 0.4 },
	] },
	// A fuse: a spitting, crackling hiss that wanders, not a tone.
	bx_bomb_fuse: { n: 2, lp: 3600, hp: 400, drive: 1.3, room: 0.08, peak: 0.6, layers: [
		{ p: { waveType: 'white', frequency_start: 0.7, sustainTime: 0.42, decayTime: 0.25, attackTime: 0.02,
			lpFilterCutoff: 0.5, hpFilterCutoff: 0.2, flangerOffset: 0.2, flangerSweep: -0.1 }, gain: 0.7, vary: { flangerOffset: 0.08 } },
		{ p: { waveType: 'bitnoise', frequency_start: 0.42, sustainTime: 0.42, decayTime: 0.2, lpFilterCutoff: 0.45,
			vibratoDepth: 0.5, vibratoSpeed: 0.55 }, gain: 0.35, vary: { frequency_start: 0.03 } },
	] },
	// The bomb going off: a deep rolling blast with dirt falling after it.
	bx_bomb_boom: { n: 2, lp: 2200, hp: 30, drive: 2.4, room: 0.26, peak: 0.92, layers: [
		{ p: { waveType: 'white', frequency_start: 0.17, frequency_slide: -0.08, sustainTime: 0.12, decayTime: 0.55,
			sustainPunch: 0.5, lpFilterCutoff: 0.4, lpFilterCutoffSweep: -0.2 }, gain: 1.0, vary: { frequency_start: -0.015 } },
		{ p: { waveType: 'sin', frequency_start: 0.12, frequency_slide: -0.2, sustainTime: 0.06, decayTime: 0.4, sustainPunch: 0.8 }, gain: 0.9 },
		{ p: { waveType: 'white', frequency_start: 0.5, attackTime: 0.1, sustainTime: 0.1, decayTime: 0.4,
			lpFilterCutoff: 0.3, hpFilterCutoff: 0.12 }, at: 0.12, gain: 0.3 },
	] },
	// A wisp called up: a breathy, hollow rise with a waver, like a voice in a well.
	bx_wisp_cast: { n: 2, lp: 2400, hp: 120, drive: 1.1, room: 0.3, peak: 0.65, layers: [
		{ p: { waveType: 'whistle', frequency_start: 0.3, frequency_slide: 0.12, attackTime: 0.25, sustainTime: 0.2, decayTime: 0.35,
			vibratoDepth: 0.35, vibratoSpeed: 0.4, lpFilterCutoff: 0.55 }, gain: 0.6, vary: { frequency_start: -0.02 } },
		{ p: { waveType: 'white', frequency_start: 0.4, attackTime: 0.3, sustainTime: 0.15, decayTime: 0.3,
			lpFilterCutoff: 0.28, lpFilterResonance: 0.7, lpFilterCutoffSweep: 0.1 }, gain: 0.7 },
	] },
	// A wisp in flight: a soft sigh that passes.
	bx_wisp_fly: { n: 2, lp: 2000, hp: 150, drive: 1.0, room: 0.24, peak: 0.55, layers: [
		{ p: { waveType: 'fm', frequency_start: 0.24, frequency_slide: -0.05, attackTime: 0.12, sustainTime: 0.1, decayTime: 0.3,
			vibratoDepth: 0.2, vibratoSpeed: 0.5, lpFilterCutoff: 0.45 }, gain: 0.45, vary: { frequency_start: 0.015 } },
		{ p: { waveType: 'white', frequency_start: 0.4, attackTime: 0.14, sustainTime: 0.08, decayTime: 0.28, lpFilterCutoff: 0.3,
			lpFilterResonance: 0.5 }, gain: 0.6 },
	] },
	// A line of ground fire catching: a whoomph that runs along, then crackle.
	bx_ground_fire: { n: 2, lp: 2800, hp: 50, drive: 1.8, room: 0.18, peak: 0.8, layers: [
		{ p: { waveType: 'white', frequency_start: 0.22, attackTime: 0.06, sustainTime: 0.25, decayTime: 0.4,
			lpFilterCutoff: 0.18, lpFilterCutoffSweep: 0.22, lpFilterResonance: 0.3 }, gain: 1.0, vary: { lpFilterCutoff: 0.02 } },
		{ p: { waveType: 'bitnoise', frequency_start: 0.3, sustainTime: 0.3, decayTime: 0.35, lpFilterCutoff: 0.5, hpFilterCutoff: 0.15,
			repeatSpeed: 0.75 }, at: 0.1, gain: 0.25, vary: { repeatSpeed: 0.04 } },
	] },
	// A wall of flame: a low roar, longer and thicker than the fire line.
	bx_flame_roar: { n: 2, lp: 2000, hp: 40, drive: 2.0, room: 0.22, peak: 0.82, layers: [
		{ p: { waveType: 'white', frequency_start: 0.16, attackTime: 0.12, sustainTime: 0.35, decayTime: 0.45,
			lpFilterCutoff: 0.24, lpFilterResonance: 0.5, vibratoDepth: 0.2, vibratoSpeed: 0.3 }, gain: 1.0, vary: { frequency_start: 0.01 } },
		{ p: { waveType: 'saw', frequency_start: 0.1, attackTime: 0.12, sustainTime: 0.3, decayTime: 0.4, lpFilterCutoff: 0.2,
			vibratoDepth: 0.3, vibratoSpeed: 0.45 }, gain: 0.3 },
	] },
	// Acid spat: a throaty hawk and a wet gob leaving the mouth.
	bx_acid_spit: { n: 2, lp: 2600, hp: 90, drive: 1.9, room: 0.1, peak: 0.75, layers: [
		{ p: { waveType: 'saw', frequency_start: 0.19, frequency_slide: 0.15, sustainTime: 0.05, decayTime: 0.13,
			vibratoDepth: 0.6, vibratoSpeed: 0.8, lpFilterCutoff: 0.4, lpFilterResonance: 0.6 }, gain: 0.55, vary: { frequency_start: 0.015 } },
		{ p: { waveType: 'white', frequency_start: 0.45, frequency_slide: -0.2, decayTime: 0.16, lpFilterCutoff: 0.38,
			lpFilterResonance: 0.75, lpFilterCutoffSweep: -0.2 }, at: 0.05, gain: 0.75 },
	] },
	// Acid landing: a wet slap and a hissing that eats in.
	bx_acid_land: { n: 2, lp: 3400, hp: 120, drive: 1.6, room: 0.12, peak: 0.72, layers: [
		{ p: { waveType: 'white', frequency_start: 0.3, decayTime: 0.1, sustainPunch: 0.5, lpFilterCutoff: 0.3, lpFilterResonance: 0.6 }, gain: 0.9 },
		{ p: { waveType: 'white', frequency_start: 0.8, attackTime: 0.04, sustainTime: 0.18, decayTime: 0.3, hpFilterCutoff: 0.35,
			lpFilterCutoff: 0.55, flangerOffset: 0.15, flangerSweep: 0.05 }, at: 0.04, gain: 0.4, vary: { flangerOffset: 0.06 } },
	] },
	// A bone wraith raising its shards (15 Dec 2026): dry bones clicking together as they rise, over a hollow breath.
	bx_shard_raise: { n: 2, lp: 3000, hp: 120, drive: 1.3, room: 0.26, peak: 0.65, layers: [
		{ p: { waveType: 'white', frequency_start: 0.35, attackTime: 0.25, sustainTime: 0.2, decayTime: 0.3,
			lpFilterCutoff: 0.26, lpFilterResonance: 0.6, lpFilterCutoffSweep: 0.08 }, gain: 0.55 },
		{ p: { waveType: 'breaker', frequency_start: 0.5, sustainTime: 0.35, decayTime: 0.2, attackTime: 0.1, repeatSpeed: 0.72,
			lpFilterCutoff: 0.62, hpFilterCutoff: 0.2 }, at: 0.05, gain: 0.3, vary: { repeatSpeed: 0.04, frequency_start: 0.03 } },
	] },
	// The shards flung: a whip of air and a brittle rattle going away.
	bx_shard_fling: { n: 2, lp: 3600, hp: 150, drive: 1.5, room: 0.12, peak: 0.72, layers: [
		{ p: { waveType: 'white', frequency_start: 0.6, frequency_slide: -0.25, sustainTime: 0.02, decayTime: 0.18,
			lpFilterCutoff: 0.5, lpFilterCutoffSweep: -0.2, hpFilterCutoff: 0.12 }, gain: 0.8, vary: { lpFilterCutoff: 0.04 } },
		{ p: { waveType: 'breaker', frequency_start: 0.46, frequency_slide: -0.1, decayTime: 0.16, repeatSpeed: 0.78,
			lpFilterCutoff: 0.6 }, at: 0.02, gain: 0.3, vary: { frequency_start: 0.03 } },
	] },
	// A plague doctor aiming: a thick bubbling gurgle gathering, rising slowly.
	bx_poison_aim: { n: 2, lp: 2200, hp: 80, drive: 1.4, room: 0.14, peak: 0.6, layers: [
		{ p: { waveType: 'sin', frequency_start: 0.16, frequency_slide: 0.06, attackTime: 0.2, sustainTime: 0.2, decayTime: 0.2,
			vibratoDepth: 0.7, vibratoSpeed: 0.62 }, gain: 0.6, vary: { frequency_start: 0.012 } },
		{ p: { waveType: 'white', frequency_start: 0.25, attackTime: 0.25, sustainTime: 0.15, decayTime: 0.2,
			lpFilterCutoff: 0.2, lpFilterResonance: 0.75, repeatSpeed: 0.7 }, gain: 0.5, vary: { repeatSpeed: 0.04 } },
	] },
	// A poison bolt loosed: a wet spit and a sticky slurp of the glob leaving.
	bx_poison_spit: { n: 2, lp: 2600, hp: 90, drive: 1.8, room: 0.1, peak: 0.75, layers: [
		{ p: { waveType: 'sin', frequency_start: 0.26, frequency_slide: -0.3, sustainTime: 0.04, decayTime: 0.16,
			vibratoDepth: 0.5, vibratoSpeed: 0.75 }, gain: 0.6, vary: { frequency_start: 0.015 } },
		{ p: { waveType: 'white', frequency_start: 0.42, frequency_slide: -0.15, decayTime: 0.14, lpFilterCutoff: 0.36,
			lpFilterResonance: 0.7, lpFilterCutoffSweep: -0.15 }, at: 0.01, gain: 0.75 },
	] },
	// The venom taking: a wet splash, then a sour sizzle on the skin.
	bx_poison_hiss: { n: 2, lp: 3800, hp: 120, drive: 1.5, room: 0.12, peak: 0.72, layers: [
		{ p: { waveType: 'white', frequency_start: 0.28, decayTime: 0.1, sustainPunch: 0.5, lpFilterCutoff: 0.28, lpFilterResonance: 0.6 }, gain: 0.85 },
		{ p: { waveType: 'white', frequency_start: 0.85, attackTime: 0.06, sustainTime: 0.22, decayTime: 0.3, hpFilterCutoff: 0.4,
			lpFilterCutoff: 0.6, flangerOffset: 0.2, flangerSweep: -0.05 }, at: 0.05, gain: 0.4, vary: { flangerOffset: 0.05 } },
	] },
	// Her critical blow: a heavy crunch with a low body under it, a touch of bone.
	bx_crit: { n: 3, lp: 3800, hp: 40, drive: 2.6, room: 0.14, peak: 0.9, layers: [
		{ p: { waveType: 'sin', frequency_start: 0.16, frequency_slide: -0.35, sustainTime: 0.02, decayTime: 0.2, sustainPunch: 0.9 }, gain: 1.0 },
		{ p: { waveType: 'white', frequency_start: 0.3, frequency_slide: -0.15, decayTime: 0.15, sustainPunch: 0.4,
			lpFilterCutoff: 0.5, bitCrush: 0.25 }, gain: 0.8, vary: { lpFilterCutoff: 0.04 } },
		{ p: { waveType: 'square', frequency_start: 0.26, frequency_slide: -0.4, decayTime: 0.08, squareDuty: 0.6 }, gain: 0.3, vary: { frequency_start: 0.015 } },
	] },
	// A level gained: a dark rising call (root, fifth, octave) on low reeds over a drum, no bells.
	bx_level_up: { n: 1, lp: 2600, hp: 50, drive: 1.5, room: 0.32, peak: 0.85, layers: [
		{ p: { waveType: 'saw', frequency_start: 0.24, attackTime: 0.06, sustainTime: 0.45, decayTime: 0.45,
			pitch_jump_amount: 0.33, pitch_jump_onset_percent: 0.2, pitch_jump_2_amount: 0.25, pitch_jump_onset2_percent: 0.42,
			lpFilterCutoff: 0.35, lpFilterCutoffSweep: 0.06, vibratoDepth: 0.08, vibratoSpeed: 0.4 }, gain: 0.5 },
		{ p: { waveType: 'triangle', frequency_start: 0.17, attackTime: 0.06, sustainTime: 0.45, decayTime: 0.45,
			pitch_jump_amount: 0.33, pitch_jump_onset_percent: 0.2, pitch_jump_2_amount: 0.25, pitch_jump_onset2_percent: 0.42 }, gain: 0.55 },
		{ p: { waveType: 'sin', frequency_start: 0.11, frequency_slide: -0.2, decayTime: 0.3, sustainPunch: 0.7 }, gain: 0.8 },
		{ p: { waveType: 'sin', frequency_start: 0.11, frequency_slide: -0.2, decayTime: 0.3, sustainPunch: 0.7 }, at: 0.24, gain: 0.6 },
	] },
};

function crc32(s) {
	let c = ~0;
	for (const ch of Buffer.from(s)) {
		c ^= ch;
		for (let k = 0; k < 8; k++) c = (c >>> 1) ^ (0xEDB88320 & -(c & 1));
	}
	return ~c >>> 0;
}

function seeded(seed) {
	let a = seed >>> 0;
	return () => {
		a = (a + 0x6D2B79F5) >>> 0;
		let t = a;
		t = Math.imul(t ^ (t >>> 15), t | 1);
		t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
		return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
	};
}

function names() {
	const out = [];
	for (const [k, s] of Object.entries(SOUNDS)) {
		if (s.n === 1) out.push(k);
		else for (let i = 1; i <= s.n; i++) out.push(`${k}_${i}`);
	}
	return out;
}

function base_of(file) {
	if (SOUNDS[file]) return [file, 0];
	const m = file.match(/^(.*)_(\d+)$/);
	if (!m || !SOUNDS[m[1]]) throw new Error('unknown sound ' + file);
	return [m[1], Number(m[2]) - 1];
}

function render_layer(bfxr, p, vary, v) {
	const params = { masterVolume: 0.5 };
	for (const [k, val] of Object.entries(p)) params[k] = k === 'waveType' ? WAVE[val] : val;
	for (const [k, d] of Object.entries(vary || {})) params[k] = (params[k] || 0) + d * v;
	const x = Float32Array.from(bfxr.createCustomSound(params).getBuffer());
	// bfxr stops a layer wherever its envelope ends, often off zero: a 4 ms fade at each edge keeps it from clicking.
	// The end is its last sounding sample (bfxr may pad zeros after it).
	let end = x.length;
	while (end > 0 && Math.abs(x[end - 1]) < 1e-6) end--;
	const edge = Math.min(Math.floor(0.004 * SR), end >> 1);
	for (let i = 0; i < edge; i++) {
		x[i] *= i / edge;
		x[end - 1 - i] *= i / edge;
	}
	return x;
}

// Biquad (RBJ) low- or high-pass, run twice for a 24 dB slope.
function biquad(x, kind, f, q = 0.707) {
	const w = 2 * Math.PI * f / SR, a = Math.sin(w) / (2 * q), c = Math.cos(w);
	let b0, b1, b2;
	if (kind === 'lp') { b0 = (1 - c) / 2; b1 = 1 - c; b2 = b0; } else { b0 = (1 + c) / 2; b1 = -(1 + c); b2 = b0; }
	const a0 = 1 + a, a1 = -2 * c, a2 = 1 - a;
	const y = new Float32Array(x.length);
	let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
	for (let i = 0; i < x.length; i++) {
		const o = (b0 * x[i] + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0;
		x2 = x1; x1 = x[i]; y2 = y1; y1 = o; y[i] = o;
	}
	return y;
}

// A small stone room: four damped combs in parallel, then an all-pass; `wet` of it under the dry sound. `x` already
// carries TAIL_S of silence at its end (render pads it), so the filters and the room ring out into it.
const TAIL_S = 0.35;
function room(x, wet) {
	if (wet <= 0) return x;
	const n = x.length;
	const out = new Float32Array(n);
	const combs = [0.0297, 0.0371, 0.0411, 0.0437];
	for (const d of combs) {
		const len = Math.floor(d * SR);
		const buf = new Float32Array(len);
		let idx = 0, lp = 0;
		for (let i = 0; i < n; i++) {
			const inp = x[i];
			const o = buf[idx];
			lp = o * 0.6 + lp * 0.4;
			buf[idx] = inp + lp * 0.72;
			idx = (idx + 1) % len;
			out[i] += o / combs.length;
		}
	}
	const ap = Math.floor(0.005 * SR), abuf = new Float32Array(ap);
	let ai = 0;
	for (let i = 0; i < n; i++) {
		const b = abuf[ai], v = out[i];
		abuf[ai] = v + b * 0.5;
		out[i] = b - v * 0.5;
		ai = (ai + 1) % ap;
	}
	for (let i = 0; i < n; i++) out[i] = x[i] + out[i] * wet;
	return out;
}

function render(bfxr, file) {
	const [name, v] = base_of(file);
	const s = SOUNDS[name];
	Math.random = seeded(crc32(file));
	const parts = s.layers.map((l) => [render_layer(bfxr, l.p, l.vary, v), Math.floor((l.at || 0) * SR), l.gain]);
	const len = Math.max(...parts.map(([b, at]) => b.length + at)) + Math.floor(TAIL_S * SR);
	let x = new Float32Array(len);
	for (const [b, at, g] of parts) for (let i = 0; i < b.length; i++) x[i + at] += b[i] * g;
	x = biquad(biquad(x, 'lp', s.lp), 'lp', s.lp);
	x = biquad(x, 'hp', s.hp);
	const d = s.drive;
	for (let i = 0; i < x.length; i++) x[i] = Math.tanh(x[i] * d) / Math.tanh(d);
	x = room(x, s.room);
	let peak = 1e-9;
	for (const val of x) peak = Math.max(peak, Math.abs(val));
	const fade = Math.min(Math.floor(0.02 * SR), x.length);
	// Trim the silent end (below -60 dB of the peak), keeping the fade.
	let end = x.length;
	while (end > fade && Math.abs(x[end - 1]) < peak * 0.001) end--;
	x = x.subarray(0, end);
	for (let i = 0; i < x.length; i++) x[i] *= s.peak / peak;
	for (let i = 0; i < fade; i++) x[x.length - 1 - i] *= i / fade;
	return x;
}

function write_wav(p, x) {
	const data = Buffer.alloc(x.length * 2);
	for (let i = 0; i < x.length; i++) data.writeInt16LE(Math.max(-32768, Math.min(32767, Math.round(x[i] * 32767))), i * 2);
	const h = Buffer.alloc(44);
	h.write('RIFF', 0); h.writeUInt32LE(36 + data.length, 4); h.write('WAVE', 8); h.write('fmt ', 12);
	h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(1, 22); h.writeUInt32LE(SR, 24);
	h.writeUInt32LE(SR * 2, 28); h.writeUInt16LE(2, 32); h.writeUInt16LE(16, 34); h.write('data', 36); h.writeUInt32LE(data.length, 40);
	fs.writeFileSync(p, Buffer.concat([h, data]));
}

async function main(argv) {
	let out = path.join(HERE, '..', '..', 'realm', 'client', 'audio', 'sfx');
	const want = [];
	for (const a of argv) {
		if (a === '--list') { console.log(names().join('\n')); return; }
		if (a.startsWith('--out=')) out = a.slice(6);
		else want.push(a);
	}
	const wrapper = path.join(BFXR_DIR, 'src', 'bfxr-wrapper.js');
	if (!fs.existsSync(wrapper)) {
		console.error(`bfxr_sfx: no bfxr2-mcp at ${BFXR_DIR} (run tools/ai/install_ai_tools.sh)`);
		process.exit(1);
	}
	const { BfxrWrapper } = await import(pathToFileURL(wrapper).href);
	const bfxr = new BfxrWrapper();
	fs.mkdirSync(out, { recursive: true });
	const list = want.length ? want : names();
	let bytes = 0;
	for (const f of list) {
		const p = path.join(out, f + '.wav');
		write_wav(p, render(bfxr, f));
		bytes += fs.statSync(p).size;
	}
	console.log(`bfxr_sfx: ${list.length} files, ${bytes} bytes in ${path.normalize(out)}`);
}

main(process.argv.slice(2));
