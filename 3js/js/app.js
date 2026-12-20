import {
  FULL_DECK,
  Seeded,
  bestTarget,
  captureOptions,
  cardFromId,
  cardLabel,
  cardsTaken,
  dealRound,
  flipStock,
  matchScore,
  needsChoice,
  observation,
  playCard,
  pointsOf,
  resolveFlip,
} from "./engine.js";
import { chooseFlipTarget, chooseMove } from "./ai.js";
import { DECKS, backTexture, clearTextureCache, faceTexture, frogDataUrl } from "./cards.js";
import { createTable } from "./scene.js";
import { tableMetrics } from "./layout.js";
import { createPond } from "./pond.js";
import { createNet, randomSeed } from "./net.js";
import { Sound, setSound } from "./sound.js";

const FROGS = ["jade", "black", "red", "gold"];
const DIFFICULTY = {
  easy: { title: "Tadpole", thai: "ลูกอ๊อด", blurb: "Plays whatever comes to hand. A gentle way to learn." },
  medium: { title: "Frog", thai: "กบ", blurb: "Grabs the richest capture on offer, but is careless about what it leaves behind." },
  hard: { title: "Frog King", thai: "พญากบ", blurb: "Counts every card and plays out hundreds of possible deals before each move." },
};
const TABLES = {
  pond: { title: "Pond", color: 0x0b4441, shades: ["rgba(21,122,102,0.5)", "rgba(11,68,65,0.55)", "rgba(6,39,43,0.7)"] },
  emerald: { title: "Emerald", color: 0x0f5c34, shades: ["#1E8C4E", "#0F5C34", "#082E1C"] },
  navy: { title: "Navy", color: 0x1a3c70, shades: ["#2C5A9A", "#1A3C70", "#0C2044"] },
  lotus: { title: "Lotus", color: 0x6c2844, shades: ["#A84868", "#6C2844", "#381424"] },
  black: { title: "Black", color: 0x1c212a, shades: ["#3A414E", "#1C212A", "#0E1116"] },
};
const AI_NAMES = ["Dum", "Dang", "Thong"];

const stage = document.getElementById("stage");
const cardsRoot = document.getElementById("cards");
const table = createTable(cardsRoot);
const pond = createPond(document.getElementById("pond"));
const net = createNet();
let metrics = null;

const settings = loadSettings();
const setup = loadSetup();

let screen = "menu";
let match = null;
let lobby = null;
let gen = 0;
let drag = null;

function loadSettings() {
  const read = (key, fallback) => {
    const value = localStorage.getItem(key);
    return value == null ? fallback : JSON.parse(value);
  };
  return {
    cardSize: read("settings.cardSize", "standard"),
    showsPoints: read("settings.pointBadges", true),
    hints: read("settings.hints", true),
    fast: read("settings.fastAnimations", false),
    sound: read("settings.sound", true),
    ruleMods: read("settings.ruleMods", true),
    deck: read("settings.deckStyle", "red"),
    table: read("settings.tableColor", "pond"),
    name: read("settings.playerName", ""),
  };
}

function saveSettings() {
  localStorage.setItem("settings.cardSize", JSON.stringify(settings.cardSize));
  localStorage.setItem("settings.pointBadges", JSON.stringify(settings.showsPoints));
  localStorage.setItem("settings.hints", JSON.stringify(settings.hints));
  localStorage.setItem("settings.fastAnimations", JSON.stringify(settings.fast));
  localStorage.setItem("settings.sound", JSON.stringify(settings.sound));
  localStorage.setItem("settings.ruleMods", JSON.stringify(settings.ruleMods));
  localStorage.setItem("settings.deckStyle", JSON.stringify(settings.deck));
  localStorage.setItem("settings.tableColor", JSON.stringify(settings.table));
  localStorage.setItem("settings.playerName", JSON.stringify(settings.name));
  setSound(settings.sound);
  table.setDeck(settings.deck);
  table.setFelt(TABLES[settings.table].color);
}

function loadSetup() {
  const opponents = Number(localStorage.getItem("setup.opponents") || 2);
  const difficulty = localStorage.getItem("setup.difficulty") || "medium";
  const rounds = Number(localStorage.getItem("setup.rounds") || 3);
  return {
    opponents: [1, 2, 3].includes(opponents) ? opponents : 2,
    difficulty: DIFFICULTY[difficulty] ? difficulty : "medium",
    rounds: [1, 3, 5].includes(rounds) ? rounds : 3,
  };
}

function saveSetup() {
  localStorage.setItem("setup.opponents", String(setup.opponents));
  localStorage.setItem("setup.difficulty", setup.difficulty);
  localStorage.setItem("setup.rounds", String(setup.rounds));
}

function displayName() {
  const typed = (settings.name || "").trim();
  return typed || "Player";
}

function pace() {
  return settings.fast ? 0.55 : 1;
}

function sleep(seconds) {
  return new Promise((resolve) => setTimeout(resolve, seconds * 1000 * pace()));
}

function cardScale() {
  return settings.cardSize === "extraLarge" ? 1.28 : settings.cardSize === "large" ? 1.14 : 1;
}

function soloSeats() {
  const seats = [{ id: 0, name: "You", frog: "jade", local: true }];
  for (let i = 0; i < setup.opponents; i++) {
    seats.push({ id: i + 1, name: AI_NAMES[i], frog: FROGS[i + 1], local: false });
  }
  return seats;
}

function peopleSeats(people, local) {
  return people.map((person, index) => ({
    id: index,
    name: index === local ? "You" : person.name,
    frog: FROGS[index % 4],
    local: index === local,
    token: person.token,
  }));
}

function show(id) {
  for (const name of ["menu", "lobby", "game"]) {
    document.getElementById(name).classList.toggle("hidden", name !== id);
  }
  document.body.classList.toggle("playing", id === "game");
  pond.setScene(id === "game" ? "table" : "menu");
  screen = id;
}

