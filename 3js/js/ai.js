import {
  bestTarget,
  captureOptions,
  cardsTaken,
  cloneRound,
  determinize,
  flipStock,
  legalMoves,
  matchScore,
  pairsWithOwnRank,
  playCard,
  pointsOf,
  resolveFlip,
} from "./engine.js";

const CAPTURE_BONUS = 1000;

function pick(items, rng) {
  return items[rng.int(items.length - 1)];
}

function bestMove(card, layout, multipliers, ruleMods) {
  const fake = { layout, multipliers, ruleMods };
  return { card, target: bestTarget(fake, card) };
}

function immediateValue(card, layout, multipliers, ruleMods) {
  const options = layout.filter((table) => card.rank && capturesSafe(card, table));
  const move = bestMove(card, layout, multipliers, ruleMods);
  if (!move.target) {
    const penalty = pointsOf(card, ruleMods);
    return -(ruleMods ? penalty * (multipliers[card.id] ?? 1) : penalty);
  }
  const sweep = pairsWithOwnRank(card) && options.length === 3;
  const taken = sweep ? options : [move.target];
  return CAPTURE_BONUS + matchScore([card, ...taken], multipliers, ruleMods).points;
}

function capturesSafe(card, other) {
  if (card.rank >= 10 || other.rank >= 10) return card.rank === other.rank;
  return card.rank + other.rank === 10;
}

function greedyMove(view, rng) {
  const scored = view.hand.map((card) => ({
    move: bestMove(card, view.layout, view.multipliers, view.ruleMods),
    value: immediateValue(card, view.layout, view.multipliers, view.ruleMods),
  }));
  const best = Math.max(...scored.map((item) => item.value));
  if (best < CAPTURE_BONUS) return pick(scored, rng).move;
  return pick(scored.filter((item) => item.value === best), rng).move;
}

function rolloutMove(hand, layout, multipliers, ruleMods) {
  let bestCard = hand[0];
  let bestValue = -Infinity;
  for (const card of hand) {
    const value = immediateValue(card, layout, multipliers, ruleMods);
    if (value > bestValue) {
      bestValue = value;
      bestCard = card;
    }
  }
  return bestMove(bestCard, layout, multipliers, ruleMods);
}

function playOut(state) {
  while (state.phase !== "finished") {
    if (state.phase === "playing") {
      const move = rolloutMove(state.hands[state.current], state.layout, state.multipliers, state.ruleMods);
      playCard(state, move.card, move.target);
    } else if (state.phase === "flipping") {
      flipStock(state);
    } else {
      const card = state.flipCard;
      resolveFlip(state, bestTarget(state, card));
    }
  }
}

function lead(player, state) {
  let mine = 0;
  let strongest = 0;
  for (let seat = 0; seat < state.playerCount; seat++) {
    if (seat === player) mine = state.awarded[seat];
    else strongest = Math.max(strongest, state.awarded[seat]);
  }
  return mine - strongest;
}

export function chooseMove(view, difficulty, rng, samples = 200) {
  const moves = legalMoves(view);
  if (!moves.length) throw new Error("no cards left");
  if (difficulty === "easy") return pick(moves, rng);
  if (difficulty === "medium") return greedyMove(view, rng);

  const candidates = view.hand.map((card) => bestMove(card, view.layout, view.multipliers, view.ruleMods));
  if (candidates.length === 1) return candidates[0];
  const totals = Array(candidates.length).fill(0);
  for (let sample = 0; sample < Math.max(1, samples); sample++) {
    const world = determinize(view, rng);
    candidates.forEach((move, index) => {
      const state = cloneRound(world);
      playCard(state, move.card, move.target);
      playOut(state);
      totals[index] += lead(view.player, state);
    });
  }
  const best = Math.max(...totals);
  const winners = candidates.filter((_, index) => totals[index] === best);
  return pick(winners, rng);
}

export function chooseFlipTarget(options, card, multipliers, ruleMods, difficulty, rng) {
  if (!options.length) return null;
  if (difficulty === "easy") return pick(options, rng);
  if (!card) {
    return options.reduce((best, option) => (pointsOf(option, ruleMods) > pointsOf(best, ruleMods) ? option : best));
  }
  return options.reduce((best, option) => {
    const next = matchScore([card, option], multipliers, ruleMods).points;
    const prev = matchScore([card, best], multipliers, ruleMods).points;
    return next > prev ? option : best;
  });
}

export { captureOptions, cardsTaken };
