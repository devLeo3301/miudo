"use strict";

const admin = require("firebase-admin");
const crypto = require("crypto");

function getDb() {
  if (!admin.apps.length) {
    const raw = process.env.FIREBASE_SERVICE_ACCOUNT_JSON;
    if (!raw) throw new Error("FIREBASE_SERVICE_ACCOUNT_JSON not configured.");
    const parsed = JSON.parse(raw);
    if (parsed.private_key) {
      parsed.private_key = parsed.private_key.replace(/\\n/g, "\n");
    }
    admin.initializeApp({ credential: admin.credential.cert(parsed) });
  }
  return admin.firestore();
}

function generateProtocol(date = new Date()) {
  const y = String(date.getUTCFullYear()).padStart(4, "0");
  const m = String(date.getUTCMonth() + 1).padStart(2, "0");
  const d = String(date.getUTCDate()).padStart(2, "0");
  const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  const bytes = crypto.randomBytes(4);
  let suffix = "";
  for (let i = 0; i < 4; i++) {
    suffix += chars[bytes[i] % chars.length];
  }
  return `MD-${y}${m}${d}-${suffix}`;
}

module.exports = async function handler(req, res) {
  res.setHeader("Access-Control-Allow-Origin", "*");
  res.setHeader("Access-Control-Allow-Methods", "POST, OPTIONS");
  res.setHeader("Access-Control-Allow-Headers", "Content-Type, Authorization");
  if (req.method === "OPTIONS") return res.status(200).end();
  if (req.method !== "POST") {
    return res.status(405).json({ error: "Method not allowed" });
  }

  try {
    const db = getDb();
    const bearer = /^Bearer (.+)$/i.exec(req.headers.authorization || "");
    if (!bearer) {
      return res.status(401).json({ error: "Missing authorization token" });
    }
    let identity;
    try {
      identity = await admin.auth().verifyIdToken(bearer[1]);
    } catch (_) {
      return res.status(401).json({ error: "Invalid authorization token" });
    }

    const { familyId, ticketId } = req.body || {};
    if (!familyId || !ticketId) {
      return res.status(400).json({ error: "Missing familyId or ticketId" });
    }

    const ticketRef = db
      .collection("families")
      .doc(familyId)
      .collection("ai_tickets")
      .doc(ticketId);

    const result = await db.runTransaction(async (tx) => {
      const snap = await tx.get(ticketRef);
      if (!snap.exists) {
        return { code: 404, body: { error: "Ticket not found" } };
      }
      const data = snap.data();
      if (data.ownerUid !== identity.uid) {
        return { code: 403, body: { error: "Forbidden" } };
      }
      if (data.status === "closed") {
        return {
          code: 200,
          body: { protocol: data.protocol, status: "closed" },
        };
      }

      const protocol = generateProtocol();
      const now = admin.firestore.FieldValue.serverTimestamp();
      tx.update(ticketRef, {
        status: "closed",
        protocol,
        closedAt: now,
        updatedAt: now,
      });
      return { code: 200, body: { protocol, status: "closed" } };
    });

    return res.status(result.code).json(result.body);
  } catch (err) {
    console.error("bot_close error:", err);
    return res.status(500).json({ error: err.message || "Internal error" });
  }
};
