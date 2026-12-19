import {
  Seeded,
  bestTarget,
  captures,
  dealRound,
  flipStock,
  observation,
  playCard,
  resolveFlip,
} from "./engine.js";
import { chooseMove } from "./ai.js";

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

assert(captures({ rank: 7, suit: "clubs" }, { rank: 3, suit: "hearts" }), "7 takes 3");
assert(!captures({ rank: 7, suit: "clubs" }, { rank: 4, suit: "hearts" }), "7 does not take 4");
assert(captures({ rank: 13, suit: "spades" }, { rank: 13, suit: "diamonds" }), "king takes king");
assert(!captures({ rank: 13, suit: "spades" }, { rank: 12, suit: "spades" }), "king does not take queen");
assert(captures({ rank: 1, suit: "diamonds" }, { rank: 9, suit: "spades" }), "ace takes 9");

const round = dealRound({ playerCount: 4, dealer: 3, seed: 99n, ruleMods: true });
assert(round.hands.every((hand) => hand.length === 6), "four players hold six");
assert(round.layout.length === 4 || round.openingCapture.length === 4, "four cards start on the table");
assert(Object.keys(round.multipliers).length === 6, "six marks");

const again = dealRound({ playerCount: 4, dealer: 3, seed: 99n, ruleMods: true });
assert(JSON.stringify(round.hands) === JSON.stringify(again.hands), "same seed deals the same hands");

const rng = new Seeded(7n);
let guard = 0;
while (round.phase !== "finished" && guard < 200) {
  guard += 1;
  if (round.phase === "playing") {
    const move = chooseMove(observation(round, round.current), "medium", rng);
    playCard(round, move.card, move.target);
  } else if (round.phase === "flipping") {
    flipStock(round);
  } else {
    resolveFlip(round, bestTarget(round, round.flipCard));
  }
}
assert(round.phase === "finished", "round finishes");
const seen = new Set();
round.captured.flat().forEach((card) => seen.add(card.id));
round.layout.forEach((card) => seen.add(card.id));
assert(seen.size === 52, "every card is captured or left, and the last flip clears");
assert(round.layout.length === 0, "nothing is left on the table");
const total = round.awarded.reduce((sum, score) => sum + score, 0);
assert(total >= 243, "rule mods cannot score under the base deck");
console.log("engine ok", round.awarded, "total", total);
