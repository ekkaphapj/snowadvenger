/**
 * Antarctic Snow Cruiser Auth (Phone + 4-digit PIN) & Co-op Multiplayer Server
 * Powered by Cloudflare Workers + Cloudflare D1 (SQLite)
 */

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
};

let _schemaMigrated = false;

async function ensureRoomColumns(db) {
  if (_schemaMigrated) return;
  const alterStatements = [
    "ALTER TABLE rooms ADD COLUMN time_of_day REAL NOT NULL DEFAULT 8.5",
    "ALTER TABLE rooms ADD COLUMN looted_json TEXT NOT NULL DEFAULT '{}'",
    "ALTER TABLE rooms ADD COLUMN last_flare_json TEXT NOT NULL DEFAULT ''",
  ];
  for (const sql of alterStatements) {
    try {
      await db.prepare(sql).run();
    } catch (_) {
      // Column already exists on migrated databases
    }
  }
  _schemaMigrated = true;
}

function json(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json", ...CORS_HEADERS },
  });
}

function normalizePhone(raw) {
  return String(raw || "").replace(/[^0-9]/g, "");
}

function isValidPhone(phone) {
  return phone.length >= 9 && phone.length <= 15;
}

function isValidPin(pin) {
  return /^\d{4}$/.test(String(pin || "").trim());
}