function renderMenu() {
  const opponents = document.getElementById("opponents");
  opponents.innerHTML = [1, 2, 3]
    .map((count) => `<button data-opponents="${count}" class="${setup.opponents === count ? "on" : ""}">${count}</button>`)
    .join("");
  const difficulty = document.getElementById("difficulty");
  difficulty.innerHTML = Object.entries(DIFFICULTY)
    .map(([key, item]) => `<button data-difficulty="${key}" class="${setup.difficulty === key ? "on" : ""}">${item.title}<br><small>${item.thai}</small></button>`)
    .join("");
  document.getElementById("blurb").textContent = DIFFICULTY[setup.difficulty].blurb;
  document.getElementById("rounds").innerHTML = [1, 3, 5]
    .map((count) => `<button data-rounds="${count}" class="${setup.rounds === count ? "on" : ""}">${count === 1 ? "1 round" : `${count} rounds`}</button>`)
    .join("");
  document.getElementById("deck-name").textContent = DECKS[settings.deck].title;
  document.getElementById("decks").innerHTML = Object.keys(DECKS)
    .map((key) => `<button data-deck="${key}" class="${settings.deck === key ? "on" : ""}"><img alt="${DECKS[key].title}" src="${backTexture(key).toDataURL()}"></button>`)
    .join("");
  document.getElementById("table-name").textContent = TABLES[settings.table].title;
  document.getElementById("felts").innerHTML = Object.entries(TABLES)
    .map(([key, item]) => `<button data-felt="${key}" class="${settings.table === key ? "on" : ""}"><i class="swatch" style="background:#${item.color.toString(16).padStart(6, "0")}"></i></button>`)
    .join("");
  const record = JSON.parse(localStorage.getItem(`record.${setup.difficulty}`) || '{"played":0,"won":0}');
  document.getElementById("record").textContent = record.played
    ? `Against ${DIFFICULTY[setup.difficulty].title}: won ${record.won} of ${record.played} matches`
    : "";
  document.getElementById("hero").innerHTML = `
    <img class="frog left" alt="" src="${frogDataUrl("black")}">
    <img class="frog right" alt="" src="${frogDataUrl("red")}">
    <img class="ace" alt="Ace of spades" src="${faceTexture({ rank: 1, suit: "spades", id: 0 }, { showsPoints: false, ruleMods: settings.ruleMods }).toDataURL()}">
  `;
}

function openSheet(html) {
  const sheet = document.getElementById("sheet");
  sheet.innerHTML = `<div class="card">${html}</div>`;
  sheet.classList.remove("hidden");
  sheet.querySelector("[data-close]")?.addEventListener("click", closeSheet);
}

function closeSheet() {
  document.getElementById("sheet").classList.add("hidden");
  document.getElementById("sheet").innerHTML = "";
}

function rulesHtml() {
  const mods = settings.ruleMods;
  return `
    <button class="ghost close" data-close>Done</button>
    <h2>How to play</h2>
    <p>Gob Dum Gob Dang (กบดำกบแดง, “Black Frog Red Frog”) is a Thai fishing game. You capture cards from the table. ${
      mods ? "Black cards are worth points, and a few cards carry a multiplier." : "Only the black ones are worth anything."
    }</p>
    <h3>Your turn</h3>
    <p>1. Play one card from your hand.</p>
    <p>2. Flip the top card of the stock.</p>
    <p>Each of those two cards captures one table card if it can. If it cannot, it stays on the table. A card that can capture must capture.</p>
    <h3>Capturing</h3>
    <p>Ace to 9 capture a card that adds up to 10 with them. 10, Jack, Queen and King capture only their own rank. A card takes one card only, even when several match. You choose which.</p>
    <h3>Scoring</h3>
    <p>A♠ is 50. ${mods ? "A♣ is 25. " : ""}Black 10, J, Q, K are 10 each. Black 2 to 9 score face value. ${
      mods ? "Every red card is 0. Each deal marks three cards ×2 and three cards ×3." : "The ace of clubs and every red card are 0."
    } The deck holds ${mods ? 243 : 218} points before those multipliers. The highest total wins the round, and a match adds the rounds together.</p>
    <h3>Good to know</h3>
    <p>24 cards are dealt out between the players, 4 start face up on the table and 24 form the stock. If three 5s, 10s, Jacks, Queens or Kings lie on the table, the fourth takes all three. The very last flip always clears the table.</p>
    <h3>Controls</h3>
    <p>Tap a card to pick it up. Table cards it can capture glow. Tap a glowing card, tap your card again, or drag it onto the table to play. Tap any player to see what they have captured.</p>
  `;
}

function settingsHtml() {
  return `
    <button class="ghost close" data-close>Done</button>
    <h2>Settings</h2>
    <div class="settings-row"><span>Your name</span><input class="name-field" id="set-name" maxlength="40" value="${escapeHtml(settings.name)}"></div>
    <div class="settings-row"><span>Card size</span>
      <select id="set-size">
        <option value="standard">Standard</option>
        <option value="large">Large</option>
        <option value="extraLarge">Extra large</option>
      </select>
    </div>
    <label class="settings-row"><span>Point coins on cards</span><input type="checkbox" id="set-points" ${settings.showsPoints ? "checked" : ""}></label>
    <label class="settings-row"><span>Lift cards that can capture</span><input type="checkbox" id="set-hints" ${settings.hints ? "checked" : ""}></label>
    <label class="settings-row"><span>Rule mods</span><input type="checkbox" id="set-mods" ${settings.ruleMods ? "checked" : ""}></label>
    <label class="settings-row"><span>Faster animations</span><input type="checkbox" id="set-fast" ${settings.fast ? "checked" : ""}></label>
    <label class="settings-row"><span>Sound</span><input type="checkbox" id="set-sound" ${settings.sound ? "checked" : ""}></label>
    <p>The ace of clubs scores half the ace of spades, and each deal marks three cards ×2 and three cards ×3. Rule mods apply to the next deal.</p>
  `;
}

function bindSettings() {
  document.getElementById("set-size").value = settings.cardSize;
  const apply = () => {
    settings.name = document.getElementById("set-name").value.slice(0, 40);
    settings.cardSize = document.getElementById("set-size").value;
    settings.showsPoints = document.getElementById("set-points").checked;
    settings.hints = document.getElementById("set-hints").checked;
    settings.ruleMods = document.getElementById("set-mods").checked;
    settings.fast = document.getElementById("set-fast").checked;
    settings.sound = document.getElementById("set-sound").checked;
    saveSettings();
    clearTextureCache();
    if (match) paint();
    if (screen === "menu") renderMenu();
  };
  document.getElementById("sheet").querySelectorAll("input, select").forEach((node) => node.addEventListener("change", apply));
}

