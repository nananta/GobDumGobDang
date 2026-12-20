import { handSize } from "./engine.js";

const MINI = 0.42;
const PILE = 0.5;
const GRID_GAP = 8;
const DECK_GAP = 12;
const ASPECT = 1.4;

/** Same table geometry as the iOS TableMetrics: header, opponents, mat, player bar, hand. */
export function tableMetrics({ width, height, seatCount, slotCount, cardScale = 1, humanSeat = 0 }) {
  const dealt = handSize(seatCount);
  const standardWidth = Math.min(Math.max(Math.min(width * 0.16, height * 0.088), 44), 104);
  const standardCard = { width: standardWidth, height: standardWidth * ASPECT };
  const card = { width: standardWidth * cardScale, height: standardWidth * cardScale * ASPECT };
  const standardScale = 1 / cardScale;
  const avatar = Math.max(40, standardWidth * 0.72);

  const header = { x: 0, y: 0, width, height: 44 };
  const opponents = {
    x: 0,
    y: header.y + header.height,
    width,
    height: avatar + standardCard.height * MINI + 22,
  };
  const handHeight = card.height + 44;
  const hand = { x: 0, y: height - handHeight, width, height: handHeight };
  const humanBar = { x: 0, y: hand.y - 58, width, height: 58 };
  const mat = {
    x: 8,
    y: opponents.y + opponents.height + 8,
    width: width - 16,
    height: Math.max(humanBar.y - (opponents.y + opponents.height) - 14, standardCard.height),
  };

  const area = {
    width: mat.width - 20 - standardCard.width - DECK_GAP,
    height: mat.height - 24,
  };
  const rowCount = (columns) => Math.max(2, Math.ceil(Math.max(slotCount, 1) / columns));
  let fit = { columns: 4, scale: 0 };
  for (const columns of [4, 3, 2, 5, 6, 7, 8]) {
    const rows = rowCount(columns);
    const widthLimit = (area.width - (columns - 1) * GRID_GAP) / (columns * card.width);
    const heightLimit = (area.height - (rows - 1) * GRID_GAP) / (rows * card.height);
    const scale = Math.min(1, widthLimit, heightLimit);
    if (scale > fit.scale + 0.02) fit = { columns, scale };
  }
  const columns = fit.columns;
  const gridScale = Math.max(fit.scale, 0.3);
  const cell = { width: card.width * gridScale, height: card.height * gridScale };
  const rows = rowCount(columns);
  const gridWidth = columns * cell.width + (columns - 1) * GRID_GAP;
  const gridHeight = rows * cell.height + (rows - 1) * GRID_GAP;
  const matMidX = mat.x + mat.width / 2;
  const matMidY = mat.y + mat.height / 2;
  const groupLeft = matMidX - (gridWidth + DECK_GAP + standardCard.width) / 2;
  const firstSlot = {
    x: groupLeft + cell.width / 2,
    y: matMidY - gridHeight / 2 + cell.height / 2,
  };
  const deckX = groupLeft + gridWidth + DECK_GAP + standardCard.width / 2;
  const deck = { x: deckX, y: matMidY + standardCard.height * 0.58 };
  const reveal = { x: deckX, y: matMidY - standardCard.height * 0.58 };
  const pileWidth = standardCard.width * PILE;

  function slotCenter(slot) {
    return {
      x: firstSlot.x + (slot % columns) * (cell.width + GRID_GAP),
      y: firstSlot.y + Math.floor(slot / columns) * (cell.height + GRID_GAP),
    };
  }

  function opponentCenterX(seat) {
    const cols = Math.max(seatCount - 1, 1);
    const index = ((seat - humanSeat + seatCount) % seatCount) - 1;
    return (width * (index + 0.5)) / cols;
  }

  function opponentBadgeCenter(seat) {
    return { x: opponentCenterX(seat), y: opponents.y + avatar / 2 + 6 };
  }

  function opponentRow(seat) {
    const columnWidth = width / Math.max(seatCount - 1, 1);
    const mini = standardCard.width * MINI;
    const gap = 10;
    const room = columnWidth - 20 - 2 * mini - gap;
    const step = dealt > 1 ? Math.min(mini * 0.42, room / (dealt - 1)) : 0;
    const fanWidth = mini + (dealt - 1) * step;
    const left = opponentCenterX(seat) - (fanWidth + gap + mini) / 2;
    return {
      fanCenterX: left + fanWidth / 2,
      pileCenterX: left + fanWidth + gap + mini / 2,
      step,
      y: opponents.y + opponents.height - (standardCard.height * MINI) / 2 - 4,
    };
  }

  function placement(cardObj, zone) {
    if (!zone) {
      return { x: deck.x, y: deck.y, rotation: 0, scale: standardScale, faceUp: false, z: 0 };
    }
    if (zone.kind === "stock") {
      const lift = zone.depth || 0;
      return {
        x: deck.x - lift * 0.12,
        y: deck.y - lift * 0.22,
        rotation: 0,
        scale: standardScale,
        faceUp: false,
        z: lift,
      };
    }
    if (zone.kind === "hand") {
      if (zone.seat === humanSeat) {
        const middle = (zone.count - 1) / 2;
        const offset = zone.index - middle;
        const available = width - 28 - card.width;
        const step = zone.count > 1 ? Math.min(card.width * 0.84, available / (zone.count - 1)) : 0;
        const tilt = Math.min(2.4, 13 / Math.max(middle, 1));
        const drop = 9 / Math.max(middle * middle, 1);
        return {
          x: width / 2 + offset * step,
          y: hand.y + hand.height / 2 + 4 + offset * offset * drop,
          rotation: offset * tilt,
          scale: 1,
          faceUp: true,
          z: 250 + zone.index,
        };
      }
      const row = opponentRow(zone.seat);
      const offset = zone.index - (zone.count - 1) / 2;
      return {
        x: row.fanCenterX + offset * row.step,
        y: row.y,
        rotation: 0,
        scale: MINI * standardScale,
        faceUp: false,
        z: 250 + zone.index,
      };
    }
    if (zone.kind === "layout") {
      const center = slotCenter(zone.slot);
      return { x: center.x, y: center.y, rotation: 0, scale: gridScale, faceUp: true, z: 150 + zone.slot };
    }
    if (zone.kind === "reveal") {
      return { x: reveal.x, y: reveal.y, rotation: 0, scale: 1.08 * standardScale, faceUp: true, z: 400 };
    }
    if (zone.kind === "striking") {
      const target = slotCenter(zone.slot);
      return {
        x: target.x + cell.width * 0.3,
        y: target.y - cell.height * 0.16,
        rotation: 9,
        scale: gridScale,
        faceUp: true,
        z: 420,
      };
    }
    if (zone.kind === "pile") {
      const jitter = cardObj.id;
      const isHuman = zone.seat === humanSeat;
      const row = opponentRow(zone.seat);
      const anchor = isHuman
        ? { x: width - 18 - pileWidth / 2, y: humanBar.y + humanBar.height / 2 }
        : { x: row.pileCenterX, y: row.y };
      return {
        x: anchor.x + ((jitter * 53) % 7) - 3,
        y: anchor.y + ((jitter * 29) % 5) - 2,
        rotation: ((jitter * 37) % 25) - 12,
        scale: (isHuman ? PILE : MINI) * standardScale,
        faceUp: true,
        z: 60 + zone.index,
      };
    }
    return { x: width / 2, y: height / 2, rotation: 0, scale: 1, faceUp: true, z: 0 };
  }

  return {
    size: { width, height },
    seatCount,
    humanSeat,
    card,
    standardCard,
    avatar,
    header,
    opponents,
    mat,
    humanBar,
    hand,
    deck,
    reveal,
    pileWidth,
    slotCenter,
    opponentBadgeCenter,
    stockLabelCenter: { x: deck.x, y: deck.y + standardCard.height / 2 + 13 },
    placement,
  };
}
