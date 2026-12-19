#!/usr/bin/env node
/** Serves the three.js table and relays Wi-Fi matches between browsers on this network. */

import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import os from "node:os";
import { fileURLToPath } from "node:url";

const root = path.dirname(fileURLToPath(import.meta.url));
const port = Number(process.env.PORT || 8787);
const tables = new Map();

const types = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".svg": "image/svg+xml",
};

function send(res, status, body, headers = {}) {
  res.writeHead(status, { "Content-Type": "application/json; charset=utf-8", ...headers });
  res.end(JSON.stringify(body));
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    req.on("data", (chunk) => chunks.push(chunk));
    req.on("end", () => {
      try {
        resolve(chunks.length ? JSON.parse(Buffer.concat(chunks).toString("utf8")) : {});
      } catch (error) {
        reject(error);
      }
    });
    req.on("error", reject);
  });
}

function publicTables() {
  return [...tables.values()]
    .filter((table) => !table.started)
    .map((table) => ({ id: table.id, host: table.hostName, players: table.players.length }));
}

function broadcast(table, event, data, except) {
  const payload = `event: ${event}\ndata: ${JSON.stringify(data)}\n\n`;
  for (const player of table.players) {
    if (player.token === except || !player.res) continue;
    player.res.write(payload);
  }
}

function playerList(table) {
  return table.players.map((player) => ({ token: player.token, name: player.name }));
}

function drop(table, token) {
  const index = table.players.findIndex((player) => player.token === token);
  if (index < 0) return;
  const [player] = table.players.splice(index, 1);
  player.res?.end();
  if (!table.players.length || player.token === table.hostToken) {
    for (const other of table.players) other.res?.end();
    tables.delete(table.id);
    return;
  }
  broadcast(table, "players", { players: playerList(table) });
  if (table.started) broadcast(table, "message", { type: "leave", name: player.name });
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, `http://${req.headers.host}`);

  if (url.pathname === "/api/tables" && req.method === "GET") {
    send(res, 200, { tables: publicTables() });
    return;
  }

  if (url.pathname === "/api/host" && req.method === "POST") {
    const body = await readBody(req);
    const id = Math.random().toString(36).slice(2, 8);
    const table = {
      id,
      hostToken: body.token,
      hostName: body.name,
      started: false,
      players: [{ token: body.token, name: body.name, res: null }],
    };
    tables.set(id, table);
    send(res, 200, { table: id, players: playerList(table) });
    return;
  }

  if (url.pathname === "/api/join" && req.method === "POST") {
    const body = await readBody(req);
    const table = tables.get(body.table);
    if (!table || table.started) {
      send(res, 404, { error: "That table is gone." });
      return;
    }
    if (table.players.length >= 4) {
      send(res, 409, { error: "That table is full." });
      return;
    }
    if (!table.players.some((player) => player.token === body.token)) {
      table.players.push({ token: body.token, name: body.name, res: null });
    }
    broadcast(table, "players", { players: playerList(table) }, body.token);
    send(res, 200, { table: table.id, players: playerList(table) });
    return;
  }

  if (url.pathname === "/api/events" && req.method === "GET") {
    const table = tables.get(url.searchParams.get("table"));
    const token = url.searchParams.get("token");
    const player = table?.players.find((item) => item.token === token);
    if (!player) {
      send(res, 404, { error: "Not at that table." });
      return;
    }
    res.writeHead(200, {
      "Content-Type": "text/event-stream",
      "Cache-Control": "no-cache",
      Connection: "keep-alive",
    });
    player.res = res;
    res.write(`event: players\ndata: ${JSON.stringify({ players: playerList(table) })}\n\n`);
    req.on("close", () => {
      if (player.res === res) player.res = null;
    });
    return;
  }

  if (url.pathname === "/api/send" && req.method === "POST") {
    const body = await readBody(req);
    const table = tables.get(body.table);
    if (!table || !table.players.some((player) => player.token === body.token)) {
      send(res, 404, { error: "Not at that table." });
      return;
    }
    if (body.message?.type === "roster") table.started = true;
    broadcast(table, "message", body.message, body.token);
    send(res, 200, { ok: true });
    return;
  }

  if (url.pathname === "/api/leave" && req.method === "POST") {
    const body = await readBody(req);
    const table = tables.get(body.table);
    if (table) drop(table, body.token);
    send(res, 200, { ok: true });
    return;
  }

  let file = url.pathname === "/" ? "/index.html" : url.pathname;
  file = path.normalize(file).replace(/^(\.\.[/\\])+/, "");
  const full = path.join(root, file);
  if (!full.startsWith(root)) {
    res.writeHead(403);
    res.end();
    return;
  }
  fs.readFile(full, (error, data) => {
    if (error) {
      res.writeHead(404);
      res.end("Not found");
      return;
    }
    res.writeHead(200, { "Content-Type": types[path.extname(full)] || "application/octet-stream" });
    res.end(data);
  });
});

server.listen(port, "0.0.0.0", () => {
  const nets = Object.values(os.networkInterfaces()).flat().filter((item) => item && item.family === "IPv4" && !item.internal);
  console.log(`Gob Dum Gob Dang is on http://127.0.0.1:${port}`);
  for (const net of nets) console.log(`On this Wi-Fi: http://${net.address}:${port}`);
});
