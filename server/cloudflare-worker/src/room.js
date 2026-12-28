/**
 * CoopRoom: one Durable Object per co-op room.
 *
 * Live state stays in memory. It is written to the object's own storage only
 * when a crew action changes it, when a socket closes, and at most once every
 * SAVE_INTERVAL_MS while people are driving around.
 *
 * Fuel and damage: the client in charge of the vehicle (normally the driver)
 * reports how much it has used in total since it joined ("drain"). The room
 * subtracts only the part it has not counted yet and echoes the total back as
 * "drain_ack". Repairs and refuelling are added here. Because each side sends
 * amounts rather than final values, neither can overwrite the other.
 *
 * Movement: every sync is passed on at once to the other sockets as a small "p"
 * message. Clients ask for the full state ("sync" without "lite") a few times a
 * second at most, and everybody receives it right after a crew action.
 */
import { DurableObject } from "cloudflare:workers";

const STALE_MS = 25_000;
const RECONNECT_MS = 12_000; // how long a dropped player keeps the seat
const SAVE_INTERVAL_MS = 30_000;
const EMPTY_ROOM_TTL_MS = 24 * 60 * 60 * 1000;
const FRESH_AFTER_MS = 20 * 60 * 1000; // an empty shared room starts a new expedition after this long
const MAX_EVENTS = 40;
const FUEL_TANK = 200;
const DRAIN_KEYS = ["fuel", "hull", "engine", "tires"];

const num = (v, fallback = 0) => {
  const n = Number(v);
  return v === undefined || v === null || !Number.isFinite(n) ? fallback : n;
};
const text = (v, fallback, max) => (String(v ?? "").trim() || fallback).slice(0, max);
const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));

function newRoom(code, hostId) {
  return {
    code, host_id: hostId, driver_id: "", driver_name: "",
    vx: 0, vy: 0, vz: 0, heading: 0, speed: 0, pitch: 0, roll: 0,
    fuel: 100, reserve_fuel: 25, food: 6, spare_parts: 5, spare_tires: 1, medkits: 2, flares: 2,
    hull: 100, engine: 100, tires: 100,
    heater_level: 1, headlights_on: 1, cruiser_door_open: 0,
    weather: 0, storm_intensity: 0, aurora_intensity: 0.65, time_of_day: 8.5,
    doors: {}, looted: {}, last_flare: null,
    epoch: Date.now(), vehicle: "polar", finished: 0,
  };
}

