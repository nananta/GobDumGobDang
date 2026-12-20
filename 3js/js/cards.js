import { isBlack, pointsOf, rankLabel } from "./engine.js";

export const DECKS = {
  red: { title: "Red", light: "#A52232", dark: "#5B0D1A" },
  black: { title: "Black", light: "#3A4252", dark: "#14181F" },
  jade: { title: "Jade", light: "#1F9A64", dark: "#0C4632" },
  lotus: { title: "Lotus", light: "#D45B88", dark: "#7A2848" },
  gold: { title: "Gold", light: "#E2B34A", dark: "#6E4C14" },
};

const FROGS = {
  jade: { skin: "#62D083", shade: "#278A50", belly: "#DDF7CC", line: "#10381F" },
  black: { skin: "#505969", shade: "#1A1E26", belly: "#7A8496", line: "#DCE2EC" },
  red: { skin: "#F4686D", shade: "#B92535", belly: "#FFDCCF", line: "#560C15" },
  gold: { skin: "#F9DB85", shade: "#C68F27", belly: "#FFF5D6", line: "#553808" },
};

const cache = new Map();
let serial = 0;

function uid(prefix) {
  serial += 1;
  return `${prefix}${serial}`;
}

function suitMarkup(suit, fill) {
  if (suit === "hearts") {
    return `<path fill="${fill}" d="M0.5 0.96 C0.22 0.76 0.03 0.58 0.03 0.36 C0.03 0.05 0.42 0.01 0.5 0.25 C0.58 0.01 0.97 0.05 0.97 0.36 C0.97 0.58 0.78 0.76 0.5 0.96 Z"/>`;
  }
  if (suit === "diamonds") {
    return `<path fill="${fill}" d="M0.5 0.02 Q0.66 0.31 0.9 0.5 Q0.66 0.69 0.5 0.98 Q0.34 0.69 0.1 0.5 Q0.34 0.31 0.5 0.02 Z"/>`;
  }
  const stem = `<path fill="${fill}" d="M0.5 0.52 C0.49 0.80 0.42 0.93 0.29 0.98 L0.71 0.98 C0.58 0.93 0.51 0.80 0.5 0.52 Z"/>`;
  if (suit === "spades") {
    return `<path fill="${fill}" d="M0.5 0.02 C0.38 0.20 0.04 0.36 0.04 0.56 C0.04 0.85 0.41 0.85 0.5 0.66 C0.59 0.85 0.96 0.85 0.96 0.56 C0.96 0.36 0.62 0.20 0.5 0.02 Z"/>${stem}`;
  }
  return `<circle fill="${fill}" cx="0.5" cy="0.26" r="0.235"/><circle fill="${fill}" cx="0.25" cy="0.6" r="0.235"/><circle fill="${fill}" cx="0.75" cy="0.6" r="0.235"/><circle fill="${fill}" cx="0.5" cy="0.5" r="0.235"/>${stem}`;
}

function suitAt(suit, x, y, size, fill, rotate = 0) {
  return `<g transform="translate(${x} ${y}) rotate(${rotate}) translate(${-size / 2} ${-size / 2}) scale(${size})">${suitMarkup(suit, fill)}</g>`;
}

function frogMarkup(style, hat) {
  const frog = FROGS[style] || FROGS.jade;
  const id = uid("fg");
  let hatMarkup = "";
  if (hat === "crown") {
    hatMarkup = `<polygon points="35,23 32,4 42,13 50,0 58,13 68,4 65,23" fill="url(#${id}g)"/><circle cx="50" cy="16" r="2.5" fill="#C9242E"/>`;
  } else if (hat === "tiara") {
    hatMarkup = `<polygon points="37,23 39,13 45,17 50,6 55,17 61,13 63,23" fill="url(#${id}g)"/><circle cx="50" cy="6" r="3" fill="#D9608C"/>`;
  } else if (hat === "leaf") {
    hatMarkup = `<path d="M33 20 Q48 -2 69 13 Q54 24 33 20 Z" fill="#2F9E63"/><path d="M36 19 Q50 11 66 14" fill="none" stroke="rgba(255,255,255,0.4)" stroke-width="1"/>`;
  }
  return `
    <defs>
      <linearGradient id="${id}" x1="50" y1="14" x2="50" y2="96" gradientUnits="userSpaceOnUse">
        <stop offset="0" stop-color="${frog.skin}"/>
        <stop offset="1" stop-color="${frog.shade}"/>
      </linearGradient>
      <linearGradient id="${id}g" x1="50" y1="0" x2="50" y2="24" gradientUnits="userSpaceOnUse">
        <stop offset="0" stop-color="#FFE9A8"/>
        <stop offset="1" stop-color="#B98A2F"/>
      </linearGradient>
    </defs>
    <ellipse cx="21" cy="87" rx="16" ry="7" fill="${frog.shade}"/>
    <ellipse cx="79" cy="87" rx="16" ry="7" fill="${frog.shade}"/>
    <ellipse cx="50" cy="63" rx="43" ry="29" fill="url(#${id})"/>
    <circle cx="30" cy="33" r="17.5" fill="url(#${id})"/>
    <circle cx="70" cy="33" r="17.5" fill="url(#${id})"/>
    <ellipse cx="50" cy="78" rx="25" ry="13.5" fill="${frog.belly}" opacity="0.92"/>
    <circle cx="30" cy="32" r="12.5" fill="#fff"/>
    <circle cx="70" cy="32" r="12.5" fill="#fff"/>
    <circle cx="32" cy="33" r="6.75" fill="#14161A"/>
    <circle cx="68" cy="33" r="6.75" fill="#14161A"/>
    <circle cx="34.6" cy="30" r="2.1" fill="#fff"/>
    <circle cx="70.6" cy="30" r="2.1" fill="#fff"/>
    <ellipse cx="19" cy="61" rx="6" ry="3.5" fill="#FF9BAA" opacity="0.55"/>
    <ellipse cx="81" cy="61" rx="6" ry="3.5" fill="#FF9BAA" opacity="0.55"/>
    <circle cx="46" cy="52" r="1.3" fill="${frog.line}" opacity="0.75"/>
    <circle cx="54" cy="52" r="1.3" fill="${frog.line}" opacity="0.75"/>
    <path d="M34 61 Q50 74 66 61" fill="none" stroke="${frog.line}" stroke-width="2.8" stroke-linecap="round"/>
    ${hatMarkup}
  `;
}

