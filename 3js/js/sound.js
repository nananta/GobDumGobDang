/** Quiet synthesized card sounds. Nothing plays while sound is off. */

let context = null;
let enabled = true;

function audio() {
  if (!context) context = new AudioContext();
  if (context.state === "suspended") context.resume();
  return context;
}

function tone(freq, duration, type, gain) {
  if (!enabled) return;
  const ctx = audio();
  const osc = ctx.createOscillator();
  const amp = ctx.createGain();
  osc.type = type;
  osc.frequency.value = freq;
  amp.gain.setValueAtTime(gain, ctx.currentTime);
  amp.gain.exponentialRampToValueAtTime(0.0001, ctx.currentTime + duration);
  osc.connect(amp).connect(ctx.destination);
  osc.start();
  osc.stop(ctx.currentTime + duration);
}

export function setSound(on) {
  enabled = on;
}

export const Sound = {
  deal() {
    tone(180, 0.18, "triangle", 0.04);
  },
  select() {
    tone(520, 0.08, "sine", 0.03);
  },
  place() {
    tone(240, 0.1, "triangle", 0.035);
  },
  capture() {
    tone(320, 0.16, "sine", 0.045);
    tone(480, 0.2, "sine", 0.03);
  },
  multiplier() {
    tone(660, 0.22, "sine", 0.05);
    tone(880, 0.28, "triangle", 0.03);
  },
  finish(won) {
    tone(won ? 523 : 196, 0.35, "sine", 0.05);
    if (won) tone(784, 0.4, "sine", 0.035);
  },
};
