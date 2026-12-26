"use strict";

const admin = require("firebase-admin");

const PREFERRED_GEMINI_MODELS = [
  process.env.GEMINI_MODEL || "gemini-3.5-flash-lite",
  "gemini-3.6-flash",
].filter((m, i, arr) => m && arr.indexOf(m) === i);
const MAX_HISTORY_MESSAGES = 20;
const MAX_CONTENT_LENGTH = 2000;

function formatBRL(cents) {
  const value = (Number(cents || 0) / 100).toFixed(2).replace(".", ",");
  return `R$ ${value}`;
}

/**
 * Reads family planning data directly via Admin SDK (minimized, no emails/UIDs)
 * so the model never relies on untrusted client-supplied summaries.
 */
async function buildServerFamilyContext(db, familyId) {
  const familyRef = db.collection("families").doc(familyId);
  const [membersSnap, billsSnap, boxesSnap, cardsSnap, snapshotsSnap] =
    await Promise.all([
      familyRef.collection("members").get(),
      familyRef.collection("bills").get(),
      familyRef.collection("boxes").get(),
      familyRef.collection("cards").get(),
      familyRef.collection("plan_snapshots").orderBy("__name__", "desc").limit(3).get(),
    ]);

  const lines = [];
  if (!membersSnap.empty) {
    const members = membersSnap.docs.map((d) => {
      const m = d.data();
      const freq = m.incomeFrequency === "weekly" ? "semanal" : "mensal";
      return `${m.name || "Membro"} (${freq}, renda ${formatBRL(m.incomeCents)})`;
    });
    lines.push(`Membros da família: ${members.join("; ")}.`);
  }
  if (!billsSnap.empty) {
    const bills = billsSnap.docs.map((d) => {
      const b = d.data();
      return `${b.name || "Conta"} (${formatBRL(b.amountCents || b.monthlyAmountCents)}/mês, dia ${b.dueDay || "?"})`;
    });
    lines.push(`Contas cadastradas: ${bills.join("; ")}.`);
  }
  if (!boxesSnap.empty) {
    const boxes = boxesSnap.docs.map((d) => {
      const b = d.data();
      return `${b.name || "Caixinha"} (saldo ${formatBRL(b.balanceCents || b.currentCents)}, meta ${formatBRL(b.targetCents)})`;
    });
    lines.push(`Caixinhas e metas: ${boxes.join("; ")}.`);
  }
  if (!cardsSnap.empty) {
    const cards = cardsSnap.docs.map((d) => {
      const c = d.data();
      return `${c.name || "Cartão"} (fecha dia ${c.closingDay || "?"}, vence dia ${c.dueDay || "?"})`;
    });
    lines.push(`Cartões: ${cards.join("; ")}.`);
  }
  if (!snapshotsSnap.empty) {
    lines.push(`Meses com planejamento salvo: ${snapshotsSnap.docs.map((d) => d.id).join(", ")}.`);
  }
  return lines.join("\n").trim();
}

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

function buildSystemPrompt(serverContext) {
  const base =
    "Você é o Miu, assistente financeiro amigável do aplicativo Miúdo. " +
    "Responda sempre em português do Brasil, de forma curta, acolhedora e prática. " +
    "Use apenas dados da família fornecidos abaixo; se algum mês ou dado não estiver disponível, avise com honestidade sem inventar números. " +
    "Mantenha continuidade com as mensagens anteriores deste mesmo atendimento.";
  if (!serverContext) return base;
  return `${base}\n\nDados reais e atualizados da família:\n${serverContext}`;
}

