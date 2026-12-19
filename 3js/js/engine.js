/** Rules of Gob Dum Gob Dang. Mirrors GobEngine so a shared seed deals the same round on every screen. */

export const SUITS = ["spades", "hearts", "clubs", "diamonds"];
export const SUIT_SYMBOL = { spades: "♠", hearts: "♥", clubs: "♣", diamonds: "♦" };

export function isBlack(suit) {
  return suit === "spades" || suit === "clubs";
}

export function cardId(rank, suit) {
  return SUITS.indexOf(suit) * 13 + rank - 1;
}

export function cardFromId(id) {
  if (id < 0 || id > 51) return null;
  return { rank: (id % 13) + 1, suit: SUITS[Math.floor(id / 13)], id };
}

export function rankLabel(rank) {
  if (rank === 1) return "A";
  if (rank === 11) return "J";
  if (rank === 12) return "Q";
  if (rank === 13) return "K";
  return String(rank);
}

export function cardLabel(card) {
  return rankLabel(card.rank) + SUIT_SYMBOL[card.suit];
}

export function pointsOf(card, ruleMods) {
  if (!isBlack(card.suit)) return 0;
  if (card.rank === 1) {
    if (card.suit === "spades") return 50;
    return ruleMods ? 25 : 0;
  }
  if (card.rank >= 2 && card.rank <= 9) return card.rank;
  return 10;
}

export function captures(card, other) {
  if (card.rank >= 10 || other.rank >= 10) return card.rank === other.rank;
  return card.rank + other.rank === 10;
}

export function pairsWithOwnRank(card) {
  return card.rank === 5 || card.rank >= 10;
}

export const FULL_DECK = SUITS.flatMap((suit) =>
  Array.from({ length: 13 }, (_, index) => {
    const rank = index + 1;
    return { rank, suit, id: cardId(rank, suit) };
  })
);

export function handSize(playerCount) {
  return 24 / playerCount;
}

/** SplitMix64, same recurrence as the Swift engine. */
export class Seeded {
  constructor(seed) {
    this.state = BigInt(seed) & 0xffffffffffffffffn;
  }

  next() {
    this.state = (this.state + 0x9e3779b97f4a7c15n) & 0xffffffffffffffffn;
    let z = this.state;
    z = ((z ^ (z >> 30n)) * 0xbf58476d1ce4e5b9n) & 0xffffffffffffffffn;
    z = ((z ^ (z >> 27n)) * 0x94d049bb133111ebn) & 0xffffffffffffffffn;
    return z ^ (z >> 31n);
  }

  /** Uniform integer in 0...maxInclusive. */
  int(maxInclusive) {
    const span = BigInt(maxInclusive) + 1n;
    const limit = (0xffffffffffffffffn / span) * span;
    let value = this.next();
    while (value >= limit) value = this.next();
    return Number(value % span);
  }
}

export function shuffle(items, rng) {
  const copy = items.slice();
  for (let i = copy.length - 1; i > 0; i--) {
    const j = rng.int(i);
    [copy[i], copy[j]] = [copy[j], copy[i]];
  }
  return copy;
}

function handOrder(a, b) {
  return a.rank !== b.rank ? a.rank - b.rank : SUITS.indexOf(a.suit) - SUITS.indexOf(b.suit);
}

export function matchScore(cards, multipliers, ruleMods) {
  const multiplier = ruleMods ? cards.reduce((product, card) => product * (multipliers[card.id] ?? 1), 1) : 1;
  const base = cards.reduce((sum, card) => sum + pointsOf(card, ruleMods), 0);
  return { points: base * multiplier, multiplier };
}

export function dealRound({ playerCount, dealer, seed, ruleMods }) {
  const rng = seed == null ? null : new Seeded(seed);
  const random = () => (rng ? rng : { int: (max) => Math.floor(Math.random() * (max + 1)) });
  const deck = shuffle(FULL_DECK, random());
  const multipliers = {};
  if (ruleMods) {
    const order = shuffle(deck.map((_, index) => index), random());
    order.slice(0, 3).forEach((index) => { multipliers[deck[index].id] = 2; });
    order.slice(3, 6).forEach((index) => { multipliers[deck[index].id] = 3; });
  }

  const size = handSize(playerCount);
  const first = (dealer + 1) % playerCount;
  const hands = Array.from({ length: playerCount }, () => []);
  for (let index = 0; index < size * playerCount; index++) {
    hands[(first + index) % playerCount].push(deck[index]);
  }
  const dealt = size * playerCount;
  let layout = deck.slice(dealt, dealt + 4);
  const captured = Array.from({ length: playerCount }, () => []);
  let openingCapture = [];
  if (layout.length === 4 && pairsWithOwnRank(layout[0]) && layout.every((card) => card.rank === layout[0].rank)) {
    openingCapture = layout;
    captured[dealer] = layout.slice();
    layout = [];
  }
  const awarded = Array(playerCount).fill(0);
  if (openingCapture.length) {
    awarded[dealer] = matchScore(openingCapture, multipliers, ruleMods).points;
  }
  return {
    playerCount,
    dealer,
    hands: hands.map((hand) => hand.slice().sort(handOrder)),
    layout,
    stock: deck.slice(dealt + 4).reverse(),
    captured,
    current: first,
    phase: "playing",
    flipCard: null,
    openingCapture,
    multipliers: ruleMods ? multipliers : {},
    ruleMods,
    awarded,
  };
}

export function captureOptions(round, card) {
  return round.layout.filter((table) => captures(card, table));
}