function escapeHtml(text) {
  return String(text).replace(/[&<>"']/g, (ch) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[ch]));
}

function capturedHtml(focus) {
  const seats = [match.seats[focus], ...match.seats.filter((seat) => seat.id !== focus)];
  return `
    <button class="ghost close" data-close>Done</button>
    <h2>Captured cards</h2>
    ${seats
      .map((seat) => {
        const cards = match.round.captured[seat.id].slice().sort((a, b) => {
          const pa = pointsOf(a, match.round.ruleMods);
          const pb = pointsOf(b, match.round.ruleMods);
          return pb - pa || b.rank - a.rank;
        });
        return `<h3>${escapeHtml(seat.name)} · ${match.round.awarded[seat.id]} · ${cards.length} cards</h3>
          <div class="captured-grid">${cards
            .map((card) => `<img alt="${cardLabel(card)}" src="${faceTexture(card, { showsPoints: settings.showsPoints, multiplier: match.round.multipliers[card.id], ruleMods: match.round.ruleMods }).toDataURL()}">`)
            .join("")}</div>`;
      })
      .join("")}
  `;
}

function statusOf() {
  if (!match) return { text: "", action: false, turn: false };
  if (match.notice) return { text: match.notice, action: false, turn: false };
  if (match.stage === "dealing") return { text: "Dealing…", action: false, turn: false };
  if (match.stage === "roundOver" || match.stage === "matchOver") return { text: "Round complete", action: false, turn: false };
  if (match.prompt === "flip") return { text: `${cardLabel(match.round.flipCard)} can take either · tap one`, action: false, turn: true };
  if (match.prompt === "play") {
    if (!match.selected) return { text: "Your turn · choose a card", action: false, turn: true };
    const card = match.selected;
    const options = captureOptions(match.round, card);
    const best = bestTarget(match.round, card);
    if (!best) return { text: `Place ${cardLabel(card)} on the table`, action: true, turn: true };
    if (needsChoice(match.round, card, options)) return { text: "Tap a glowing card to capture", action: false, turn: true };
    const taken = cardsTaken(match.round, card, best);
    const scored = matchScore([card, ...taken], match.round.multipliers, match.round.ruleMods);
    const names = taken.length === 1 ? cardLabel(best) : "all three";
    if (scored.points <= 0) return { text: `Capture ${names}`, action: true, turn: true };
    const mark = scored.multiplier > 1 ? ` · ×${scored.multiplier}` : "";
    return { text: `Capture ${names}${mark} · +${scored.points}`, action: true, turn: true };
  }
  if (match.thinking != null) return { text: `${match.seats[match.thinking].name} is thinking…`, action: false, turn: false };
  const current = match.seats[match.round.current];
  return { text: current.local ? "Your turn" : `${current.name}'s turn`, action: false, turn: current.local };
}

function badgeHtml(seat) {
  const total = match.carried[seat.id] + match.shown[seat.id];
  const thinking = match.thinking === seat.id ? `<span class="think" aria-label="thinking"><i></i><i></i><i></i></span>` : "";
  return `<span class="portrait"><img alt="" src="${frogDataUrl(seat.frog)}"></span>
    <div>
      <div class="name">${escapeHtml(seat.name)}${thinking}</div>
      <div class="pts">${match.shown[seat.id]}</div>
      ${match.roundNumber > 1 ? `<div class="tot">${total} total</div>` : ""}
    </div>`;
}

function currentMetrics() {
  const width = stage.clientWidth || window.innerWidth;
  const height = stage.clientHeight || window.innerHeight;
  metrics = tableMetrics({
    width,
    height,
    seatCount: match?.seats.length || 2,
    slotCount: Math.max(match?.slots.length || 0, 4),
    cardScale: cardScale(),
    humanSeat: match?.localSeat || 0,
  });
  return metrics;
}

function placeBox(node, rect) {
  node.style.left = `${rect.x}px`;
  node.style.top = `${rect.y}px`;
  node.style.width = `${rect.width}px`;
  node.style.height = `${rect.height}px`;
}

function paintHud() {
  if (!match) return;
  const layout = currentMetrics();
  document.getElementById("round-title").textContent =
    match.config.rounds > 1 ? `ROUND ${match.roundNumber} OF ${match.config.rounds}` : "SINGLE ROUND";
  document.getElementById("round-sub").textContent = match.multi
    ? "Wi-Fi"
    : `${DIFFICULTY[match.config.difficulty].title} · ${DIFFICULTY[match.config.difficulty].thai}`;
  const hud = document.querySelector("#game .hud");
  placeBox(hud, layout.header);
  const badges = document.getElementById("badges");
  badges.innerHTML = match.seats
    .filter((seat) => !seat.local)
    .map((seat) => {
      const center = layout.opponentBadgeCenter(seat.id);
      const active = match.stage === "playing" && match.round.current === seat.id;
      return `<button class="badge ${active ? "active" : ""}" data-seat="${seat.id}" style="left:${center.x}px;top:${center.y}px">${badgeHtml(seat)}</button>`;
    })
    .join("");
  badges.querySelectorAll(".portrait").forEach((node) => {
    node.style.width = `${layout.avatar}px`;
    node.style.height = `${layout.avatar}px`;
  });
  const human = match.seats[match.localSeat];
  const humanBadge = document.getElementById("human-badge");
  humanBadge.className = `badge ${match.stage === "playing" && match.round.current === human.id ? "active" : ""}`;
  humanBadge.innerHTML = badgeHtml(human);
  humanBadge.querySelector(".portrait").style.width = `${layout.avatar}px`;
  humanBadge.querySelector(".portrait").style.height = `${layout.avatar}px`;
  placeBox(document.querySelector(".human"), layout.humanBar);
  document.getElementById("pile-space").style.width = `${layout.pileWidth + 14}px`;
  const status = statusOf();
  document.getElementById("status").innerHTML = status.action
    ? `<button class="gold compact" id="status-action">${escapeHtml(status.text)}</button>`
    : `<div class="pill ${status.turn ? "turn" : ""}">${escapeHtml(status.text)}</div>`;
  const mat = document.getElementById("mat");
  placeBox(mat, layout.mat);
  const felt = TABLES[settings.table].shades;
  mat.style.background = `radial-gradient(circle at center, ${felt[0]}, ${felt[1]} 55%, ${felt[2]})`;
  const well = (id, point, opacity) => {
    const node = document.getElementById(id);
    node.style.width = `${layout.standardCard.width}px`;
    node.style.height = `${layout.standardCard.height}px`;
    node.style.left = `${point.x - layout.mat.x - layout.standardCard.width / 2}px`;
    node.style.top = `${point.y - layout.mat.y - layout.standardCard.height / 2}px`;
    node.style.borderRadius = `${layout.standardCard.width * 0.1}px`;
    node.style.opacity = opacity;
  };
  well("deck-well", layout.deck, "1");
  well("reveal-well", layout.reveal, "0.6");
  const stock = document.getElementById("stock-label");
  stock.textContent = match.round.stock.length ? `${match.round.stock.length} left` : "Empty";
  stock.style.left = `${layout.stockLabelCenter.x - layout.mat.x}px`;
  stock.style.top = `${layout.stockLabelCenter.y - layout.mat.y}px`;
  document.getElementById("status-action")?.addEventListener("click", () => playSelected());
}

function paint() {
  if (!match) return;
  paintHud();
  const layout = metrics;
  const look = {
    showsPoints: settings.showsPoints,
    ruleMods: match.round.ruleMods,
    cardWidth: layout.card.width,
    cardHeight: layout.card.height,
  };
  const targets = targetIds();
  const hints = hintIds();
  const cards = FULL_DECK.map((card) => {
    const zone = match.zones[card.id];
    const placed = placeCard(card, zone, layout, hints);
    const glow =
      zone.kind === "layout" && targets.has(card.id)
        ? "target"
        : zone.kind === "hand" && zone.seat === match.localSeat && hints.has(card.id) && match.selected?.id !== card.id
          ? "hint"
          : "";
    const dim = zone.kind === "layout" && targets.size > 0 && !targets.has(card.id);
    return {
      id: card.id,
      rank: card.rank,
      suit: card.suit,
      ...placed,
      glow,
      dim,
      shadow: !(zone.kind === "stock" && zone.depth > 0),
      multiplier: match.round.multipliers[card.id],
    };
  });
  table.setDeck(settings.deck);
  table.setFast(settings.fast);
  table.sync(cards, look);
  paintHandMarks(layout, hints);
}

function paintHandMarks(layout, hints) {
  const marks = document.getElementById("hand-marks");
  marks.innerHTML = FULL_DECK.map((card) => {
    const factor = match.round.multipliers[card.id];
    const zone = match.zones[card.id];
    if (!factor || zone?.kind !== "hand" || zone.seat !== match.localSeat || zone.index >= zone.count - 1) return "";
    const placed = placeCard(card, zone, layout, hints);
    const label = layout.card.width * 0.55;
    const left = placed.x - (layout.card.width * placed.scale) / 2 + label * 0.34;
    const top = placed.y - (layout.card.height * placed.scale) / 2 - label * 0.36;
    return `<div class="hand-mark ${factor >= 3 ? "hot" : ""}" style="left:${left}px;top:${top}px">${factor}×</div>`;
  }).join("");
}

function placeCard(card, zone, layout, hints) {
  const placed = layout.placement(card, zone);
  const localHand = zone?.kind === "hand" && zone.seat === match.localSeat;
  if (drag && drag.id === card.id) {
    return {
      ...placed,
      x: placed.x + drag.dx,
      y: placed.y + drag.dy,
      rotation: 0,
      scale: 1.1,
      z: 1500,
      dragging: true,
    };
  }
  if (localHand && match.selected?.id === card.id) {
    return { ...placed, y: placed.y - layout.card.height * 0.3, scale: 1.06 };
  }
  if (localHand && hints.has(card.id)) {
    return { ...placed, y: placed.y - 10 };
  }
  return placed;
}

function targetIds() {
  if (!match) return new Set();
  if (match.prompt === "play" && match.selected) return new Set(captureOptions(match.round, match.selected).map((card) => card.id));
  if (match.prompt === "flip") return new Set(captureOptions(match.round, match.round.flipCard).map((card) => card.id));
  return new Set();
}

function hintIds() {
  if (!match || match.prompt !== "play" || !settings.hints) return new Set();
  return new Set(match.round.hands[match.localSeat].filter((card) => captureOptions(match.round, card).length).map((card) => card.id));
}

function stockZones(round) {
  const zones = Array.from({ length: 52 }, () => ({ kind: "stock", depth: 0 }));
  round.stock.forEach((card, depth) => {
    zones[card.id] = { kind: "stock", depth };
  });
  const dealt = [];
  const size = round.hands[0].length;
  for (let index = 0; index < size; index++) {
    for (let offset = 0; offset < round.playerCount; offset++) {
      dealt.push(round.hands[(round.current + offset) % round.playerCount][index]);
    }
  }
  dealt.push(...(round.openingCapture.length ? round.openingCapture : round.layout));
  dealt.forEach((card, order) => {
    zones[card.id] = { kind: "stock", depth: 51 - order };
  });
  return zones;
}

function fanHand(seat) {
  match.round.hands[seat].forEach((card, index) => {
    match.zones[card.id] = { kind: "hand", seat, index, count: match.round.hands[seat].length };
  });
}

function startSolo() {
  const seats = soloSeats();
  const dealer = seats.length - 1;
  const round = dealRound({ playerCount: seats.length, dealer, seed: null, ruleMods: settings.ruleMods });
  beginMatch({
    config: { ...setup },
    seats,
    localSeat: 0,
    isHost: true,
    multi: false,
    round,
    publicName: "You",
    ruleMods: settings.ruleMods,
  });
}

function beginMatch(options) {
  gen += 1;
  match = {
    ...options,
    roundNumber: 1,
    carried: Array(options.seats.length).fill(0),
    shown: Array(options.seats.length).fill(0),
    zones: stockZones(options.round),
    slots: [],
    stage: "dealing",
    prompt: "none",
    selected: null,
    thinking: null,
    notice: null,
    inbox: [],
    waiter: null,
    queuedDeal: null,
    againWaiting: false,
  };
  show("game");
  paint();
  const token = gen;
  run(token, async () => {
    await dealCards(token);
    await advance(token);
  });
}

async function run(token, work) {
  try {
    await work();
  } catch (error) {
    if (token !== gen) return;
    if (match?.multi) abandon("The table got out of step.");
    else console.error(error);
  }
}

async function dealCards(token) {
  Sound.deal();
  await sleep(0.7);
  if (token !== gen) return;
  const size = match.round.hands[0].length;
  const leader = match.round.current;
  for (let index = 0; index < size; index++) {
    for (let offset = 0; offset < match.seats.length; offset++) {
      const seat = (leader + offset) % match.seats.length;
      const card = match.round.hands[seat][index];
      match.zones[card.id] = { kind: "hand", seat, index, count: size };
      paint();
      await sleep(0.05);
      if (token !== gen) return;
    }
  }
  await sleep(0.3);
  const opening = match.round.openingCapture.length ? match.round.openingCapture : match.round.layout;
  for (const card of opening) {
    match.slots.push(card);
    match.zones[card.id] = { kind: "layout", slot: match.slots.length - 1 };
    Sound.place();
    paint();
    await sleep(0.14);
    if (token !== gen) return;
  }
  await sleep(0.4);
  if (match.round.openingCapture.length) {
    const scored = matchScore(match.round.openingCapture, match.round.multipliers, match.round.ruleMods);
    await sleep(0.5);
    await collect(token, match.round.openingCapture, match.round.dealer, 0, scored.points, scored.multiplier);
  }
  match.stage = "playing";
  paint();
}

async function advance(token) {
  while (token === gen && match) {
    if (match.notice) return;
    const seat = match.round.current;
    if (match.round.phase === "finished") {
      await finishRound(token);
      return;
    }
    if (match.round.phase === "playing") {
      if (seat === match.localSeat) {
        match.prompt = "play";
        paint();
        return;
      }
      const move = match.multi ? await remotePlay(token) : await think(token, seat);
      if (token !== gen || !move) return;
      await perform(token, move);
      continue;
    }
    if (match.round.phase === "flipping") {
      await flipNow(token);
      continue;
    }
    const card = match.round.flipCard;
    const options = captureOptions(match.round, card);
    if (needsChoice(match.round, card, options) && seat === match.localSeat) {
      match.prompt = "flip";
      paint();
      return;
    }
    let target;
    if (!needsChoice(match.round, card, options)) target = bestTarget(match.round, card);
    else if (match.multi) target = await remoteFlip(token);
    else {
      const rng = new Seeded(BigInt(Date.now()));
      target = chooseFlipTarget(options, card, observation(match.round, seat).multipliers, match.round.ruleMods, match.config.difficulty, rng);
    }
    if (token !== gen) return;
    await resolveNow(token, target);
  }
}

async function think(token, seat) {
  match.thinking = seat;
  paint();
  await sleep(0.05);
  const rng = new Seeded(BigInt(Date.now()) + BigInt(seat));
  const move = chooseMove(observation(match.round, seat), match.config.difficulty, rng);
  await sleep(0.7);
  if (token !== gen) return null;
  return move;
}

async function perform(token, move) {
  const seat = match.round.current;
  const capture = playCard(match.round, move.card, move.target);
  match.selected = null;
  match.thinking = null;
  match.prompt = "none";
  fanHand(seat);
  paint();
  await settle(token, move.card, capture, move.target, seat);
}

async function flipNow(token) {
  const card = flipStock(match.round);
  match.zones[card.id] = { kind: "reveal" };
  Sound.place();
  paint();
  await sleep(0.85);
}

async function resolveNow(token, target) {
  const card = match.round.flipCard;
  const seat = match.round.current;
  const capture = resolveFlip(match.round, target);
  match.prompt = "none";
  await settle(token, card, capture, target, seat);
}

async function settle(token, card, capture, target, seat) {
  if (!capture) {
    let slot = match.slots.findIndex((item) => item == null);
    if (slot < 0) {
      match.slots.push(card);
      slot = match.slots.length - 1;
    } else match.slots[slot] = card;
    match.zones[card.id] = { kind: "layout", slot };
    Sound.place();
    paint();
    await sleep(0.5);
    return;
  }
  const slot = Math.max(0, match.slots.findIndex((item) => item && item.id === (target || capture.taken[0]).id));
  match.zones[card.id] = { kind: "striking", slot };
  paint();
  await sleep(0.8);
  await collect(token, [card, ...capture.taken], seat, slot, capture.points, capture.multiplier);
}

async function collect(token, cards, seat, slot, points, multiplier) {
  if (multiplier > 1 && points > 0) {
    Sound.multiplier();
    showFx(slot, `×${multiplier}`, true);
    await sleep(0.66);
  }
  const first = match.round.captured[seat].length - cards.length;
  Sound.capture();
  cards.forEach((card, offset) => {
    const held = match.slots.findIndex((item) => item && item.id === card.id);
    if (held >= 0) match.slots[held] = null;
    match.zones[card.id] = { kind: "pile", seat, index: Math.max(0, first + offset) };
  });
  while (match.slots.length && match.slots[match.slots.length - 1] == null) match.slots.pop();
  paint();
  if (points > 0) showFx(slot, `+${points}`, multiplier > 1);
  await sleep(multiplier > 1 ? 1.15 : 0.5);
  if (token !== gen) return;
  match.shown[seat] = match.round.awarded[seat];
  paint();
  await sleep(0.2);
}

function showFx(slot, text, big) {
  const layout = metrics || currentMetrics();
  const spot = layout.slotCenter(slot);
  const node = document.createElement("div");
  node.className = `pop ${big ? "big" : ""}`;
  node.textContent = text;
  node.style.left = `${spot.x}px`;
  node.style.top = `${spot.y}px`;
  document.getElementById("fx").appendChild(node);
  setTimeout(() => node.remove(), 1300);
}

async function finishRound(token) {
  await sleep(0.6);
  if (token !== gen) return;
  const last = match.roundNumber >= match.config.rounds;
  match.thinking = null;
  match.stage = last ? "matchOver" : "roundOver";
  if (!match.multi && last) {
    const record = JSON.parse(localStorage.getItem(`record.${match.config.difficulty}`) || '{"played":0,"won":0}');
    record.played += 1;
    if (humanWon()) record.won += 1;
    localStorage.setItem(`record.${match.config.difficulty}`, JSON.stringify(record));
  }
  Sound.finish(humanWon() || leaders().some((seat) => seat.local));
  paint();
  showSummary();
  if (match.notice) return;
  if (match.queuedDeal) {
    const deal = match.queuedDeal;
    match.queuedDeal = null;
    installDeal(deal);
    return;
  }
  if (match.againWaiting && match.isHost) {
    match.againWaiting = false;
    hostDeal(last);
  }
}

function leaders() {
  const last = match.stage === "matchOver";
  const scores = match.seats.map((seat) => (last ? match.carried[seat.id] + match.round.awarded[seat.id] : match.round.awarded[seat.id]));
  const best = Math.max(...scores);
  return match.seats.filter((seat, index) => scores[index] === best);
}

function humanWon() {
  return match.stage === "matchOver" && leaders().length === 1 && leaders()[0].local;
}

function showSummary() {
  const last = match.stage === "matchOver";
  const lead = leaders();
  const names = lead.map((seat) => (seat.local ? "You" : seat.name)).join(" and ");
  const headline = lead.length > 1 ? `${names} tie ${last ? "the match" : `round ${match.roundNumber}`}` : lead[0].local ? (last ? "You win!" : `You take round ${match.roundNumber}`) : last ? `${lead[0].name} wins` : `${lead[0].name} takes round ${match.roundNumber}`;
  const pot = Math.max(match.round.ruleMods ? 243 : 218, match.round.awarded.reduce((sum, value) => sum + value, 0));
  const rows = match.seats
    .map((seat) => ({
      seat,
      roundPoints: match.round.awarded[seat.id],
      total: match.carried[seat.id] + match.round.awarded[seat.id],
    }))
    .sort((a, b) => b.total - a.total || b.roundPoints - a.roundPoints);
  document.getElementById("summary").classList.remove("hidden");
  document.getElementById("summary").innerHTML = `
    <div class="card">
      <h2>${escapeHtml(headline)}</h2>
      ${rows
        .map(
          (row) => `<div class="standing ${lead.some((seat) => seat.id === row.seat.id) ? "lead" : ""}">
            <img alt="" src="${frogDataUrl(row.seat.frog)}">
            <div class="grow"><div>${escapeHtml(row.seat.name)}</div><div class="bar"><i style="width:${(row.roundPoints / pot) * 100}%"></i></div></div>
            <div><b>${row.total}</b>${match.config.rounds > 1 ? `<div class="tot">+${row.roundPoints} this round</div>` : ""}</div>
          </div>`
        )
        .join("")}
      ${
        last
          ? `<button class="gold" id="again">Play again</button><button class="ghost" id="to-menu">Back to menu</button>`
          : `<button class="gold" id="next-round">Deal round ${match.roundNumber + 1}</button>`
      }
    </div>`;
  document.getElementById("again")?.addEventListener("click", rematch);
  document.getElementById("to-menu")?.addEventListener("click", exitMatch);
  document.getElementById("next-round")?.addEventListener("click", nextRound);
}

function hideSummary() {
  document.getElementById("summary").classList.add("hidden");
  document.getElementById("summary").innerHTML = "";
}

function nextRound() {
  if (!match) return;
  if (match.multi) {
    if (match.isHost) hostDeal(match.stage === "matchOver");
    else net.send({ type: "again" });
    return;
  }
  if (match.stage !== "roundOver") return;
  const number = match.roundNumber + 1;
  const dealer = (match.seats.length - 1 + number - 1) % match.seats.length;
  const next = dealRound({ playerCount: match.seats.length, dealer, seed: null, ruleMods: settings.ruleMods });
  install(next, number, false);
}

function rematch() {
  if (match?.multi) nextRound();
  else startSolo();
}

function hostDeal(reset) {
  const number = reset ? 1 : match.roundNumber + 1;
  const dealer = (match.seats.length - 1 + number - 1) % match.seats.length;
  const deal = { seed: randomSeed(), round: number, dealer, ruleMods: match.ruleMods };
  net.send({ type: "deal", ...deal });
  installDeal(deal);
}

function installDeal(deal) {
  const next = dealRound({
    playerCount: match.seats.length,
    dealer: deal.dealer,
    seed: BigInt(deal.seed),
    ruleMods: deal.ruleMods,
  });
  install(next, deal.round, deal.round === 1);
}

function install(next, number, resetTotals) {
  if (resetTotals) match.carried = Array(match.seats.length).fill(0);
  else match.carried = match.carried.map((total, seat) => total + match.round.awarded[seat]);
  match.roundNumber = number;
  match.round = next;
  match.zones = stockZones(next);
  match.slots = [];
  match.shown = Array(match.seats.length).fill(0);
  match.selected = null;
  match.prompt = "none";
  match.thinking = null;
  match.notice = null;
  match.stage = "dealing";
  hideSummary();
  paint();
  const token = ++gen;
  run(token, async () => {
    await dealCards(token);
    await advance(token);
  });
}

function canPlay(card) {
  return match?.prompt === "play" && match.round.hands[match.localSeat].some((item) => item.id === card.id);
}

function tapHand(card) {
  if (!canPlay(card)) return;
  if (match.selected?.id === card.id) playSelected();
  else {
    match.selected = card;
    Sound.select();
    paint();
  }
}

function playSelected() {
  if (match?.selected) playIfUnambiguous(match.selected);
}

function playIfUnambiguous(card) {
  if (!canPlay(card)) return;
  const options = captureOptions(match.round, card);
  if (needsChoice(match.round, card, options)) {
    match.selected = card;
    paint();
  } else submit({ card, target: bestTarget(match.round, card) });
}

function playCapture(card, target) {
  if (!canPlay(card) || !captureOptions(match.round, card).some((item) => item.id === target.id)) return;
  submit({ card, target });
}

function tapTable(card) {
  if (match.prompt === "play") {
    if (match.selected && captureOptions(match.round, match.selected).some((item) => item.id === card.id)) {
      submit({ card: match.selected, target: card });
    } else {
      match.selected = null;
      paint();
    }
    return;
  }
  if (match.prompt === "flip") {
    const options = captureOptions(match.round, match.round.flipCard);
    if (!options.some((item) => item.id === card.id)) return;
    match.prompt = "none";
    if (match.multi) net.send({ type: "flip", target: card.id });
    const token = gen;
    run(token, async () => {
      await resolveNow(token, card);
      await advance(token);
    });
  }
}

function submit(move) {
  if (match.prompt !== "play") return;
  match.prompt = "none";
  if (match.multi) net.send({ type: "play", card: move.card.id, target: move.target?.id ?? null });
  const token = gen;
  run(token, async () => {
    await perform(token, move);
    await advance(token);
  });
}

function receive(message) {
  if (!match) {
    lobbyReceive(message);
    return;
  }
  if (message.type === "play" || message.type === "flip") {
    if (match.waiter && match.waiter.matches(message)) {
      const waiter = match.waiter;
      match.waiter = null;
      waiter.resolve(message);
    } else match.inbox.push(message);
    return;
  }
  if (message.type === "deal") {
    if (match.notice) return;
    if (match.stage === "roundOver" || match.stage === "matchOver") installDeal(message);
    else match.queuedDeal = message;
    return;
  }
  if (message.type === "again") {
    if (!match.isHost || match.notice) return;
    if (match.stage === "roundOver" || match.stage === "matchOver") hostDeal(match.stage === "matchOver");
    else if (match.round.phase === "finished") match.againWaiting = true;
    return;
  }
  if (message.type === "leave") abandon(`${message.name} left the table`);
}

function waitFor(matches) {
  const index = match.inbox.findIndex(matches);
  if (index >= 0) return Promise.resolve(match.inbox.splice(index, 1)[0]);
  return new Promise((resolve, reject) => {
    match.waiter = { matches, resolve, reject };
  });
}

async function remotePlay() {
  const message = await waitFor((item) => item.type === "play");
  return { card: cardFromId(message.card), target: message.target == null ? null : cardFromId(message.target) };
}

async function remoteFlip() {
  const message = await waitFor((item) => item.type === "flip");
  return message.target == null ? null : cardFromId(message.target);
}

function abandon(reason) {
  if (!match || match.notice) return;
  match.notice = reason;
  match.waiter?.reject(new Error(reason));
  match.waiter = null;
  gen += 1;
  paint();
}

async function exitMatch() {
  gen += 1;
  hideSummary();
  closeSheet();
  if (match?.multi) {
    await net.send({ type: "leave", name: match.publicName }).catch(() => {});
    await net.leave();
  }
  match = null;
  show("menu");
  renderMenu();
}

function openLobby(kind) {
  lobby = { kind, phase: "choose", status: kind === "online" ? "This browser table uses the same Wi-Fi as Play nearby." : "Play with people on the same Wi-Fi.", players: [], tables: [], poll: null };
  show("lobby");
  renderLobby();
  net.tables().catch(() => {
    if (!lobby) return;
    lobby.phase = "offline";
    lobby.status = "Wi-Fi tables need the game server running on this network. Solo play works on this page.";
    renderLobby();
  });
}

function renderLobby() {
  document.getElementById("lobby-status").textContent = lobby.status;
  const body = document.getElementById("lobby-body");
  if (lobby.phase === "offline") {
    body.innerHTML = "";
    return;
  }
  if (lobby.phase === "choose") {
    body.innerHTML = `
      <input class="name-field" id="lobby-name" maxlength="40" placeholder="Your name" value="${escapeHtml(settings.name)}">
      <p class="blurb">Others at the table see ${escapeHtml(displayName())}.</p>
      <button class="gold" id="host-table">Host a table</button>
      <button class="ghost" id="join-table">Join a table</button>`;
    document.getElementById("lobby-name").addEventListener("change", (event) => {
      settings.name = event.target.value.slice(0, 40);
      saveSettings();
      renderLobby();
    });
    document.getElementById("host-table").onclick = hostTable;
    document.getElementById("join-table").onclick = browseTables;
    return;
  }
  if (lobby.phase === "hosting" || lobby.phase === "waiting") {
    body.innerHTML = `${playerList()}${
      lobby.phase === "hosting"
        ? `<button class="gold" id="start-table" ${lobby.players.length < 2 ? "disabled" : ""}>Start the table</button>`
        : `<p class="blurb">Waiting for the host to deal…</p>`
    }`;
    document.getElementById("start-table")?.addEventListener("click", startTable);
    return;
  }
  body.innerHTML = lobby.tables.length
    ? lobby.tables.map((item) => `<button class="gold" data-join="${item.id}">${escapeHtml(item.host)} · ${item.players}</button>`).join("")
    : `<p class="blurb">Looking for a table…</p>`;
  body.querySelectorAll("[data-join]").forEach((button) => {
    button.onclick = () => joinTable(button.dataset.join);
  });
}

function playerList() {
  if (!lobby.players.length) return `<p class="blurb">No one else yet</p>`;
  return lobby.players
    .map(
      (player, index) => `<div class="lobby-player"><img alt="" src="${frogDataUrl(FROGS[index % 4])}"><strong>${escapeHtml(player.name)}${index === 0 ? " · host" : ""}</strong></div>`
    )
    .join("");
}

async function hostTable() {
  settings.name = document.getElementById("lobby-name")?.value.slice(0, 40) || settings.name;
  saveSettings();
  try {
    lobby.players = await net.host(displayName());
  } catch (error) {
    lobby.status = error.message;
    renderLobby();
    return;
  }
  lobby.phase = "hosting";
  lobby.status = "Others on this Wi-Fi can join your table.";
  wireNet();
  renderLobby();
}

async function browseTables() {
  lobby.phase = "browsing";
  lobby.status = "Looking for a table…";
  wireNet();
  renderLobby();
  let shown = "";
  const poll = async () => {
    if (!lobby || lobby.phase !== "browsing") return;
    try {
      lobby.tables = await net.tables();
    } catch (error) {
      lobby.status = error.message;
      renderLobby();
      return;
    }
    lobby.status = lobby.tables.length ? "Tap a table to join it." : "Looking for a table…";
    const next = JSON.stringify(lobby.tables) + lobby.status;
    if (next !== shown) {
      shown = next;
      renderLobby();
    }
    lobby.poll = setTimeout(poll, 1200);
  };
  poll();
}

async function joinTable(id) {
  clearTimeout(lobby.poll);
  lobby.players = await net.join(id, displayName());
  lobby.phase = "waiting";
  lobby.status = "Waiting for the host to deal…";
  renderLobby();
}

function wireNet() {
  net.onPlayers((players) => {
    if (!lobby) return;
    lobby.players = players;
    renderLobby();
  });
  net.onMessage(receive);
  net.onDrop(() => {
    if (match) abandon("The table closed.");
    else if (lobby) {
      lobby.status = "The table closed.";
      renderLobby();
    }
  });
}

async function startTable() {
  if (lobby.players.length < 2) return;
  const people = lobby.players;
  const seed = randomSeed();
  const dealer = people.length - 1;
  await net.send({ type: "roster", people, rounds: setup.rounds });
  await net.send({ type: "deal", seed, round: 1, dealer, ruleMods: settings.ruleMods });
  openShared(people, seed, dealer, settings.ruleMods, setup.rounds);
}

function lobbyReceive(message) {
  if (!lobby) return;
  if (message.type === "roster") {
    lobby.roster = message.people;
    lobby.rounds = message.rounds;
    lobby.players = message.people;
    lobby.phase = "waiting";
    lobby.status = "Waiting for the host to deal…";
    renderLobby();
    openIfReady();
  } else if (message.type === "deal" && message.round === 1) {
    lobby.opening = message;
    openIfReady();
  } else if (message.type === "leave") {
    lobby.status = `${message.name} left the table.`;
    renderLobby();
  }
}

function openIfReady() {
  if (!lobby?.roster || !lobby.opening) return;
  openShared(lobby.roster, lobby.opening.seed, lobby.opening.dealer, lobby.opening.ruleMods, lobby.rounds);
}

function openShared(people, seed, dealer, ruleMods, rounds) {
  const local = people.findIndex((person) => person.token === net.token);
  if (local < 0) return;
  lobby = null;
  const seats = peopleSeats(people, local);
  const round = dealRound({ playerCount: seats.length, dealer, seed: BigInt(seed), ruleMods });
  beginMatch({
    config: { opponents: seats.length - 1, difficulty: "medium", rounds },
    seats,
    localSeat: local,
    isHost: local === 0,
    multi: true,
    round,
    publicName: displayName(),
    ruleMods,
  });
}

async function closeLobby() {
  clearTimeout(lobby?.poll);
  lobby = null;
  await net.leave();
  show("menu");
  renderMenu();
}

function onPointer(event) {
  if (!match || screen !== "game") return;
  if (event.target.closest("button")) return;
  const id = table.pick(event.clientX, event.clientY);
  if (id == null) {
    if (match.selected) {
      match.selected = null;
      paint();
    }
    return;
  }
  const card = cardFromId(id);
  const zone = match.zones[id];
  if (zone.kind === "hand" && zone.seat === match.localSeat) tapHand(card);
  else if (zone.kind === "layout") tapTable(card);
  else if (zone.kind === "pile") openSheet(capturedHtml(zone.seat));
}

stage.addEventListener("pointerdown", (event) => {
  if (!match || match.prompt !== "play") return;
  if (event.target.closest("button")) return;
  const id = table.pick(event.clientX, event.clientY);
  const zone = id == null ? null : match.zones[id];
  if (zone?.kind === "hand" && zone.seat === match.localSeat && canPlay(cardFromId(id))) {
    event.preventDefault();
    drag = { id, pointerId: event.pointerId, dx: 0, dy: 0, startX: event.clientX, startY: event.clientY, moved: false };
    stage.setPointerCapture(event.pointerId);
  }
});

stage.addEventListener("pointermove", (event) => {
  if (!drag || event.pointerId !== drag.pointerId) return;
  event.preventDefault();
  drag.dx = event.clientX - drag.startX;
  drag.dy = event.clientY - drag.startY;
  if (Math.hypot(drag.dx, drag.dy) > 8) {
    drag.moved = true;
    match.selected = cardFromId(drag.id);
  }
  if (drag.moved) paint();
});

function finishDrag(event) {
  if (!drag || (event.pointerId != null && event.pointerId !== drag.pointerId)) {
    if (!drag && event.type === "pointerup") onPointer(event);
    return;
  }
  const held = drag;
  drag = null;
  if (event.type === "pointercancel") {
    paint();
    return;
  }
  if (!held.moved) {
    tapHand(cardFromId(held.id));
    return;
  }
  const card = cardFromId(held.id);
  const layout = metrics || currentMetrics();
  const stageRect = stage.getBoundingClientRect();
  const dropY = event.clientY - stageRect.top;
  if (dropY >= layout.humanBar.y) {
    paint();
    return;
  }
  const reach = layout.card.height * 0.75;
  const nearest = captureOptions(match.round, card)
    .map((option) => {
      const slot = match.slots.findIndex((item) => item && item.id === option.id);
      if (slot < 0) return null;
      const center = layout.slotCenter(slot);
      const distance = Math.hypot(center.x - (event.clientX - stageRect.left), center.y - dropY);
      return { card: option, distance };
    })
    .filter((item) => item && item.distance < reach)
    .sort((a, b) => a.distance - b.distance)[0];
  if (nearest) playCapture(card, nearest.card);
  else playIfUnambiguous(card);
}

stage.addEventListener("pointerup", finishDrag);
stage.addEventListener("pointercancel", finishDrag);

document.getElementById("deal").onclick = startSolo;
document.getElementById("nearby").onclick = () => openLobby("nearby");
document.getElementById("online").onclick = () => openLobby("online");
document.getElementById("open-rules").onclick = () => openSheet(rulesHtml());
document.getElementById("open-settings").onclick = () => {
  openSheet(settingsHtml());
  bindSettings();
};
document.getElementById("game-rules").onclick = () => openSheet(rulesHtml());
document.getElementById("game-settings").onclick = () => {
  openSheet(settingsHtml());
  bindSettings();
};
document.getElementById("leave").onclick = () => {
  if (match?.stage === "matchOver") exitMatch();
  else if (confirm("Leave this match? The match will not be saved.")) exitMatch();
};
document.getElementById("lobby-cancel").onclick = closeLobby;
document.getElementById("human-badge").onclick = () => match && openSheet(capturedHtml(match.localSeat));
document.getElementById("badges").onclick = (event) => {
  const button = event.target.closest("[data-seat]");
  if (button && match) openSheet(capturedHtml(Number(button.dataset.seat)));
};
document.getElementById("menu").onclick = (event) => {
  const button = event.target.closest("button");
  if (!button) return;
  if (button.dataset.opponents) setup.opponents = Number(button.dataset.opponents);
  if (button.dataset.difficulty) setup.difficulty = button.dataset.difficulty;
  if (button.dataset.rounds) setup.rounds = Number(button.dataset.rounds);
  if (button.dataset.deck) settings.deck = button.dataset.deck;
  if (button.dataset.felt) settings.table = button.dataset.felt;
  saveSetup();
  saveSettings();
  renderMenu();
};
document.getElementById("sheet").addEventListener("click", (event) => {
  if (event.target.id === "sheet") closeSheet();
});

window.addEventListener("resize", () => {
  pond.resize();
  if (match) paint();
});
saveSettings();
pond.resize();
show("menu");
renderMenu();