function pipPositions(rank) {
  const left = 0.36;
  const middle = 0.5;
  const right = 0.64;
  const top = 0.2;
  const bottom = 0.8;
  const corners = [
    [left, top],
    [right, top],
    [left, bottom],
    [right, bottom],
  ];
  const sides = [
    [left, 0.5],
    [right, 0.5],
  ];
  const columns = [0.2, 0.4, 0.6, 0.8].flatMap((y) => [
    [left, y],
    [right, y],
  ]);
  if (rank === 2) return [[middle, top], [middle, bottom]];
  if (rank === 3) return [[middle, top], [middle, 0.5], [middle, bottom]];
  if (rank === 4) return corners;
  if (rank === 5) return [...corners, [middle, 0.5]];
  if (rank === 6) return [...corners, ...sides];
  if (rank === 7) return [...corners, ...sides, [middle, 0.35]];
  if (rank === 8) return [...corners, ...sides, [middle, 0.35], [middle, 0.65]];
  if (rank === 9) return [...columns, [middle, 0.5]];
  if (rank === 10) return [...columns, [middle, 0.3], [middle, 0.7]];
  return [];
}

function indexMarkup(card, ink) {
  const rank = rankLabel(card.rank);
  const tracking = card.rank === 10 ? -1.1 : 0;
  return `
    <g fill="${ink}" font-family="Georgia, 'Times New Roman', serif" font-weight="700" text-anchor="middle">
      <text x="15" y="22" font-size="18" letter-spacing="${tracking}">${rank}</text>
      ${suitAt(card.suit, 15, 32, 11, ink)}
    </g>
  `;
}