export function bestTarget(round, card) {
  let best = null;
  let bestPoints = -Infinity;
  for (const candidate of round.layout) {
    if (!captures(card, candidate)) continue;
    const points = matchScore([card, candidate], round.multipliers, round.ruleMods).points;
    if (!best || points > bestPoints) {
      best = candidate;
      bestPoints = points;
    }
  }
  return best;
}

export function cardsTaken(round, card, target) {
  const options = captureOptions(round, card);
  return pairsWithOwnRank(card) && options.length === 3 ? options : [target];
}

export function needsChoice(round, card, options) {
  if (options.length <= 1) return false;
  if (pairsWithOwnRank(card) && options.length === 3) return false;
  return new Set(options.map((option) => matchScore([card, option], round.multipliers, round.ruleMods).points)).size > 1;
}

function validate(round, card, target) {
  const options = captureOptions(round, card);
  if (target) {
    if (!options.some((option) => option.id === target.id)) throw new Error("invalidTarget");
  } else if (options.length) {
    throw new Error("captureRequired");
  }
}

function place(round, card, target) {
  if (!target) {
    round.layout.push(card);
    return null;
  }
  const taken = cardsTaken(round, card, target);
  const takenIds = new Set(taken.map((item) => item.id));
  round.layout = round.layout.filter((item) => !takenIds.has(item.id));
  round.captured[round.current].push(card, ...taken);
  const match = matchScore([card, ...taken], round.multipliers, round.ruleMods);
  round.awarded[round.current] += match.points;
  return { player: round.current, card, taken, multiplier: match.multiplier, points: match.points };
}

export function playCard(round, card, target) {
  if (round.phase !== "playing") throw new Error("wrongPhase");
  const index = round.hands[round.current].findIndex((item) => item.id === card.id);
  if (index < 0) throw new Error("cardNotInHand");
  validate(round, card, target);
  round.hands[round.current].splice(index, 1);
  const capture = place(round, card, target);
  round.phase = "flipping";
  return capture;
}

export function flipStock(round) {
  if (round.phase !== "flipping" || !round.stock.length) throw new Error("wrongPhase");
  const card = round.stock.pop();
  round.phase = "resolvingFlip";
  round.flipCard = card;
  return card;
}

export function resolveFlip(round, target) {
  if (round.phase !== "resolvingFlip" || !round.flipCard) throw new Error("wrongPhase");
  const card = round.flipCard;
  validate(round, card, target);
  const capture = place(round, card, target);
  round.flipCard = null;
  round.current = (round.current + 1) % round.playerCount;
  round.phase = round.hands[round.current].length === 0 ? "finished" : "playing";
  return capture;
}

export function observation(round, player) {
  const visible = new Set(round.hands[player].map((card) => card.id));
  round.layout.forEach((card) => visible.add(card.id));
  round.captured.forEach((pile) => pile.forEach((card) => visible.add(card.id)));
  if (round.flipCard) visible.add(round.flipCard.id);
  const shown = {};
  const hidden = [];
  for (const [id, factor] of Object.entries(round.multipliers)) {
    if (visible.has(Number(id))) shown[id] = factor;
    else hidden.push(factor);
  }
  return {
    player,
    playerCount: round.playerCount,
    dealer: round.dealer,
    hand: round.hands[player].slice(),
    layout: round.layout.slice(),
    captured: round.captured.map((pile) => pile.slice()),
    handCounts: round.hands.map((hand) => hand.length),
    unseen: FULL_DECK.filter((card) => !visible.has(card.id)),
    scores: round.awarded.slice(),
    multipliers: shown,
    hiddenMultipliers: hidden,
    ruleMods: round.ruleMods,
  };
}

export function legalMoves(view) {
  return view.hand.flatMap((card) => {
    const options = view.layout.filter((table) => captures(card, table));
    return options.length ? options.map((target) => ({ card, target })) : [{ card, target: null }];
  });
}

export function determinize(view, rng) {
  const pool = shuffle(view.unseen, rng);
  const hands = Array.from({ length: view.playerCount }, () => []);
  hands[view.player] = view.hand.slice();
  for (let other = 0; other < view.playerCount; other++) {
    if (other === view.player) continue;
    hands[other] = pool.splice(pool.length - view.handCounts[other], view.handCounts[other]);
  }
  const assigned = { ...view.multipliers };
  const visible = new Set([...view.hand, ...view.layout].map((card) => card.id));
  const carriers = shuffle(
    hands.flat().concat(pool).filter((card) => assigned[card.id] == null && !visible.has(card.id)),
    rng
  );
  const marks = shuffle(view.hiddenMultipliers, rng);
  carriers.slice(0, marks.length).forEach((card, index) => {
    assigned[card.id] = marks[index];
  });
  return {
    playerCount: view.playerCount,
    dealer: view.dealer,
    hands,
    layout: view.layout.slice(),
    stock: pool,
    captured: view.captured.map((pile) => pile.slice()),
    current: view.player,
    phase: "playing",
    flipCard: null,
    openingCapture: [],
    multipliers: assigned,
    ruleMods: view.ruleMods,
    awarded: view.scores.slice(),
  };
}

export function cloneRound(round) {
  return {
    ...round,
    hands: round.hands.map((hand) => hand.slice()),
    layout: round.layout.slice(),
    stock: round.stock.slice(),
    captured: round.captured.map((pile) => pile.slice()),
    openingCapture: round.openingCapture.slice(),
    multipliers: { ...round.multipliers },
    awarded: round.awarded.slice(),
    flipCard: round.flipCard,
  };
}
