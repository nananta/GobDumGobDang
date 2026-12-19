import * as THREE from "../vendor/three.module.js";
import { backTexture, faceTexture } from "./cards.js";

const CARD_W = 1.52;
const CARD_H = 2.13;

export function createTable(canvas) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true });
  renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
  const scene = new THREE.Scene();
  const camera = new THREE.PerspectiveCamera(38, 1, 0.1, 80);
  camera.position.set(0, 9.4, 8.6);
  camera.lookAt(0, 0, 0.4);

  scene.add(new THREE.AmbientLight(0xfff6e0, 0.85));
  const key = new THREE.DirectionalLight(0xfff1c8, 1.15);
  key.position.set(-3, 8, 4);
  scene.add(key);

  const felt = new THREE.Mesh(
    new THREE.PlaneGeometry(11.2, 8.4),
    new THREE.MeshStandardMaterial({ color: 0x0b4441, roughness: 0.92 })
  );
  felt.rotation.x = -Math.PI / 2;
  felt.position.y = -0.04;
  scene.add(felt);

  const rim = new THREE.Mesh(
    new THREE.RingGeometry(5.5, 5.72, 64),
    new THREE.MeshBasicMaterial({ color: 0xf0cb74, transparent: true, opacity: 0.45, side: THREE.DoubleSide })
  );
  rim.rotation.x = -Math.PI / 2;
  rim.scale.y = 0.74;
  scene.add(rim);

  const meshes = new Map();
  const raycaster = new THREE.Raycaster();
  const pointer = new THREE.Vector2();
  let deck = "red";
  let running = false;

  function ensure(id) {
    if (meshes.has(id)) return meshes.get(id);
    const geometry = new THREE.PlaneGeometry(CARD_W, CARD_H);
    const material = new THREE.MeshStandardMaterial({ roughness: 0.55, metalness: 0.02, side: THREE.DoubleSide });
    const mesh = new THREE.Mesh(geometry, material);
    mesh.rotation.order = "YXZ";
    mesh.rotation.x = -Math.PI / 2;
    mesh.userData = { id, faceUp: false, target: new THREE.Vector3(), spin: 0 };
    scene.add(mesh);
    meshes.set(id, mesh);
    return mesh;
  }

  function paint(mesh, card, faceUp, look) {
    const source = faceUp ? faceTexture(card, look) : backTexture(deck);
    const texture = new THREE.CanvasTexture(source);
    texture.colorSpace = THREE.SRGBColorSpace;
    texture.anisotropy = 4;
    mesh.material.map?.dispose();
    mesh.material.map = texture;
    mesh.material.needsUpdate = true;
    mesh.userData.faceUp = faceUp;
  }

  function tick() {
    let moving = false;
    for (const mesh of meshes.values()) {
      const target = mesh.userData.target;
      mesh.position.lerp(target, 0.22);
      const want = mesh.userData.faceUp ? 0 : Math.PI;
      mesh.rotation.y += (want - mesh.rotation.y) * 0.22;
      mesh.rotation.z += ((mesh.userData.spin || 0) - mesh.rotation.z) * 0.22;
      mesh.rotation.x = -Math.PI / 2;
      const wantScale = mesh.userData.scale || 1;
      mesh.scale.x += (wantScale - mesh.scale.x) * 0.22;
      mesh.scale.y = mesh.scale.x;
      mesh.scale.z = mesh.scale.x;
      if (mesh.position.distanceTo(target) > 0.01) moving = true;
      if (Math.abs(want - mesh.rotation.y) > 0.02) moving = true;
      if (Math.abs(wantScale - mesh.scale.x) > 0.01) moving = true;
    }
    renderer.render(scene, camera);
    if (moving) requestAnimationFrame(tick);
    else running = false;
  }

  function wake() {
    if (running) return;
    running = true;
    requestAnimationFrame(tick);
  }

  function resize() {
    const width = canvas.clientWidth || 1;
    const height = canvas.clientHeight || 1;
    renderer.setSize(width, height, false);
    camera.aspect = width / height;
    if (camera.aspect < 0.85) camera.position.set(0, 13.1, 11.4);
    else camera.position.set(0, 10.2, 9.2);
    camera.lookAt(0, 0, 0.45);
    camera.updateProjectionMatrix();
    renderer.render(scene, camera);
  }

  return {
    resize,
    setDeck(next) {
      deck = next;
    },
    setFelt(color) {
      felt.material.color.set(color);
    },
    sync(cards, look) {
      for (const card of cards) {
        const mesh = ensure(card.id);
        const faceKey = `${card.faceUp}:${look.showsPoints}:${card.multiplier || 0}:${look.ruleMods}:${deck}`;
        if (mesh.userData.faceKey !== faceKey) {
          paint(mesh, card, card.faceUp, { ...look, multiplier: card.multiplier });
          mesh.userData.faceKey = faceKey;
        }
        mesh.userData.target.set(card.x, card.y, card.z);
        mesh.userData.spin = card.spin || 0;
        mesh.userData.faceUp = card.faceUp;
        mesh.userData.scale = card.scale || 1;
        if (!mesh.userData.placed) {
          mesh.position.copy(mesh.userData.target);
          mesh.scale.setScalar(mesh.userData.scale);
          mesh.userData.placed = true;
        }
        mesh.material.emissive = new THREE.Color(card.glow ? 0xf0cb74 : 0x000000);
        mesh.material.emissiveIntensity = card.glow ? 0.28 : 0;
        mesh.material.opacity = card.dim ? 0.55 : 1;
        mesh.material.transparent = !!card.dim;
        mesh.renderOrder = card.order || 0;
      }
      wake();
    },
    pick(clientX, clientY) {
      const rect = canvas.getBoundingClientRect();
      pointer.x = ((clientX - rect.left) / rect.width) * 2 - 1;
      pointer.y = -((clientY - rect.top) / rect.height) * 2 + 1;
      raycaster.setFromCamera(pointer, camera);
      const hits = raycaster.intersectObjects([...meshes.values()], false);
      return hits[0]?.object.userData.id ?? null;
    },
    dispose() {
      renderer.dispose();
    },
  };
}

export function layoutSlots(count) {
  const columns = count <= 4 ? 4 : count <= 8 ? 4 : 5;
  const rows = Math.max(1, Math.ceil(count / columns));
  const slots = [];
  for (let index = 0; index < count; index++) {
    const col = index % columns;
    const row = Math.floor(index / columns);
    slots.push({
      x: (col - (columns - 1) / 2) * 1.72,
      z: (row - (rows - 1) / 2) * 1.48 - 0.15,
    });
  }
  return slots;
}