export function cardFaceSvg(card, { showsPoints = true, multiplier = 0, ruleMods = true } = {}) {
  const ink = isBlack(card.suit) ? "#1A1D23" : "#C9242E";
  const points = pointsOf(card, ruleMods);
  const gold = uid("gd");
  let center = "";
  if (card.rank === 1) {
    const aceSpades = card.suit === "spades";
    const side = aceSpades ? 56 : 44;
    const fill = aceSpades ? `url(#${gold})` : ink;
    center = `<g transform="translate(${50 - side / 2} ${70 - side / 2}) scale(${side})">${suitMarkup(card.suit, fill)}</g>`;
    if (aceSpades) {
      center += `<g transform="translate(${50 - side / 2} ${70 - side / 2}) scale(${side})" fill="none" stroke="#1A1D23" stroke-width="0.025">${suitMarkup(card.suit, "none")}</g>`;
    }
  } else if (card.rank >= 11) {
    const hat = card.rank === 13 ? "crown" : card.rank === 12 ? "tiara" : "leaf";
    center = `
      <rect x="22" y="31" width="56" height="78" rx="6" fill="${ink}" opacity="0.07"/>
      <rect x="22" y="31" width="56" height="78" rx="6" fill="none" stroke="${ink}" stroke-opacity="0.45" stroke-width="1.1"/>
      <g transform="translate(25 45) scale(0.5)">${frogMarkup(isBlack(card.suit) ? "black" : "red", hat)}</g>
    `;
  } else {
    center = pipPositions(card.rank)
      .map(([x, y]) => suitAt(card.suit, x * 100, y * 140, 19, ink, y > 0.5 ? 180 : 0))
      .join("");
  }

  const coin =
    showsPoints && points > 0
      ? `<g>
          <circle cx="16.5" cy="123.5" r="12.5" fill="url(#${gold})"/>
          <circle cx="16.5" cy="123.5" r="12.5" fill="none" stroke="#FFFCF3" stroke-width="1.6"/>
          <text x="16.5" y="127.4" text-anchor="middle" font-family="ui-rounded, 'Avenir Next', sans-serif" font-size="${points >= 10 ? 10 : 12}" font-weight="800" fill="#4A3204">${points}</text>
        </g>`
      : "";

  const stamp = multiplier
    ? `<g>
        <rect x="18" y="58" width="64" height="24" rx="12" fill="${multiplier >= 3 ? "#F4A6C0" : `url(#${gold})`}"/>
        <rect x="18" y="58" width="64" height="24" rx="12" fill="none" stroke="#FFFCF3" stroke-width="2.2"/>
        <text x="50" y="75.5" text-anchor="middle" font-family="ui-rounded, 'Avenir Next', sans-serif" font-size="16" font-weight="900" fill="${multiplier >= 3 ? "#4A1230" : "#4A3204"}">${multiplier}×</text>
      </g>`
    : "";

  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 140" width="100%" height="100%" aria-hidden="true">
    <defs>
      <linearGradient id="${gold}" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" stop-color="#FFE9A8"/>
        <stop offset="0.55" stop-color="#F0CB74"/>
        <stop offset="1" stop-color="#B98A2F"/>
      </linearGradient>
      <linearGradient id="${gold}c" x1="0" y1="0" x2="1" y2="1">
        <stop offset="0" stop-color="#FFFCF3"/>
        <stop offset="1" stop-color="#F3E9D2"/>
      </linearGradient>
    </defs>
    <rect x="0.6" y="0.6" width="98.8" height="138.8" rx="10" fill="url(#${gold}c)"/>
    <rect x="0.6" y="0.6" width="98.8" height="138.8" rx="10" fill="none" stroke="rgba(0,0,0,0.2)" stroke-width="0.7"/>
    ${center}
    ${indexMarkup(card, ink)}
    <g transform="rotate(180 50 70)">${indexMarkup(card, ink)}</g>
    ${coin}
    ${stamp}
  </svg>`;
}

export function cardBackSvg(deck) {
  const style = DECKS[deck] || DECKS.red;
  const id = uid("bk");
  const lattice = deck === "gold" ? "rgba(255,252,243,0.5)" : "rgba(240,203,116,0.38)";
  let lines = "";
  for (let offset = -140; offset < 240; offset += 14) {
    lines += `<line x1="${offset}" y1="0" x2="${offset + 140}" y2="140"/><line x1="${offset + 140}" y1="0" x2="${offset}" y2="140"/>`;
  }
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 140" width="100%" height="100%" aria-hidden="true">
    <defs>
      <linearGradient id="${id}" x1="0" y1="0" x2="1" y2="1">
        <stop offset="0" stop-color="${style.light}"/>
        <stop offset="1" stop-color="${style.dark}"/>
      </linearGradient>
      <clipPath id="${id}c"><rect x="9" y="12.6" width="82" height="114.8" rx="5"/></clipPath>
    </defs>
    <rect x="0.6" y="0.6" width="98.8" height="138.8" rx="10" fill="url(#${id})"/>
    <g clip-path="url(#${id}c)" stroke="${lattice}" stroke-width="0.7">${lines}</g>
    <rect x="7" y="9.8" width="86" height="120.4" rx="6.5" fill="none" stroke="rgba(240,203,116,0.85)" stroke-width="1.4"/>
    <circle cx="50" cy="70" r="25" fill="${style.dark}"/>
    <circle cx="50" cy="70" r="25" fill="none" stroke="rgba(240,203,116,0.85)" stroke-width="1.4"/>
    <g transform="translate(32 52) scale(0.36)">${frogMarkup("gold")}</g>
    <rect x="0.6" y="0.6" width="98.8" height="138.8" rx="10" fill="none" stroke="rgba(0,0,0,0.35)" stroke-width="0.7"/>
  </svg>`;
}

export function svgDataUrl(svg) {
  return `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`;
}

export function faceTexture(card, look) {
  const key = `f:${card.id}:${look.showsPoints}:${look.multiplier || 0}:${look.ruleMods}`;
  if (!cache.has(key)) cache.set(key, svgDataUrl(cardFaceSvg(card, look)));
  return { toDataURL: () => cache.get(key) };
}

export function backTexture(deck) {
  const key = `b:${deck}`;
  if (!cache.has(key)) cache.set(key, svgDataUrl(cardBackSvg(deck)));
  return { toDataURL: () => cache.get(key) };
}

export function frogSvg(style, size = 128) {
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="${size}" height="${size}" aria-hidden="true">${frogMarkup(style)}</svg>`;
}

export function frogDataUrl(style, size = 256) {
  const key = `g:${style}:${size}`;
  if (!cache.has(key)) cache.set(key, svgDataUrl(frogSvg(style, size)));
  return cache.get(key);
}

export function clearTextureCache() {
  cache.clear();
}
