const evolutionHandler = require("./evolution");

/**
 * Checks recent chats in Evolution API and replies to any unanswered incoming
 * user message (where the latest message in the chat is from the user within
 * the last 24 hours). Uses the same atomic Firestore deduplication as the
 * webhook, so it never duplicates a reply.
 *
 * Can be called periodically by cron-job.org (e.g. every 5-10 min):
 *   GET https://whatsapp-bot-omega-ten.vercel.app/api/check_unanswered
 */
module.exports = async function handler(req, res) {
  const baseUrl = (process.env.EVOLUTION_API_URL || "").replace(/\/$/, "");
  const apiKey = process.env.EVOLUTION_API_KEY;
  const instance = process.env.EVOLUTION_INSTANCE || "Miudo";

  if (!baseUrl || !apiKey) {
    return res.status(500).json({ error: "Missing EVOLUTION_API_URL or EVOLUTION_API_KEY" });
  }

  try {
    const chatsRes = await fetch(`${baseUrl}/chat/findChats/${instance}`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        apikey: apiKey,
      },
      body: JSON.stringify({}),
    });

    if (!chatsRes.ok) {
      const txt = await chatsRes.text();
      return res.status(502).json({ error: `Evolution findChats ${chatsRes.status}: ${txt.slice(0, 200)}` });
    }

    const chats = await chatsRes.json();
    if (!Array.isArray(chats)) {
      return res.status(200).json({ checked: 0, answered: 0 });
    }

    const nowSec = Math.floor(Date.now() / 1000);
    const maxAgeSec = 24 * 60 * 60;
    let checked = 0;
    let answered = 0;

    // Sort by most recently updated chat and check up to 15 private chats
    const privateChats = chats
      .filter((c) => {
        const jid = String(c.remoteJid || c.id || "");
        const alt = String(c.lastMessage?.key?.remoteJidAlt || "");
        const effectiveJid = jid.endsWith("@lid") && alt ? alt : jid;
        return (
          effectiveJid &&
          effectiveJid.endsWith("@s.whatsapp.net") &&
          !effectiveJid.includes("status@broadcast")
        );
      })
      .slice(0, 15);

    for (const chat of privateChats) {
      const jid = String(chat.remoteJid || chat.id || "");
      const lastMsg = chat.lastMessage;
      if (!lastMsg || !lastMsg.key) continue;
      checked++;

      if (lastMsg.key.fromMe) continue;

      const ts = Number(lastMsg.messageTimestamp || 0);
      if (ts > 0 && nowSec - ts > maxAgeSec) continue;

      try {
        const didAnswer = await evolutionHandler.processIncomingMessage(instance, {
          ...lastMsg,
          key: {
            ...lastMsg.key,
            remoteJid: lastMsg.key.remoteJid || jid,
          },
        });
        if (didAnswer) answered++;
      } catch (msgErr) {
        console.error("check_unanswered error for", jid, msgErr);
      }
    }

    return res.status(200).json({ status: "ok", checked, answered });
  } catch (err) {
    console.error("check_unanswered fatal:", err);
    return res.status(500).json({ error: String(err.message || err) });
  }
};
