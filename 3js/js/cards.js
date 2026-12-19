import { SUIT_SYMBOL, isBlack, pointsOf, rankLabel } from "./engine.js";

const cache = new Map();

export const DECKS = {
  red: { title: "Red", light: "#A52232", dark: "#5B0D1A" },
  black: { title: "Black", light: "#3A4252", dark: "#14181F" },
  jade: { title: "Jade", light: "#1F9A64", dark: "#0C4632" },
  lotus: { title: "Lotus", light: "#D45B88", dark: "#7A2848" },
  gold: { title: "Gold", light: "#E2B34A", dark: "#6E4C14" },
};

function canvas() {
  const node = document.createElement("canvas");
  node.width = 256;
  node.height = 358;
  return node;
}

function roundRect(ctx, x, y, w, h, r) {
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.arcTo(x + w, y, x + w, y + h, r);
  ctx.arcTo(x + w, y + h, x, y + h, r);
  ctx.arcTo(x, y + h, x, y, r);
  ctx.arcTo(x, y, x + w, y, r);
  ctx.closePath();
}

function drawFrog(ctx, cx, cy, size, skin, shade, belly, line) {
  ctx.save();
  ctx.translate(cx, cy);
  ctx.scale(size / 100, size / 100);
  ctx.fillStyle = shade;
  ctx.beginPath();
  ctx.ellipse(-29, 37, 16, 7, 0, 0, Math.PI * 2);
  ctx.ellipse(29, 37, 16, 7, 0, 0, Math.PI * 2);
  ctx.fill();
  const body = ctx.createLinearGradient(0, -36, 0, 46);
  body.addColorStop(0, skin);
  body.addColorStop(1, shade);
  ctx.fillStyle = body;
  ctx.beginPath();
  ctx.ellipse(0, 13, 43, 29, 0, 0, Math.PI * 2);
  ctx.ellipse(-20, -17, 17.5, 17.5, 0, 0, Math.PI * 2);
  ctx.ellipse(20, -17, 17.5, 17.5, 0, 0, Math.PI * 2);
  ctx.fill();
  ctx.fillStyle = belly;
  ctx.beginPath();
  ctx.ellipse(0, 28, 25, 13.5, 0, 0, Math.PI * 2);
  ctx.fill();
  for (const x of [-20, 20]) {
    ctx.fillStyle = "#fff";
    ctx.beginPath();
    ctx.arc(x, -18, 12.5, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillStyle = "#14161A";
    ctx.beginPath();
    ctx.arc(x + (x < 0 ? 2 : -2), -17, 6.6, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillStyle = "#fff";
    ctx.beginPath();
    ctx.arc(x + (x < 0 ? 4.5 : 0.5), -20, 2.1, 0, Math.PI * 2);
    ctx.fill();
  }
  ctx.strokeStyle = line;
  ctx.lineWidth = 2.8;
  ctx.lineCap = "round";
  ctx.beginPath();
  ctx.moveTo(-16, 11);
  ctx.quadraticCurveTo(0, 24, 16, 11);
  ctx.stroke();
  ctx.restore();
}

const FROGS = {
  jade: ["#62D083", "#278A50", "#DDF7CC", "#10381F"],
  black: ["#505969", "#1A1E26", "#7A8496", "#DCE2EC"],
  red: ["#F4686D", "#B92535", "#FFDCCF", "#560C15"],
  gold: ["#F9DB85", "#C68F27", "#FFF5D6", "#553808"],
};

export function frogDataUrl(style, size = 128) {
  const node = document.createElement("canvas");
  node.width = size;
  node.height = size;
  const ctx = node.getContext("2d");
  drawFrog(ctx, size / 2, size / 2 + 4, size * 0.92, ...FROGS[style]);
  return node.toDataURL();
}

function pip(ctx, x, y, suit, color, flip) {
  ctx.save();
  ctx.translate(x, y);
  if (flip) ctx.rotate(Math.PI);
  ctx.fillStyle = color;
  ctx.font = "58px Georgia, serif";
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  ctx.fillText(SUIT_SYMBOL[suit], 0, 2);
  ctx.restore();
}

const PIPS = {
  2: [[0.5, 0.22], [0.5, 0.78]],
  3: [[0.5, 0.22], [0.5, 0.5], [0.5, 0.78]],
  4: [[0.34, 0.24], [0.66, 0.24], [0.34, 0.76], [0.66, 0.76]],
  5: [[0.34, 0.24], [0.66, 0.24], [0.5, 0.5], [0.34, 0.76], [0.66, 0.76]],
  6: [[0.34, 0.24], [0.66, 0.24], [0.34, 0.5], [0.66, 0.5], [0.34, 0.76], [0.66, 0.76]],
  7: [[0.34, 0.22], [0.66, 0.22], [0.5, 0.36], [0.34, 0.5], [0.66, 0.5], [0.34, 0.78], [0.66, 0.78]],
  8: [[0.34, 0.2], [0.66, 0.2], [0.5, 0.35], [0.34, 0.5], [0.66, 0.5], [0.5, 0.65], [0.34, 0.8], [0.66, 0.8]],
  9: [[0.34, 0.2], [0.66, 0.2], [0.34, 0.4], [0.66, 0.4], [0.5, 0.5], [0.34, 0.6], [0.66, 0.6], [0.34, 0.8], [0.66, 0.8]],
  10: [[0.34, 0.18], [0.66, 0.18], [0.5, 0.32], [0.34, 0.42], [0.66, 0.42], [0.34, 0.58], [0.66, 0.58], [0.5, 0.68], [0.34, 0.82], [0.66, 0.82]],
};

export function faceTexture(card, { showsPoints, multiplier, ruleMods }) {
  const key = `f:${card.id}:${showsPoints}:${multiplier || 0}:${ruleMods}`;
  if (cache.has(key)) return cache.get(key);
  const node = canvas();
  const ctx = node.getContext("2d");
  const ink = isBlack(card.suit) ? "#1A1D23" : "#C9242E";
  roundRect(ctx, 4, 4, 248, 350, 22);
  const fill = ctx.createLinearGradient(0, 0, 256, 358);
  fill.addColorStop(0, "#FFFCF3");
  fill.addColorStop(1, "#F3E9D2");
  ctx.fillStyle = fill;
  ctx.fill();
  ctx.strokeStyle = "rgba(0,0,0,0.2)";
  ctx.lineWidth = 2;
  ctx.stroke();

  const rankSize = card.rank === 10 ? 54 : 68;
  ctx.fillStyle = ink;
  ctx.font = `700 ${rankSize}px Georgia, serif`;
  ctx.textAlign = "center";
  ctx.fillText(rankLabel(card.rank), 44, 64);
  ctx.font = "42px Georgia, serif";
  ctx.fillText(SUIT_SYMBOL[card.suit], 44, 106);
  ctx.save();
  ctx.translate(212, 294);
  ctx.rotate(Math.PI);
  ctx.font = `700 ${rankSize}px Georgia, serif`;
  ctx.fillText(rankLabel(card.rank), 0, 0);
  ctx.font = "42px Georgia, serif";
  ctx.fillText(SUIT_SYMBOL[card.suit], 0, 42);
  ctx.restore();

  if (card.rank === 1) {
    ctx.fillStyle = card.suit === "spades" ? "#F0CB74" : ink;
    ctx.font = "128px Georgia, serif";
    ctx.fillText(SUIT_SYMBOL[card.suit], 128, 210);
  } else if (card.rank >= 11) {
    const style = isBlack(card.suit) ? "black" : "red";
    drawFrog(ctx, 128, 196, 118, ...FROGS[style]);
    ctx.fillStyle = "#F0CB74";
    ctx.font = "700 28px Georgia, serif";
    ctx.fillText(card.rank === 13 ? "♛" : card.rank === 12 ? "♕" : "❦", 128, 128);
  } else {
    for (const [x, y] of PIPS[card.rank]) {
      const pipY = 0.30 + ((y - 0.18) / 0.64) * 0.40;
      pip(ctx, x * 256, pipY * 358, card.suit, ink, y > 0.5);
    }
  }

  const points = pointsOf(card, ruleMods);
  if (showsPoints && points > 0) {
    ctx.beginPath();
    ctx.arc(40, 318, 26, 0, Math.PI * 2);
    ctx.fillStyle = "#F0CB74";
    ctx.fill();
    ctx.strokeStyle = "#FFFCF3";
    ctx.lineWidth = 3;
    ctx.stroke();
    ctx.fillStyle = "#4A3204";
    ctx.font = "800 24px ui-rounded, sans-serif";
    ctx.fillText(String(points), 40, 326);
  }

  if (multiplier) {
    ctx.fillStyle = multiplier >= 3 ? "#F4A6C0" : "#F0CB74";
    roundRect(ctx, 78, 150, 100, 48, 22);
    ctx.fill();
    ctx.strokeStyle = "#FFFCF3";
    ctx.lineWidth = 3;
    ctx.stroke();
    ctx.fillStyle = multiplier >= 3 ? "#4A1230" : "#4A3204";
    ctx.font = "800 32px ui-rounded, sans-serif";
    ctx.fillText(`${multiplier}×`, 128, 184);
  }

  cache.set(key, node);
  return node;
}

export function backTexture(deck) {
  const key = `b:${deck}`;
  if (cache.has(key)) return cache.get(key);
  const style = DECKS[deck] || DECKS.red;
  const node = canvas();
  const ctx = node.getContext("2d");
  roundRect(ctx, 4, 4, 248, 350, 22);
  const fill = ctx.createLinearGradient(0, 0, 256, 358);
  fill.addColorStop(0, style.light);
  fill.addColorStop(1, style.dark);
  ctx.fillStyle = fill;
  ctx.fill();
  ctx.save();
  roundRect(ctx, 22, 22, 212, 314, 12);
  ctx.clip();
  ctx.strokeStyle = deck === "gold" ? "rgba(255,252,243,0.45)" : "rgba(240,203,116,0.45)";
  ctx.lineWidth = 1.5;
  for (let offset = -358; offset < 256 + 358; offset += 28) {
    ctx.beginPath();
    ctx.moveTo(offset, 0);
    ctx.lineTo(offset + 358, 358);
    ctx.moveTo(offset + 358, 0);
    ctx.lineTo(offset, 358);
    ctx.stroke();
  }
  ctx.restore();
  ctx.beginPath();
  ctx.arc(128, 179, 46, 0, Math.PI * 2);
  ctx.fillStyle = style.dark;
  ctx.fill();
  ctx.strokeStyle = "rgba(240,203,116,0.9)";
  ctx.lineWidth = 3;
  ctx.stroke();
  drawFrog(ctx, 128, 182, 72, ...FROGS.gold);
  cache.set(key, node);
  return node;
}

export function clearTextureCache() {
  cache.clear();
}