async function hashPin(salt, pin) {
  const bytes = new TextEncoder().encode(`${salt}:${pin}:snow-cruiser-v1`);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

function makeRoomCode() {
  const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  let out = "";
  for (let i = 0; i < 4; i++) {
    out += chars[Math.floor(Math.random() * chars.length)];
  }
  return out;
}

async function addEvent(db, code, actorName, action, message) {
  await db
    .prepare(
      "INSERT INTO events (room_code, actor_name, action, message, created_at) VALUES (?, ?, ?, ?, ?)"
    )
    .bind(code, actorName || "Crew", action, message, Date.now())
    .run();
}

async function fetchSnapshot(db, code, lastEventId = 0) {
  const now = Date.now();
  const staleCutoff = now - 25000;

  await db
    .prepare("DELETE FROM players WHERE room_code = ? AND last_seen < ?")
    .bind(code, staleCutoff)
    .run();

  let room = await db
    .prepare("SELECT * FROM rooms WHERE code = ?")
    .bind(code)
    .first();
  if (!room) return null;

  const playersRes = await db
    .prepare("SELECT * FROM players WHERE room_code = ? ORDER BY name ASC")
    .bind(code)
    .all();
  const players = playersRes.results || [];

  if (room.driver_id && !players.some((p) => p.player_id === room.driver_id)) {
    await db
      .prepare("UPDATE rooms SET driver_id = '', driver_name = '', speed = 0.0, updated_at = ? WHERE code = ?")
      .bind(now, code)
      .run();
    room.driver_id = "";
    room.driver_name = "";
    room.speed = 0.0;
  }

  const eventsRes = await db
    .prepare(
      "SELECT id, actor_name, action, message, created_at FROM events WHERE room_code = ? AND id > ? ORDER BY id ASC LIMIT 20"
    )
    .bind(code, lastEventId)
    .all();

  return {
    room,
    players,
    events: eventsRes.results || [],
    server_time: now,
  };
}

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, "");
    const db = env.DB;

    try {
      await ensureRoomColumns(db);

      if (path === "/api/health" && request.method === "GET") {
        return json({ ok: true, service: "snow-cruiser-coop-d1", auth: "phone-pin4", time: Date.now() });
      }

      // ==============================================================
      // AUTH: PHONE NUMBER + 4-DIGIT PIN (Cloudflare D1)
      // ==============================================================
      if (path === "/api/auth/register" && request.method === "POST") {
        const body = await request.json();
        const phone = normalizePhone(body.phone);
        const pin = String(body.pin || "").trim();
        let displayName = String(body.display_name || "").trim().slice(0, 24);

        if (!isValidPhone(phone)) {
          return json({ ok: false, error: "กรุณากรอกเบอร์โทรศัพท์ 9-15 หลัก (เช่น 0812345678)" }, 400);
        }
        if (!isValidPin(pin)) {
          return json({ ok: false, error: "กรุณากรอกรหัส PIN ตัวเลข 4 หลักเท่านั้น" }, 400);
        }
        if (!displayName) {
          displayName = `Explorer-${phone.slice(-4)}`;
        }

        const existing = await db.prepare("SELECT phone FROM users WHERE phone = ?").bind(phone).first();
        if (existing) {
          return json({ ok: false, error: "เบอร์โทรนี้ลงทะเบียนไว้แล้ว กรุณากด 'เข้าสู่ระบบ'" }, 409);
        }

        const salt = crypto.randomUUID().replace(/-/g, "").slice(0, 16);
        const pinHash = await hashPin(salt, pin);
        const now = Date.now();

        await db
          .prepare(
            "INSERT INTO users (phone, pin_hash, pin_salt, display_name, created_at, last_login) VALUES (?, ?, ?, ?, ?, ?)"
          )
          .bind(phone, pinHash, salt, displayName, now, now)
          .run();

        return json({
          ok: true,
          user: {
            phone,
            display_name: displayName,
            expeditions_won: 0,
            best_distance: 0,
          },
        });
      }

      if (path === "/api/auth/login" && request.method === "POST") {
        const body = await request.json();
        const phone = normalizePhone(body.phone);
        const pin = String(body.pin || "").trim();

        if (!isValidPhone(phone)) {
          return json({ ok: false, error: "กรุณากรอกเบอร์โทรศัพท์ให้ถูกต้อง (9-15 หลัก)" }, 400);
        }
        if (!isValidPin(pin)) {
          return json({ ok: false, error: "กรุณากรอกรหัส PIN ตัวเลข 4 หลัก" }, 400);
        }

        const user = await db
          .prepare("SELECT phone, pin_hash, pin_salt, display_name, expeditions_won, best_distance FROM users WHERE phone = ?")
          .bind(phone)
          .first();

        if (!user) {
          return json({ ok: false, error: "ไม่พบเบอร์โทรนี้ในระบบ กรุณากด 'สมัครสมาชิกใหม่'" }, 404);
        }

        const checkHash = await hashPin(user.pin_salt, pin);
        if (checkHash !== user.pin_hash) {
          return json({ ok: false, error: "รหัส PIN 4 หลักไม่ถูกต้อง กรุณาลองอีกครั้ง" }, 401);
        }

        await db.prepare("UPDATE users SET last_login = ? WHERE phone = ?").bind(Date.now(), phone).run();

        return json({
          ok: true,
          user: {
            phone: user.phone,
            display_name: user.display_name,
            expeditions_won: user.expeditions_won,
            best_distance: user.best_distance,
          },
        });
      }

      if (path === "/api/auth/save_progress" && request.method === "POST") {
        const body = await request.json();
        const phone = normalizePhone(body.phone);
        const dist = Math.max(0, Number(body.distance || 0));
        const won = body.won ? 1 : 0;
        if (isValidPhone(phone)) {
          await db
            .prepare(
              "UPDATE users SET best_distance = MAX(best_distance, ?), expeditions_won = expeditions_won + ?, last_login = ? WHERE phone = ?"
            )
            .bind(dist, won, Date.now(), phone)
            .run();
        }
        return json({ ok: true });
      }

      // ==============================================================
      // CO-OP MULTIPLAYER ROOMS (Cloudflare D1)
      // ==============================================================
      if (path === "/api/rooms" && request.method === "GET") {
        const cutoff = Date.now() - 30 * 60 * 1000;
        const res = await db
          .prepare(
            `SELECT r.code, r.driver_name, r.vz, r.updated_at,
                    (SELECT COUNT(*) FROM players p WHERE p.room_code = r.code AND p.last_seen > ?) AS player_count
             FROM rooms r
             WHERE r.updated_at > ?
             ORDER BY r.updated_at DESC LIMIT 12`
          )
          .bind(Date.now() - 25000, cutoff)
          .all();
        return json({ ok: true, rooms: res.results || [] });
      }

      if (path === "/api/rooms/create" && request.method === "POST") {
        const body = await request.json();
        const playerId = String(body.player_id || crypto.randomUUID()).slice(0, 48);
        const playerName = String(body.name || "Explorer").trim().slice(0, 24) || "Explorer";
        const now = Date.now();
        let code = makeRoomCode();
        for (let tries = 0; tries < 5; tries++) {
          const exists = await db.prepare("SELECT code FROM rooms WHERE code = ?").bind(code).first();
          if (!exists) break;
          code = makeRoomCode();
        }

        await db.prepare("INSERT INTO rooms (code, host_id, updated_at) VALUES (?, ?, ?)").bind(code, playerId, now).run();
        await db
          .prepare("INSERT INTO players (room_code, player_id, name, mode, last_seen) VALUES (?, ?, ?, 0, ?)")
          .bind(code, playerId, playerName, now)
          .run();

        await addEvent(db, code, playerName, "create", `${playerName} สร้างห้องทีมสำรวจ [${code}] แล้ว!`);
        const snap = await fetchSnapshot(db, code, 0);
        return json({ ok: true, code, player_id: playerId, ...snap });
      }

      if (path === "/api/rooms/join" && request.method === "POST") {
        const body = await request.json();
        const code = String(body.code || "").trim().toUpperCase().slice(0, 8);
        const playerId = String(body.player_id || crypto.randomUUID()).slice(0, 48);
        const playerName = String(body.name || "Crewmate").trim().slice(0, 24) || "Crewmate";
        const now = Date.now();

        const room = await db.prepare("SELECT code FROM rooms WHERE code = ?").bind(code).first();
        if (!room) {
          return json({ ok: false, error: `ไม่พบห้องรหัส '${code}' กรุณาตรวจสอบรหัสห้องอีกครั้ง` }, 404);
        }

        await db
          .prepare(
            `INSERT INTO players (room_code, player_id, name, mode, lx, ly, lz, last_seen)
             VALUES (?, ?, ?, 1, 0.55, 1.28, 0.10, ?)
             ON CONFLICT(room_code, player_id) DO UPDATE SET name=excluded.name, last_seen=excluded.last_seen`
          )
          .bind(code, playerId, playerName, now)
          .run();

        await addEvent(db, code, playerName, "join", `${playerName} ขึ้นรถ Snow Cruiser เข้าร่วมทีมสำรวจแล้ว!`);
        const snap = await fetchSnapshot(db, code, 0);
        return json({ ok: true, code, player_id: playerId, ...snap });
      }

      const syncMatch = path.match(/^\/api\/rooms\/([A-Z0-9]+)\/sync$/i);
      if (syncMatch && request.method === "POST") {
        const code = syncMatch[1].toUpperCase();
        const body = await request.json();
        const playerId = String(body.player_id || "");
        const playerName = String(body.name || "Crew").slice(0, 24);
        const lastEventId = Number(body.last_event_id || 0);
        const now = Date.now();

        const room = await db.prepare("SELECT * FROM rooms WHERE code = ?").bind(code).first();
        if (!room) {
          return json({ ok: false, error: "Room not found" }, 404);
        }

        const p = body.player || {};
        await db
          .prepare(
            `INSERT INTO players (room_code, player_id, name, mode, lx, ly, lz, wx, wy, wz, yaw, anim, room_name, status_text, is_sleeping, last_seen)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
             ON CONFLICT(room_code, player_id) DO UPDATE SET
               name=excluded.name, mode=excluded.mode,
               lx=excluded.lx, ly=excluded.ly, lz=excluded.lz,
               wx=excluded.wx, wy=excluded.wy, wz=excluded.wz,
               yaw=excluded.yaw, anim=excluded.anim,
               room_name=excluded.room_name, status_text=excluded.status_text,
               is_sleeping=excluded.is_sleeping, last_seen=excluded.last_seen`
          )
          .bind(
            code, playerId, playerName,
            Number(p.mode || 0),
            Number(p.lx || 0), Number(p.ly || 1.28), Number(p.lz || 0),
            Number(p.wx || 0), Number(p.wy || 0), Number(p.wz || 0),
            Number(p.yaw || 0),
            String(p.anim || "idle").slice(0, 16),
            String(p.room_name || "").slice(0, 64),
            String(p.status_text || "").slice(0, 48),
            p.is_sleeping ? 1 : 0,
            now
          )
          .run();

        const isDriver = room.driver_id === playerId;
        const isHostIdle = !room.driver_id && room.host_id === playerId;
        if ((isDriver || isHostIdle) && body.vehicle) {
          const v = body.vehicle;
          const nextFuel = Math.min(room.fuel, Math.max(0, Number(v.fuel ?? room.fuel)));
          const nextHull = Math.min(room.hull, Math.max(0, Number(v.hull ?? room.hull)));
          const nextEngine = Math.min(room.engine, Math.max(0, Number(v.engine ?? room.engine)));
          const nextTires = Math.min(room.tires, Math.max(0, Number(v.tires ?? room.tires)));

          await db
            .prepare(
              `UPDATE rooms SET
                 vx=?, vy=?, vz=?, heading=?, speed=?, pitch=?, roll=?,
                 fuel=?, hull=?, engine=?, tires=?,
                 weather=?, storm_intensity=?, aurora_intensity=?, time_of_day=?, updated_at=?
               WHERE code=?`
            )
            .bind(
              Number(v.vx ?? room.vx), Number(v.vy ?? room.vy), Number(v.vz ?? room.vz),
              Number(v.heading ?? room.heading), Number(v.speed ?? 0),
              Number(v.pitch ?? 0), Number(v.roll ?? 0),
              nextFuel, nextHull, nextEngine, nextTires,
              Number(v.weather ?? room.weather),
              Number(v.storm_intensity ?? room.storm_intensity),
              Number(v.aurora_intensity ?? room.aurora_intensity),
              Number(v.time_of_day ?? room.time_of_day ?? 8.5),
              now, code
            )
            .run();
        } else {
          await db.prepare("UPDATE rooms SET updated_at=? WHERE code=?").bind(now, code).run();
        }

        const snap = await fetchSnapshot(db, code, lastEventId);
        return json({ ok: true, ...snap });
      }

      const actMatch = path.match(/^\/api\/rooms\/([A-Z0-9]+)\/action$/i);
      if (actMatch && request.method === "POST") {
        const code = actMatch[1].toUpperCase();
        const body = await request.json();
        const playerId = String(body.player_id || "");
        const playerName = String(body.name || "Crew").slice(0, 24);
        const action = String(body.action || "");
        const payload = body.payload || {};
        const now = Date.now();

        const room = await db.prepare("SELECT * FROM rooms WHERE code = ?").bind(code).first();
        if (!room) return json({ ok: false, error: "Room not found" }, 404);

        let notice = "";
        let accepted = true;

        if (action === "claim_driver") {
          if (room.driver_id && room.driver_id !== playerId) {
            accepted = false;
            notice = `ขณะนี้ '${room.driver_name}' กำลังขับรถอยู่ — รอให้เขาลุกจากเบาะเพื่อผลัดกันขับ!`;
          } else {
            await db
              .prepare("UPDATE rooms SET driver_id=?, driver_name=?, cruiser_door_open=0, updated_at=? WHERE code=?")
              .bind(playerId, playerName, now, code)
              .run();
            notice = `${playerName} ขึ้นประจำที่คนขับรถ Snow Cruiser แล้ว!`;
            await addEvent(db, code, playerName, action, notice);
          }
        } else if (action === "release_driver") {
          if (room.driver_id === playerId) {
            await db
              .prepare("UPDATE rooms SET driver_id='', driver_name='', speed=0.0, updated_at=? WHERE code=?")
              .bind(now, code)
              .run();
            notice = `${playerName} ลุกจากเบาะคนขับแล้ว — ลูกเรือคนอื่นผลัดขึ้นขับแทนได้!`;
            await addEvent(db, code, playerName, action, notice);
          }
        } else if (action === "repair_smart") {
          if (room.spare_parts < 1) {
            accepted = false;
            notice = "อะไหล่ซ่อมรถในคลังกลางหมดแล้ว!";
          } else {
            let eng = room.engine;
            let hull = room.hull;
            let tires = room.tires;
            let partLabel = "เครื่องยนต์";
            if (eng <= hull && eng <= tires) {
              eng = Math.min(100, eng + 38);
              partLabel = `เครื่องยนต์ (${Math.round(eng)}%)`;
            } else if (hull <= tires) {
              hull = Math.min(100, hull + 38);
              partLabel = `ตัวถังรถ (${Math.round(hull)}%)`;
            } else {
              tires = Math.min(100, tires + 38);
              partLabel = `ยางล้อยักษ์ (${Math.round(tires)}%)`;
            }
            await db
              .prepare("UPDATE rooms SET spare_parts=spare_parts-1, engine=?, hull=?, tires=?, updated_at=? WHERE code=?")
              .bind(eng, hull, tires, now, code)
              .run();
            notice = `🔧 ${playerName} ซ่อม${partLabel} ในห้องเครื่องเรียบร้อย!`;
            await addEvent(db, code, playerName, action, notice);
          }
        } else if (action === "cook_and_eat") {
          if (room.food < 1) {
            accepted = false;
            notice = "เสบียงอาหารในครัวหมดแล้ว!";
          } else {
            await db.prepare("UPDATE rooms SET food=food-1, updated_at=? WHERE code=?").bind(now, code).run();
            notice = `🍲 ${playerName} ทำอาหารร้อนกินในห้องครัว (เสบียงเหลือ ${room.food - 1} ชุด)`;
            await addEvent(db, code, playerName, action, notice);
          }
        } else if (action === "refuel_from_reserve") {
          if (room.reserve_fuel <= 0.5 || room.fuel >= 199) {
            accepted = false;
            notice = "ไม่สามารถถ่ายน้ำมันสำรองได้ (ถังหลักเต็มหรือน้ำมันสำรองหมด)";
          } else {
            const transfer = Math.min(200 - room.fuel, Math.min(room.reserve_fuel, 50));
            await db
              .prepare("UPDATE rooms SET fuel=fuel+?, reserve_fuel=reserve_fuel-?, updated_at=? WHERE code=?")
              .bind(transfer, transfer, now, code)
              .run();
            notice = `⛽ ${playerName} ถ่ายน้ำมันสำรองเข้าถังหลัก +${Math.round(transfer)}L`;
            await addEvent(db, code, playerName, action, notice);
          }
        } else if (action === "swap_spare_tire") {
          if (room.spare_tires < 1) {
            accepted = false;
            notice = "ไม่มียางอะไหล่เหลือในห้องเก็บท้ายรถ!";
          } else {
            await db
              .prepare("UPDATE rooms SET spare_tires=spare_tires-1, tires=100.0, updated_at=? WHERE code=?")
              .bind(now, code)
              .run();
            notice = `🛞 ${playerName} เปลี่ยนยางอะไหล่ยักษ์ใหม่แล้ว (สภาพยาง 100%)`;
            await addEvent(db, code, playerName, action, notice);
          }
        } else if (action === "use_medkit") {
          if (room.medkits < 1) {
            accepted = false;
            notice = "ชุดปฐมพยาบาลหมดแล้ว!";
          } else {
            await db.prepare("UPDATE rooms SET medkits=medkits-1, updated_at=? WHERE code=?").bind(now, code).run();
            notice = `🩹 ${playerName} ใช้ชุดปฐมพยาบาลในห้องพยาบาล`;
            await addEvent(db, code, playerName, action, notice);
          }
        } else if (action === "sleep_rest") {
          const sleepFuel = Math.max(1, Number(room.heater_level || 1)) * 1.5;
          if (room.fuel < sleepFuel) {
            accepted = false;
            notice = "น้ำมันไม่พอเปิดฮีตเตอร์ระหว่างนอนพัก!";
          } else {
            await db
              .prepare("UPDATE rooms SET fuel=MAX(0, fuel-?), updated_at=? WHERE code=?")
              .bind(sleepFuel, now, code)
              .run();
            notice = `🛏️ ${playerName} พักงีบในห้องนอนชั้น 2 เพื่อฟื้นพลังงาน (พร้อมผลัดขับต่อ!)`;
            await addEvent(db, code, playerName, action, notice);
          }
        } else if (action === "launch_flare") {
          if (room.flares < 1) {
            accepted = false;
            notice = "ไม่มีพลุส่องสว่างเหลือในคลังแล้ว!";
          } else {
            const flareData = {
              id: now,
              by: playerId,
              ox: Number(payload.ox || room.vx || 0),
              oy: Number(payload.oy || (room.vy || 0) + 7.2),
              oz: Number(payload.oz || room.vz || 0),
              fx: Number(payload.fx || 0),
              fy: Number(payload.fy || 0),
              fz: Number(payload.fz || -1),
            };
            await db
              .prepare("UPDATE rooms SET flares=flares-1, last_flare_json=?, updated_at=? WHERE code=?")
              .bind(JSON.stringify(flareData), now, code)
              .run();
            notice = `🎆 ${playerName} ยิงพลุส่องสว่างขึ้นท้องฟ้าแล้ว! (เหลือ ${room.flares - 1} ลูก)`;
            await addEvent(db, code, playerName, action, notice);
          }
        } else if (action === "toggle_door") {
          const doorId = String(payload.door_id || "");
          if (doorId === "exterior") {
            const nextOpen = room.cruiser_door_open ? 0 : 1;
            await db.prepare("UPDATE rooms SET cruiser_door_open=?, updated_at=? WHERE code=?").bind(nextOpen, now, code).run();
          } else if (doorId) {
            let doors = {};
            try { doors = JSON.parse(room.doors_json || "{}"); } catch (_) {}
            doors[doorId] = !doors[doorId];
            await db.prepare("UPDATE rooms SET doors_json=?, updated_at=? WHERE code=?").bind(JSON.stringify(doors), now, code).run();
          }
        } else if (action === "cycle_heater") {
          const nextH = (room.heater_level + 1) % 4;
          await db.prepare("UPDATE rooms SET heater_level=?, updated_at=? WHERE code=?").bind(nextH, now, code).run();
          notice = `🔥 ${playerName} ปรับฮีตเตอร์เป็นระดับ ${nextH}`;
          await addEvent(db, code, playerName, action, notice);
        } else if (action === "toggle_lights") {
          const nextL = room.headlights_on ? 0 : 1;
          await db.prepare("UPDATE rooms SET headlights_on=?, updated_at=? WHERE code=?").bind(nextL, now, code).run();
        } else if (action === "quick_load") {
          await db
            .prepare(
              `UPDATE rooms SET fuel=200.0, reserve_fuel=MAX(reserve_fuel, 60.0), food=MAX(food, 14),
               spare_parts=MAX(spare_parts, 10), spare_tires=2, medkits=MAX(medkits, 3), flares=MAX(flares, 4), updated_at=? WHERE code=?`
            )
            .bind(now, code)
            .run();
          notice = `📦 ${playerName} ขนเสบียงชุดมาตรฐานขึ้นรถครบแล้ว!`;
          await addEvent(db, code, playerName, action, notice);
        } else if (action === "add_supplies" || action === "loot_world") {
          let looted = {};
          try { looted = JSON.parse(room.looted_json || "{}"); } catch (_) {}
          const lootId = String(payload.loot_id || "");
          if (action === "loot_world" && lootId && looted[lootId]) {
            accepted = false;
            notice = "เสบียงจุดนี้ถูกเพื่อนร่วมทีมเก็บไปแล้ว!";
          } else {
            if (lootId) {
              looted[lootId] = true;
            }
            const dFuel = Math.max(0, Number(payload.fuel || 0));
            const dResFuel = Math.max(0, Number(payload.reserve_fuel || 0));
            const spaceMain = Math.max(0, 200.0 - Number(room.fuel || 0));
            const toMain = Math.min(spaceMain, dFuel);
            const toReserve = Math.max(0, dFuel - toMain) + dResFuel;

            const dFood = Math.max(0, Math.round(Number(payload.food || 0)));
            const dParts = Math.max(0, Math.round(Number(payload.parts || 0)));
            const dTires = Math.max(0, Math.round(Number(payload.tires || 0)));
            const dMed = Math.max(0, Math.round(Number(payload.medkits || 0)));
            const dFlares = Math.max(0, Math.round(Number(payload.flares || 0)));

            await db
              .prepare(
                `UPDATE rooms SET
                   fuel=MIN(200.0, fuel+?), reserve_fuel=reserve_fuel+?, food=food+?, spare_parts=spare_parts+?,
                   spare_tires=MIN(2, spare_tires+?), medkits=medkits+?, flares=flares+?,
                   looted_json=?, updated_at=?
                 WHERE code=?`
              )
              .bind(toMain, toReserve, dFood, dParts, dTires, dMed, dFlares, JSON.stringify(looted), now, code)
              .run();
            if (payload.label) {
              notice = action === "loot_world"
                ? `📦 ${playerName} เก็บเสบียงจาก ${payload.label} เข้ารถแล้ว!`
                : `📦 ${playerName} นำ '${payload.label}' เก็บเข้าคลังรถแล้ว!`;
              await addEvent(db, code, playerName, action, notice);
            }
          }
        }

        const snap = await fetchSnapshot(db, code, Number(body.last_event_id || 0));
        return json({ ok: true, accepted, notice, ...snap });
      }

      return json({ ok: false, error: "Not found" }, 404);
    } catch (err) {
      return json({ ok: false, error: String(err && err.message ? err.message : err) }, 500);
    }
  },
};