export class CoopRoom extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.state = null; // { room, players, events, nextEventId }
    this.lastSaveAt = 0;
    ctx.blockConcurrencyWhile(async () => {
      this.state = (await ctx.storage.get("state")) || null;
    });
  }

  // ---------------------------------------------------------------- transport
  async fetch(request) {
    if (request.headers.get("Upgrade") === "websocket") {
      const pair = new WebSocketPair();
      this.ctx.acceptWebSocket(pair[1]);
      return new Response(null, { status: 101, webSocket: pair[0] });
    }
    const op = new URL(request.url).pathname.slice(1);
    const { status, ...body } = await this.handle(op, await request.json());
    return Response.json(body, { status: status || 200 });
  }

  async webSocketMessage(ws, message) {
    let msg;
    try {
      msg = JSON.parse(message);
    } catch (_) {
      return;
    }
    if (msg.t === "w") return this.relay(ws, message, msg);
    if (msg.t !== "sync" && msg.t !== "action") return;
    const id = text(msg.player_id, "", 48);
    if (id && ws.deserializeAttachment()?.id !== id) ws.serializeAttachment({ id });
    const reply = await this.handle(msg.t, msg);
    ws.send(JSON.stringify({ t: msg.t, ...reply }));
    if (!reply.ok) return;
    if (msg.t === "sync") this.passOn(ws, id);
    else if (reply.accepted) this.tellOthers(ws);
  }

  /** Animals and companions: one client runs them, the room only passes the news on. */
  relay(ws, raw, msg) {
    const from = ws.deserializeAttachment()?.id;
    if (!from || raw.length > 24_000 || typeof msg.d !== "object") return;
    this.sendAll(this.others(ws), () => ({ t: "w", from, d: msg.d }));
  }

  others(ws) {
    return this.ctx.getWebSockets().filter((o) => o !== ws && o.readyState === 1);
  }

  /** One player's movement, and the vehicle's if this player is moving it. */
  passOn(ws, id) {
    const sockets = this.others(ws);
    const { room, players } = this.state;
    if (!sockets.length || !players[id]) return;
    const { drained, last_seen, ...p } = players[id];
    const out = { t: "p", p };
    if (this.vehicleOwner() === id) {
      const { vx, vy, vz, heading, speed, pitch, roll, vts } = room;
      out.v = { vx, vy, vz, heading, speed, pitch, roll, vts, owner: id };
    }
    this.sendAll(sockets, () => out);
  }

  tellOthers(ws) {
    this.sendAll(this.others(ws), (o) => ({ t: "state", ok: true, ...this.snapshot(o.deserializeAttachment()?.id || "", 0) }));
  }

  sendAll(sockets, make) {
    for (const o of sockets) {
      try {
        o.send(JSON.stringify(make(o)));
      } catch (_) {
        // closing: webSocketClose follows
      }
    }
  }

  async webSocketClose(ws) {
    try {
      ws.close(); // completes the handshake, or the client waits for ever
    } catch (_) {
      // already gone
    }
    // Seats and player records survive a dropped connection for a while so the
    // game can reconnect without losing the wheel.
    if (!this.state) return;
    const id = ws?.deserializeAttachment?.()?.id;
    const p = id && this.state.players[id];
    const back = this.ctx.getWebSockets().some((o) => o !== ws && o.readyState === 1 && o.deserializeAttachment()?.id === id);
    if (p && !back) p.last_seen = Math.min(p.last_seen, Date.now() - STALE_MS + RECONNECT_MS);
    await this.save();
  }

  async webSocketError(ws) {
    await this.webSocketClose(ws);
  }

  async alarm() {
    if (!this.state) return;
    this.dropStalePlayers(Date.now());
    if (Object.keys(this.state.players).length === 0) {
      if (Date.now() - this.state.touchedAt >= EMPTY_ROOM_TTL_MS) {
        this.state = null;
        await this.ctx.storage.deleteAll();
        return;
      }
    }
    await this.save();
  }

  // -------------------------------------------------------------- persistence
  async save() {
    this.lastSaveAt = Date.now();
    await this.ctx.storage.put("state", this.state);
    if ((await this.ctx.storage.getAlarm()) === null) {
      await this.ctx.storage.setAlarm(Date.now() + EMPTY_ROOM_TTL_MS + 60_000);
    }
  }

  // ------------------------------------------------------------------ routing
  async handle(op, body) {
    if (op === "create") return this.create(body);
    if (op === "enter") return this.enter(body);
    if (!this.state) {
      const code = text(body.code, "", 8);
      return op === "join"
        ? { status: 404, ok: false, error: `ไม่พบห้องรหัส '${code}' กรุณาตรวจสอบรหัสห้องอีกครั้ง` }
        : { status: 404, ok: false, error: "Room not found" };
    }
    if (op === "join") return this.join(body);
    if (op === "sync") return this.sync(body);
    if (op === "action") return this.action(body);
    return { status: 404, ok: false, error: "Not found" };
  }

  async create(body) {
    if (this.state) return { status: 409, ok: false, error: "Room exists" };
    const id = text(body.player_id, crypto.randomUUID(), 48);
    const name = text(body.name, "Explorer", 24);
    this.state = { room: newRoom(body.code, id), players: {}, events: [], nextEventId: 1, touchedAt: Date.now() };
    this.addPlayer(id, name, 0);
    this.addEvent(name, "create", `${name} สร้างห้องทีมสำรวจ [${body.code}] แล้ว!`);
    await this.save();
    return { ok: true, code: body.code, player_id: id, ...this.snapshot(id, 0) };
  }

  /** The shared room: joins the expedition under way, or starts a new one if everybody left long ago. */
  async enter(body) {
    const now = Date.now();
    const id = text(body.player_id, crypto.randomUUID(), 48);
    const name = text(body.name, "Explorer", 24);
    if (this.state) this.dropStalePlayers(now);
    const { room, players, touchedAt } = this.state || {};
    const empty = !players || Object.keys(players).every((k) => k === id);
    const created = empty && (!room || room.finished || room.hull <= 0 || now - touchedAt > FRESH_AFTER_MS);
    if (created) this.renew(body.code, id, body.vehicle);
    const again = !!this.state.players[id];
    this.addPlayer(id, name, 0);
    if (!this.state.players[this.state.room.host_id]) this.state.room.host_id = id;
    this.state.touchedAt = now;
    if (!again) this.addEvent(name, "join", `${name} เข้าร่วมทีมสำรวจแล้ว`);
    await this.save();
    this.tellOthers(null);
    return { ok: true, code: this.state.room.code, player_id: id, created, ...this.snapshot(id, 0) };
  }

  renew(code, hostId, vehicle) {
    const nextEventId = this.state?.nextEventId || 1; // numbers keep rising, so clients do not skip any
    this.state = { room: newRoom(code, hostId), players: this.state?.players || {}, events: [], nextEventId, touchedAt: Date.now() };
    this.state.room.vehicle = vehicle === "rover" ? "rover" : "polar";
    for (const p of Object.values(this.state.players)) p.drained = { fuel: 0, hull: 0, engine: 0, tires: 0 };
  }

  async join(body) {
    const id = text(body.player_id, crypto.randomUUID(), 48);
    const name = text(body.name, "Crewmate", 24);
    this.dropStalePlayers(Date.now());
    this.addPlayer(id, name, 1);
    this.addEvent(name, "join", `${name} ขึ้นรถ Snow Cruiser เข้าร่วมทีมสำรวจแล้ว!`);
    await this.save();
    return { ok: true, code: this.state.room.code, player_id: id, ...this.snapshot(id, 0) };
  }

  async sync(body) {
    const now = Date.now();
    const { room, players } = this.state;
    const id = text(body.player_id, "", 48);
    if (!id) return { status: 400, ok: false, error: "Missing player_id" };
    const drain = body.drain || null;

    if (!players[id]) {
      // Returning after a long gap: count from here, not from the start of the session.
      this.addPlayer(id, text(body.name, "Crew", 24), 1);
      if (drain) for (const k of DRAIN_KEYS) players[id].drained[k] = Math.max(0, num(drain[k]));
    }
    const me = players[id];
    const p = body.player || {};
    Object.assign(me, {
      name: text(body.name, "Crew", 24),
      mode: num(p.mode), lx: num(p.lx), ly: num(p.ly, 1.28), lz: num(p.lz),
      wx: num(p.wx), wy: num(p.wy), wz: num(p.wz), yaw: num(p.yaw),
      anim: text(p.anim, "idle", 16), room_name: text(p.room_name, "", 64),
      status_text: text(p.status_text, "", 48), is_sleeping: p.is_sleeping ? 1 : 0,
      ts: num(p.ts), last_seen: now,
    });
    this.dropStalePlayers(now);

    const inCharge = this.vehicleOwner() === id;
    if (drain) {
      for (const k of DRAIN_KEYS) {
        const total = Math.max(0, num(drain[k]));
        const fresh = total - me.drained[k];
        if (fresh <= 0) continue;
        me.drained[k] = total;
        // Use reported just before handing over the seat still counts.
        room[k] = Math.max(0, room[k] - fresh);
      }
    }
    if (inCharge && body.vehicle) {
      const v = body.vehicle;
      for (const k of ["vx", "vy", "vz", "heading", "weather", "storm_intensity", "aurora_intensity", "time_of_day"]) {
        room[k] = num(v[k], room[k]);
      }
      room.speed = num(v.speed);
      room.vts = num(v.ts);
      room.pitch = num(v.pitch);
      room.roll = num(v.roll);
      if (!drain) {
        // Game builds released before "drain" existed send final values instead.
        for (const k of DRAIN_KEYS) room[k] = Math.min(room[k], Math.max(0, num(v[k], room[k])));
      }
    }

    this.state.touchedAt = now;
    if (now - this.lastSaveAt >= SAVE_INTERVAL_MS) await this.save();
    if (body.lite) return { ok: true, lite: 1, drain_ack: me.drained, epoch: room.epoch };
    return { ok: true, ...this.snapshot(id, num(body.last_event_id)) };
  }

  async action(body) {
    const { room } = this.state;
    const id = text(body.player_id, "", 48);
    const name = text(body.name, "Crew", 24);
    const action = String(body.action || "");
    const { accepted = true, notice = "", log = true } = this.applyAction(action, id, name, body.payload || {}, room) || {};
    if (accepted && notice && log) this.addEvent(name, action, notice);
    this.state.touchedAt = Date.now();
    if (accepted) await this.save();
    if (action === "leave") return { ok: true, accepted, notice: "" };
    return { ok: true, accepted, notice, ...this.snapshot(id, num(body.last_event_id)) };
  }

  applyAction(action, id, name, payload, room) {
    const refuse = (notice) => ({ accepted: false, notice });
    switch (action) {
      case "claim_driver":
        if (room.driver_id && room.driver_id !== id) {
          return refuse(`ขณะนี้ '${room.driver_name}' กำลังขับรถอยู่ — รอให้เขาลุกจากเบาะเพื่อผลัดกันขับ!`);
        }
        room.driver_id = id;
        room.driver_name = name;
        room.cruiser_door_open = 0;
        return { notice: `${name} ขึ้นประจำที่คนขับรถ Snow Cruiser แล้ว!` };
      case "release_driver":
        if (room.driver_id !== id) return {};
        this.releaseDriver();
        return { notice: `${name} ลุกจากเบาะคนขับแล้ว — ลูกเรือคนอื่นผลัดขึ้นขับแทนได้!` };
      case "repair_smart": {
        if (room.spare_parts < 1) return refuse("อะไหล่ซ่อมรถในคลังกลางหมดแล้ว!");
        room.spare_parts -= 1;
        let key = "tires", label = "ยางล้อยักษ์";
        if (room.engine <= room.hull && room.engine <= room.tires) [key, label] = ["engine", "เครื่องยนต์"];
        else if (room.hull <= room.tires) [key, label] = ["hull", "ตัวถังรถ"];
        room[key] = Math.min(100, room[key] + 38);
        return { notice: `🔧 ${name} ซ่อม${label} (${Math.round(room[key])}%) ในห้องเครื่องเรียบร้อย!` };
      }
      case "cook_and_eat":
        if (room.food < 1) return refuse("เสบียงอาหารในครัวหมดแล้ว!");
        room.food -= 1;
        return { notice: `🍲 ${name} ทำอาหารร้อนกินในห้องครัว (เสบียงเหลือ ${room.food} ชุด)` };
      case "refuel_from_reserve": {
        if (room.reserve_fuel <= 0.5 || room.fuel >= FUEL_TANK - 1) {
          return refuse("ไม่สามารถถ่ายน้ำมันสำรองได้ (ถังหลักเต็มหรือน้ำมันสำรองหมด)");
        }
        const moved = Math.min(FUEL_TANK - room.fuel, room.reserve_fuel, 50);
        room.fuel += moved;
        room.reserve_fuel -= moved;
        return { notice: `⛽ ${name} ถ่ายน้ำมันสำรองเข้าถังหลัก +${Math.round(moved)}L` };
      }
      case "swap_spare_tire":
        if (room.spare_tires < 1) return refuse("ไม่มียางอะไหล่เหลือในห้องเก็บท้ายรถ!");
        room.spare_tires -= 1;
        room.tires = 100;
        return { notice: `🛞 ${name} เปลี่ยนยางอะไหล่ยักษ์ใหม่แล้ว (สภาพยาง 100%)` };
      case "use_medkit":
        if (room.medkits < 1) return refuse("ชุดปฐมพยาบาลหมดแล้ว!");
        room.medkits -= 1;
        return { notice: `🩹 ${name} ใช้ชุดปฐมพยาบาลในห้องพยาบาล` };
      case "sleep_rest": {
        const cost = Math.max(1, room.heater_level) * 1.5;
        if (room.fuel < cost) return refuse("น้ำมันไม่พอเปิดฮีตเตอร์ระหว่างนอนพัก!");
        room.fuel -= cost;
        return { notice: `🛏️ ${name} พักงีบในห้องนอนชั้น 2 เพื่อฟื้นพลังงาน (พร้อมผลัดขับต่อ!)` };
      }
      case "launch_flare":
        if (room.flares < 1) return refuse("ไม่มีพลุส่องสว่างเหลือในคลังแล้ว!");
        room.flares -= 1;
        room.last_flare = {
          id: Date.now(), by: id,
          ox: num(payload.ox, room.vx), oy: num(payload.oy, room.vy + 7.2), oz: num(payload.oz, room.vz),
          fx: num(payload.fx), fy: num(payload.fy), fz: num(payload.fz, -1),
        };
        return { notice: `🎆 ${name} ยิงพลุส่องสว่างขึ้นท้องฟ้าแล้ว! (เหลือ ${room.flares} ลูก)` };
      case "leave":
        delete this.state.players[id];
        if (room.driver_id === id) this.releaseDriver();
        return { notice: `${name} ออกจากห้องแล้ว` };
      case "finish":
        room.finished = 1;
        return {};
      case "new_expedition": {
        // At the end of the road for everyone; earlier only for somebody who is alone.
        if (!room.finished && room.hull > 0 && Object.keys(this.state.players).length > 1) {
          return refuse("ยังมีเพื่อนเล่นอยู่ เริ่มใหม่ได้เมื่อจบภารกิจ");
        }
        this.renew(room.code, room.host_id, payload.vehicle);
        return { notice: `${name} เริ่มการเดินทางครั้งใหม่` };
      }
      case "toggle_door": {
        const door = text(payload.door_id, "", 40);
        const want = payload.open; // newer clients say what they mean, so two people pressing at once agree
        if (door === "exterior") room.cruiser_door_open = want === undefined ? (room.cruiser_door_open ? 0 : 1) : want ? 1 : 0;
        else if (door && (door in room.doors || Object.keys(room.doors).length < 64)) room.doors[door] = !room.doors[door];
        return {};
      }
      case "use_stock": { // what companions eat, use and mend
        for (const k of ["food", "medkits", "spare_parts"]) room[k] = Math.max(0, room[k] - clamp(Math.round(num(payload[k])), 0, 5));
        for (const k of ["hull", "engine", "tires"]) room[k] = Math.min(100, room[k] + clamp(num(payload[k]), 0, 60));
        return {};
      }
      case "cycle_heater":
        room.heater_level = (room.heater_level + 1) % 4;
        return { notice: `🔥 ${name} ปรับฮีตเตอร์เป็นระดับ ${room.heater_level}` };
      case "toggle_lights":
        room.headlights_on = room.headlights_on ? 0 : 1;
        return {};
      case "quick_load":
        room.fuel = FUEL_TANK;
        room.reserve_fuel = Math.max(room.reserve_fuel, 60);
        room.food = Math.max(room.food, 14);
        room.spare_parts = Math.max(room.spare_parts, 10);
        room.spare_tires = 2;
        room.medkits = Math.max(room.medkits, 3);
        room.flares = Math.max(room.flares, 4);
        return { notice: `📦 ${name} ขนเสบียงชุดมาตรฐานขึ้นรถครบแล้ว!` };
      case "add_supplies":
      case "loot_world": {
        const lootId = text(payload.loot_id, "", 40);
        if (action === "loot_world") {
          if (lootId && room.looted[lootId]) return refuse("เสบียงจุดนี้ถูกเพื่อนร่วมทีมเก็บไปแล้ว!");
          if (lootId && Object.keys(room.looted).length < 128) room.looted[lootId] = true;
        }
        const add = (v, whole = true) => {
          const n = clamp(num(v), 0, 500);
          return whole ? Math.round(n) : n;
        };
        const fuel = add(payload.fuel, false);
        const toMain = Math.min(FUEL_TANK - room.fuel, fuel);
        room.fuel += toMain;
        room.reserve_fuel += fuel - toMain + add(payload.reserve_fuel, false);
        room.food += add(payload.food);
        room.spare_parts += add(payload.parts);
        room.spare_tires = Math.min(2, room.spare_tires + add(payload.tires));
        room.medkits += add(payload.medkits);
        room.flares += add(payload.flares);
        const label = text(payload.label, "", 80);
        if (!label) return {};
        return {
          notice: action === "loot_world"
            ? `📦 ${name} เก็บเสบียงจาก ${label} เข้ารถแล้ว!`
            : `📦 ${name} นำ '${label}' เก็บเข้าคลังรถแล้ว!`,
        };
      }
      default:
        return {};
    }
  }

  // ------------------------------------------------------------------ helpers
  addPlayer(id, name, mode) {
    this.state.players[id] = {
      player_id: id, name, mode,
      lx: 0.55, ly: 1.28, lz: 0.1, wx: 7.4, wy: 0, wz: 1, yaw: 0,
      anim: "idle", room_name: "", status_text: "", is_sleeping: 0,
      last_seen: Date.now(),
      drained: { fuel: 0, hull: 0, engine: 0, tires: 0 },
    };
  }

  addEvent(actor, action, message) {
    const { events } = this.state;
    events.push({ id: this.state.nextEventId++, actor_name: actor, action, message, created_at: Date.now() });
    if (events.length > MAX_EVENTS) events.splice(0, events.length - MAX_EVENTS);
  }

  releaseDriver() {
    Object.assign(this.state.room, { driver_id: "", driver_name: "", speed: 0 });
  }

  dropStalePlayers(now) {
    const { players, room } = this.state;
    for (const id of Object.keys(players)) {
      if (now - players[id].last_seen > STALE_MS) delete players[id];
    }
    if (room.driver_id && !players[room.driver_id]) this.releaseDriver();
  }

  /** Who simulates the vehicle right now: driver, else host, else whoever has been here longest. */
  vehicleOwner() {
    const { room, players } = this.state;
    if (room.driver_id && players[room.driver_id]) return room.driver_id;
    if (players[room.host_id]) return room.host_id;
    return Object.keys(players)[0] || "";
  }

  snapshot(forId, lastEventId) {
    const { room, players, events } = this.state;
    const { doors, looted, last_flare, ...plain } = room;
    return {
      room: {
        ...plain,
        doors_json: JSON.stringify(doors),
        looted_json: JSON.stringify(looted),
        last_flare_json: last_flare ? JSON.stringify(last_flare) : "",
        vehicle_owner: this.vehicleOwner(),
      },
      players: Object.values(players).map(({ drained, ...p }) => p),
      events: events.filter((e) => e.id > lastEventId).slice(-20),
      drain_ack: players[forId]?.drained || null,
      server_time: Date.now(),
    };
  }
}