async function callGemini({ apiKey, model, systemPrompt, history }) {
  const url =
    `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent` +
    `?key=${encodeURIComponent(apiKey)}`;

  const contents = history.map((msg) => ({
    role: msg.role === "assistant" ? "model" : "user",
    parts: [{ text: String(msg.content || "") }],
  }));

  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 8500);
  try {
    const res = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      signal: controller.signal,
      body: JSON.stringify({
        systemInstruction: { parts: [{ text: systemPrompt }] },
        contents,
        generationConfig: {
          temperature: 0.6,
          maxOutputTokens: 1024,
          ...(model.includes("3.6")
            ? { thinkingConfig: { thinkingBudget: 0 } }
            : {}),
        },
      }),
    });

    if (!res.ok) {
      const errText = await res.text();
      throw new Error(`Gemini API ${res.status}: ${errText.slice(0, 200)}`);
    }

    const data = await res.json();
    const text = data?.candidates?.[0]?.content?.parts
      ?.filter((p) => !p.thought && typeof p.text === "string")
      .map((p) => p.text)
      .join("")
      .trim();
    if (!text) throw new Error("Empty Gemini response.");
    return text;
  } finally {
    clearTimeout(timeout);
  }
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

    const { familyId, ticketId, content } = req.body || {};
    const trimmed = String(content || "").trim();
    if (!familyId || !ticketId || !trimmed) {
      return res.status(400).json({ error: "Missing required fields" });
    }
    if (trimmed.length > MAX_CONTENT_LENGTH) {
      return res.status(400).json({ error: "Message too long" });
    }

    const familySnap = await db.collection("families").doc(familyId).get();
    if (!familySnap.exists) {
      return res.status(404).json({ error: "Family not found" });
    }
    const familyData = familySnap.data() || {};
    if (
      Array.isArray(familyData.memberIds) &&
      !familyData.memberIds.includes(identity.uid)
    ) {
      return res.status(403).json({ error: "Forbidden" });
    }

    const ticketRef = db
      .collection("families")
      .doc(familyId)
      .collection("ai_tickets")
      .doc(ticketId);
    const ticketSnap = await ticketRef.get();
    if (!ticketSnap.exists) {
      return res.status(404).json({ error: "Ticket not found" });
    }
    const ticket = ticketSnap.data();
    if (ticket.ownerUid !== identity.uid) {
      return res.status(403).json({ error: "Forbidden" });
    }
    if (ticket.status === "closed") {
      return res.status(409).json({ error: "Ticket is already closed" });
    }

    const apiKey = process.env.GEMINI_API_KEY || process.env.gemini_api_key;
    if (!apiKey) {
      return res.status(503).json({ error: "GEMINI_API_KEY not configured" });
    }

    const messagesRef = ticketRef.collection("messages");
    const historySnap = await messagesRef
      .orderBy("createdAt", "desc")
      .limit(MAX_HISTORY_MESSAGES)
      .get();
    const history = historySnap.docs.map((d) => d.data()).reverse();
    history.push({ role: "user", content: trimmed });

    const serverContext = await buildServerFamilyContext(db, familyId).catch(
      () => ""
    );

    let replyText = "";
    let lastErr = null;
    for (const model of PREFERRED_GEMINI_MODELS) {
      try {
        replyText = await callGemini({
          apiKey,
          model,
          systemPrompt: buildSystemPrompt(serverContext),
          history,
        });
        break;
      } catch (e) {
        lastErr = e;
        console.warn(`bot_message Gemini ${model} failed:`, e.message || e);
      }
    }
    if (!replyText) {
      throw lastErr || new Error("All Gemini models failed.");
    }

    const now = admin.firestore.Timestamp.now();
    const botTime = admin.firestore.Timestamp.fromMillis(now.toMillis() + 200);
    const batch = db.batch();
    batch.set(messagesRef.doc(), {
      role: "user",
      content: trimmed,
      status: "sent",
      createdAt: now,
    });
    batch.set(messagesRef.doc(), {
      role: "assistant",
      content: replyText,
      status: "sent",
      createdAt: botTime,
    });
    batch.update(ticketRef, {
      updatedAt: botTime,
      messageCount: admin.firestore.FieldValue.increment(2),
      lastMessagePreview: replyText.slice(0, 80),
    });
    await batch.commit();

    return res.status(200).json({ reply: replyText });
  } catch (err) {
    console.error("bot_message error:", err);
    return res.status(500).json({ error: err.message || "Internal error" });
  }
};
