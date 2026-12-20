const TABLE_DECOR = [
  { x: 0.04, y: 0.05, radius: 0.17, rotation: 40, opacity: 0.55, lotus: true },
  { x: 0.99, y: 0.16, radius: 0.12, rotation: 200, opacity: 0.5 },
  { x: 0.0, y: 0.72, radius: 0.13, rotation: 300, opacity: 0.5 },
  { x: 1.0, y: 0.9, radius: 0.2, rotation: 150, opacity: 0.5, lotus: true },
];

const MENU_DECOR = [
  { x: 0.02, y: 0.07, radius: 0.2, rotation: 35, opacity: 0.8, lotus: true },
  { x: 0.93, y: 0.02, radius: 0.14, rotation: 210, opacity: 0.7 },
  { x: 1.02, y: 0.3, radius: 0.1, rotation: 120, opacity: 0.6 },
  { x: -0.02, y: 0.56, radius: 0.12, rotation: 310, opacity: 0.6 },
  { x: 1.0, y: 0.72, radius: 0.16, rotation: 170, opacity: 0.7, lotus: true },
  { x: 0.06, y: 0.97, radius: 0.19, rotation: 260, opacity: 0.75 },
  { x: 0.82, y: 1.0, radius: 0.11, rotation: 20, opacity: 0.6 },
];

function drawPad(ctx, cx, cy, radius, rotation, opacity) {
  const notch = (15 * Math.PI) / 180;
  ctx.save();
  ctx.globalAlpha = opacity;
  ctx.translate(cx, cy);
  ctx.rotate(rotation);
  ctx.beginPath();
  ctx.moveTo(0, 0);
  ctx.arc(0, 0, radius, notch, Math.PI * 2 - notch);
  ctx.closePath();
  const fill = ctx.createRadialGradient(0, 0, 0, 0, 0, radius);
  fill.addColorStop(0, "#2F9E63");
  fill.addColorStop(1, "#1C6B45");
  ctx.fillStyle = fill;
  ctx.fill();
  ctx.strokeStyle = "rgba(155, 224, 176, 0.25)";
  ctx.lineWidth = Math.max(0.5, radius * 0.02);
  ctx.stroke();
  ctx.strokeStyle = "rgba(255,255,255,0.12)";
  ctx.lineWidth = Math.max(0.5, radius * 0.014);
  for (let index = 1; index <= 9; index++) {
    const angle = notch + (index * (Math.PI * 2 - 2 * notch)) / 10;
    ctx.beginPath();
    ctx.moveTo(0, 0);
    ctx.lineTo(Math.cos(angle) * radius * 0.9, Math.sin(angle) * radius * 0.9);
    ctx.stroke();
  }
  ctx.restore();
}

function drawLotus(ctx, cx, cy, radius, opacity) {
  ctx.save();
  ctx.globalAlpha = opacity;
  ctx.translate(cx, cy);
  function ring(count, length, halfWidth, phase, inner, outer) {
    for (let index = 0; index < count; index++) {
      ctx.save();
      ctx.rotate(phase + (index * Math.PI * 2) / count);
      ctx.beginPath();
      ctx.moveTo(0, 0);
      ctx.quadraticCurveTo(-halfWidth, -length * 0.5, 0, -length);
      ctx.quadraticCurveTo(halfWidth, -length * 0.5, 0, 0);
      const fill = ctx.createLinearGradient(0, 0, 0, -length);
      fill.addColorStop(0, inner);
      fill.addColorStop(1, outer);
      ctx.fillStyle = fill;
      ctx.fill();
      ctx.strokeStyle = "rgba(255,255,255,0.3)";
      ctx.lineWidth = Math.max(0.4, radius * 0.02);
      ctx.stroke();
      ctx.restore();
    }
  }
  ring(10, radius, radius * 0.42, 0, "#D9608C", "#F4A6C0");
  ring(8, radius * 0.66, radius * 0.34, Math.PI / 8, "#F4A6C0", "#FFE3EC");
  ctx.beginPath();
  ctx.arc(0, 0, radius * 0.17, 0, Math.PI * 2);
  ctx.fillStyle = "#F0CB74";
  ctx.fill();
  ctx.restore();
}

export function createPond(canvas) {
  const ctx = canvas.getContext("2d");
  let scene = "menu";

  function resize() {
    const width = window.innerWidth;
    const height = window.innerHeight;
    const dpr = Math.min(window.devicePixelRatio || 1, 3);
    canvas.width = Math.round(width * dpr);
    canvas.height = Math.round(height * dpr);
    canvas.style.width = `${width}px`;
    canvas.style.height = `${height}px`;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    paint();
  }

  function paint() {
    const width = window.innerWidth;
    const height = window.innerHeight;
    const water = ctx.createRadialGradient(width * 0.5, 0, 20, width * 0.5, height * 0.45, Math.max(width, height));
    water.addColorStop(0, "#157A66");
    water.addColorStop(0.38, "#0B4441");
    water.addColorStop(0.72, "#06272B");
    water.addColorStop(1, "#03161A");
    ctx.fillStyle = water;
    ctx.fillRect(0, 0, width, height);

    const decor = scene === "table" ? TABLE_DECOR : MENU_DECOR;
    for (const item of decor) {
      const cx = item.x * width;
      const cy = item.y * height;
      const radius = item.radius * width;
      drawPad(ctx, cx, cy, radius, (item.rotation * Math.PI) / 180, item.opacity);
      if (item.lotus) drawLotus(ctx, cx, cy, radius * 0.52, item.opacity);
    }

    const vignette = ctx.createRadialGradient(width / 2, height / 2, 180, width / 2, height / 2, 620);
    vignette.addColorStop(0, "rgba(3,22,26,0)");
    vignette.addColorStop(1, "rgba(3,22,26,0.55)");
    ctx.fillStyle = vignette;
    ctx.fillRect(0, 0, width, height);
  }

  return {
    resize,
    setScene(next) {
      scene = next;
      paint();
    },
  };
}
