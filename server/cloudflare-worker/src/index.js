/**
 * Antarctic Snow Cruiser Auth (Phone + 4-digit PIN) & Co-op Multiplayer Server
 *
 * - D1 holds accounts only (a few rows per login / finished expedition).
 * - Every co-op room lives in its own Durable Object (see room.js), so the
 *   position updates sent several times a second never touch D1.
 */

import { CoopRoom } from "./room.js";
export { CoopRoom };

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
};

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

const SHARED_ROOM = "ALPHA";

function makeRoomCode() {
  const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  let out = "";
  for (let i = 0; i < 4; i++) {
    out += chars[Math.floor(Math.random() * chars.length)];
  }
  return out;
}

function roomStub(env, code) {
  return env.ROOMS.get(env.ROOMS.idFromName(code));
}

function callRoom(env, code, op, body) {
  return roomStub(env, code).fetch(`https://room/${op}`, {
    method: "POST",
    body: JSON.stringify({ ...body, code }),
  });
}

async function withCors(res) {
  return json(await res.json(), res.status);
}

// What each player's explorer looks like: five characters such as "m0100".
const LOOK = /^[mf][0-9]{4}$/;

async function readLook(db, phone) {
  try {
    const row = await db.prepare("SELECT look FROM looks WHERE phone = ?").bind(phone).first();
    return row ? row.look : "";
  } catch (e) {
    return ""; // table not created yet
  }
}

async function saveLook(db, phone, look) {
  const write = () => db.prepare("INSERT INTO looks (phone, look) VALUES (?, ?) ON CONFLICT(phone) DO UPDATE SET look = excluded.look").bind(phone, look).run();
  try {
    await write();
  } catch (e) {
    await db.prepare("CREATE TABLE IF NOT EXISTS looks (phone TEXT PRIMARY KEY, look TEXT NOT NULL)").run();
    await write();
  }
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
            look: await readLook(db, phone),
          },
        });
      }

      if (path === "/api/auth/look" && request.method === "POST") {
        const body = await request.json();
        const phone = normalizePhone(body.phone);
        const look = String(body.look || "");
        if (!isValidPhone(phone) || !LOOK.test(look)) return json({ ok: false }, 400);
        const user = await db.prepare("SELECT phone FROM users WHERE phone = ?").bind(phone).first();
        if (user) await saveLook(db, phone, look);
        return json({ ok: !!user });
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
      // CO-OP MULTIPLAYER ROOMS (Durable Objects, no D1 queries)
      // ==============================================================
      // Everybody plays in the same room: no codes to pass around.
      if (path === "/api/rooms/enter" && request.method === "POST") {
        return withCors(await callRoom(env, SHARED_ROOM, "enter", await request.json()));
      }

      // Private rooms, still used by game builds from before the shared room.
      if (path === "/api/rooms/create" && request.method === "POST") {
        const body = await request.json();
        for (let tries = 0; tries < 6; tries++) {
          const res = await callRoom(env, makeRoomCode(), "create", body);
          if (res.status !== 409) return withCors(res);
        }
        return json({ ok: false, error: "สร้างห้องไม่สำเร็จ กรุณาลองใหม่อีกครั้ง" }, 503);
      }

      if (path === "/api/rooms/join" && request.method === "POST") {
        const body = await request.json();
        const code = String(body.code || "").trim().toUpperCase();
        if (!/^[A-Z0-9]{4,8}$/.test(code)) {
          return json({ ok: false, error: `ไม่พบห้องรหัส '${code.slice(0, 8)}' กรุณาตรวจสอบรหัสห้องอีกครั้ง` }, 404);
        }
        return withCors(await callRoom(env, code, "join", body));
      }

      const roomMatch = path.match(/^\/api\/rooms\/([A-Z0-9]{4,8})\/(ws|sync|action)$/i);
      if (roomMatch) {
        const code = roomMatch[1].toUpperCase();
        const op = roomMatch[2].toLowerCase();
        if (op === "ws") {
          if (request.headers.get("Upgrade") !== "websocket") {
            return json({ ok: false, error: "Expected WebSocket" }, 426);
          }
          return roomStub(env, code).fetch(request);
        }
        // Plain HTTP stays available for older game builds and networks that block WebSockets.
        if (request.method === "POST") {
          return withCors(await callRoom(env, code, op, await request.json()));
        }
      }

      return json({ ok: false, error: "Not found" }, 404);
    } catch (err) {
      return json({ ok: false, error: String(err && err.message ? err.message : err) }, 500);
    }
  },
};
