/** Wi-Fi table: the Node server on this network relays lobby and match messages. */

/** `crypto.randomUUID` exists only on localhost or HTTPS. A phone opening the LAN address needs this fallback. */
function playerToken() {
  if (typeof crypto.randomUUID === "function") return crypto.randomUUID();
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  const hex = [...bytes].map((byte) => byte.toString(16).padStart(2, "0")).join("");
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}

async function post(path, body) {
  const response = await fetch(path, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  const data = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(data.error || "The table could not be reached.");
  return data;
}

export function createNet() {
  const token = playerToken();
  let table = null;
  let source = null;
  let onPlayers = () => {};
  let onMessage = () => {};
  let onDrop = () => {};

  function listen() {
    source?.close();
    source = new EventSource(`/api/events?table=${encodeURIComponent(table)}&token=${encodeURIComponent(token)}`);
    source.addEventListener("players", (event) => onPlayers(JSON.parse(event.data).players));
    source.addEventListener("message", (event) => onMessage(JSON.parse(event.data)));
    source.onerror = () => {
      if (table && source.readyState === EventSource.CLOSED) onDrop();
    };
  }

  return {
    token,
    get table() {
      return table;
    },
    onPlayers(handler) {
      onPlayers = handler;
    },
    onMessage(handler) {
      onMessage = handler;
    },
    onDrop(handler) {
      onDrop = handler;
    },
    async tables() {
      const response = await fetch("/api/tables");
      const data = await response.json();
      return data.tables || [];
    },
    async host(name) {
      const data = await post("/api/host", { token, name });
      table = data.table;
      listen();
      return data.players;
    },
    async join(id, name) {
      const data = await post("/api/join", { table: id, token, name });
      table = data.table;
      listen();
      return data.players;
    },
    async send(message) {
      if (!table) return;
      await post("/api/send", { table, token, message });
    },
    async leave() {
      const id = table;
      table = null;
      source?.close();
      source = null;
      if (id) await post("/api/leave", { table: id, token }).catch(() => {});
    },
  };
}

export function randomSeed() {
  const bytes = crypto.getRandomValues(new Uint32Array(2));
  const seed = (BigInt(bytes[0]) << 32n) | BigInt(bytes[1]);
  return (seed === 0n ? 1n : seed).toString();
}
