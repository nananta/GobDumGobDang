import { cardBackSvg, cardFaceSvg } from "./cards.js";

export function createTable(root) {
  const nodes = new Map();
  const placed = [];
  let deck = "red";
  let fast = false;

  function ensure(id) {
    if (nodes.has(id)) return nodes.get(id);
    const node = document.createElement("div");
    node.className = "playing-card";
    node.dataset.id = String(id);
    root.appendChild(node);
    nodes.set(id, node);
    return node;
  }

  function sync(cards, look) {
    placed.length = 0;
    root.classList.toggle("fast", fast);
    for (const card of cards) {
      const node = ensure(card.id);
      const faceKey = `${card.faceUp}:${look.showsPoints}:${card.multiplier || 0}:${look.ruleMods}:${deck}`;
      if (node.dataset.faceKey !== faceKey) {
        node.innerHTML = card.faceUp
          ? cardFaceSvg(card, { ...look, multiplier: card.multiplier })
          : cardBackSvg(deck);
        node.dataset.faceKey = faceKey;
      }
      const width = look.cardWidth;
      const height = look.cardHeight;
      node.style.width = `${width}px`;
      node.style.height = `${height}px`;
      node.style.left = `${card.x - width / 2}px`;
      node.style.top = `${card.y - height / 2}px`;
      node.style.zIndex = String(Math.round(card.z || 0));
      node.style.transform = `rotate(${card.rotation || 0}deg) scale(${card.scale || 1})`;
      node.classList.toggle("glow-target", card.glow === "target");
      node.classList.toggle("glow-hint", card.glow === "hint");
      node.classList.toggle("dim", !!card.dim);
      node.classList.toggle("flat", card.shadow === false);
      node.classList.toggle("dragging", !!card.dragging);
      placed.push({ ...card, width, height });
    }
  }

  function pick(clientX, clientY) {
    const rect = root.getBoundingClientRect();
    const x = clientX - rect.left;
    const y = clientY - rect.top;
    let best = null;
    for (const card of placed) {
      const dx = x - card.x;
      const dy = y - card.y;
      const rad = (-(card.rotation || 0) * Math.PI) / 180;
      const lx = dx * Math.cos(rad) - dy * Math.sin(rad);
      const ly = dx * Math.sin(rad) + dy * Math.cos(rad);
      const halfW = (card.width * (card.scale || 1)) / 2;
      const halfH = (card.height * (card.scale || 1)) / 2;
      if (Math.abs(lx) <= halfW && Math.abs(ly) <= halfH && (!best || (card.z || 0) >= (best.z || 0))) best = card;
    }
    return best?.id ?? null;
  }

  return {
    resize() {},
    setDeck(next) {
      deck = next;
    },
    setFelt() {},
    setFast(next) {
      fast = !!next;
    },
    sync,
    pick,
  };
}
