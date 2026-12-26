'use strict';

const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { defineSecret } = require('firebase-functions/params');
const admin = require('firebase-admin');
const crypto = require('crypto');

const geminiApiKey = defineSecret('GEMINI_API_KEY');
const DEFAULT_GEMINI_MODEL = process.env.GEMINI_MODEL || 'gemini-2.5-flash';
const MAX_HISTORY_MESSAGES = 20;

function generateProtocol(date = new Date()) {
  const y = String(date.getUTCFullYear()).padStart(4, '0');
  const m = String(date.getUTCMonth() + 1).padStart(2, '0');
  const d = String(date.getUTCDate()).padStart(2, '0');
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  const bytes = crypto.randomBytes(4);
  let suffix = '';
  for (let i = 0; i < 4; i++) {
    suffix += chars[bytes[i] % chars.length];
  }
  return `MD-${y}${m}${d}-${suffix}`;
}

function buildSystemPrompt(planSummary) {
  const base =
    'Você é o Tico, assistente financeiro amigável do aplicativo Miúdo. ' +
    'Responda sempre em português do Brasil, de forma curta, acolhedora e prática. ' +
    'Mantenha continuidade com as mensagens anteriores deste mesmo atendimento.';
  if (!planSummary) return base;
  return `${base}\n\nResumo financeiro atual da família:\n${planSummary}`;
}

async function callGemini({ apiKey, model, systemPrompt, history }) {
  const url =
    `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent` +
    `?key=${encodeURIComponent(apiKey)}`;

  const contents = history.map((msg) => ({
    role: msg.role === 'assistant' ? 'model' : 'user',
    parts: [{ text: String(msg.content || '') }],
  }));

  const res = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      systemInstruction: { parts: [{ text: systemPrompt }] },
      contents,
      generationConfig: {
        temperature: 0.6,
        maxOutputTokens: 512,
      },
    }),
  });

  if (!res.ok) {
    const errText = await res.text();
    throw new Error(`Gemini API ${res.status}: ${errText.slice(0, 200)}`);
  }

  const data = await res.json();
  const text = data?.candidates?.[0]?.content?.parts?.[0]?.text;
  if (!text) {
    throw new Error('Resposta vazia da Gemini API.');
  }
  return text.trim();
}

exports.sendBotMessage = onCall(
  { secrets: [geminiApiKey], timeoutSeconds: 30, memory: '256MiB' },
  async (request) => {
    if (!request.auth?.uid) {
      throw new HttpsError('unauthenticated', 'Faça login para conversar com o Tico.');
    }

    const { familyId, ticketId, content, planSummary } = request.data || {};
    const trimmed = String(content || '').trim();
    if (!familyId || !ticketId || !trimmed) {
      throw new HttpsError('invalid-argument', 'Dados do atendimento incompletos.');
    }

    const db = admin.firestore();
    const ticketRef = db
      .collection('families')
      .doc(familyId)
      .collection('ai_tickets')
      .doc(ticketId);
    const ticketSnap = await ticketRef.get();
    if (!ticketSnap.exists) {
      throw new HttpsError('not-found', 'Atendimento não encontrado.');
    }
    const ticket = ticketSnap.data();
    if (ticket.ownerUid !== request.auth.uid) {
      throw new HttpsError('permission-denied', 'Sem permissão para este atendimento.');
    }
    if (ticket.status === 'closed') {
      throw new HttpsError('failed-precondition', 'Este atendimento já foi concluído.');
    }

    const messagesRef = ticketRef.collection('messages');
    const historySnap = await messagesRef
      .orderBy('createdAt', 'desc')
      .limit(MAX_HISTORY_MESSAGES)
      .get();
    const history = historySnap.docs.map((d) => d.data()).reverse();
    history.push({ role: 'user', content: trimmed });

    const apiKey = geminiApiKey.value() || process.env.GEMINI_API_KEY;
    if (!apiKey) {
      throw new HttpsError('failed-precondition', 'Chave da Gemini API não configurada.');
    }

    const replyText = await callGemini({
      apiKey,
      model: DEFAULT_GEMINI_MODEL,
      systemPrompt: buildSystemPrompt(planSummary),
      history,
    });

    const now = admin.firestore.Timestamp.now();
    const botTime = admin.firestore.Timestamp.fromMillis(now.toMillis() + 200);
    const batch = db.batch();
    const userDoc = messagesRef.doc();
    const botDoc = messagesRef.doc();
    batch.set(userDoc, {
      role: 'user',
      content: trimmed,
      status: 'sent',
      createdAt: now,
    });
    batch.set(botDoc, {
      role: 'assistant',
      content: replyText,
      status: 'sent',
      createdAt: botTime,
    });
    batch.update(ticketRef, {
      updatedAt: botTime,
      messageCount: admin.firestore.FieldValue.increment(2),
      lastMessagePreview: replyText.slice(0, 80),
    });
    await batch.commit();

    return { reply: replyText };
  }
);

exports.closeBotTicket = onCall(
  { timeoutSeconds: 15, memory: '128MiB' },
  async (request) => {
    if (!request.auth?.uid) {
      throw new HttpsError('unauthenticated', 'Faça login para concluir o atendimento.');
    }

    const { familyId, ticketId } = request.data || {};
    if (!familyId || !ticketId) {
      throw new HttpsError('invalid-argument', 'Informe familyId e ticketId.');
    }

    const db = admin.firestore();
    const ticketRef = db
      .collection('families')
      .doc(familyId)
      .collection('ai_tickets')
      .doc(ticketId);

    return db.runTransaction(async (tx) => {
      const snap = await tx.get(ticketRef);
      if (!snap.exists) {
        throw new HttpsError('not-found', 'Atendimento não encontrado.');
      }
      const data = snap.data();
      if (data.ownerUid !== request.auth.uid) {
        throw new HttpsError('permission-denied', 'Sem permissão para concluir este atendimento.');
      }
      if (data.status === 'closed') {
        return { protocol: data.protocol, status: 'closed' };
      }

      const protocol = generateProtocol();
      const now = admin.firestore.FieldValue.serverTimestamp();
      tx.update(ticketRef, {
        status: 'closed',
        protocol,
        closedAt: now,
        updatedAt: now,
      });
      return { protocol, status: 'closed' };
    });
  }
);
