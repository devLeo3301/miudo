const admin = require("firebase-admin");

function getDb() {
  if (!admin.apps.length) {
    const raw = process.env.FIREBASE_SERVICE_ACCOUNT_JSON;
    if (!raw) throw new Error("FIREBASE_SERVICE_ACCOUNT_JSON not configured.");
    admin.initializeApp({
      credential: admin.credential.cert(JSON.parse(raw)),
    });
  }
  return admin.firestore();
}

async function sendEvolutionText(instance, number, text) {
  const baseUrl = (process.env.EVOLUTION_API_URL || "").replace(/\/$/, "");
  const apiKey = process.env.EVOLUTION_API_KEY;
  if (!baseUrl || !apiKey) {
    throw new Error("EVOLUTION_API_URL or EVOLUTION_API_KEY not configured.");
  }
  const res = await fetch(`${baseUrl}/message/sendText/${instance}`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      apikey: apiKey,
    },
    body: JSON.stringify({ number, text }),
  });
  if (!res.ok) {
    throw new Error(`Evolution send error ${res.status}: ${await res.text()}`);
  }
}

function getBrasiliaDateParts() {
  // America/Sao_Paulo is UTC-3 (no DST since 2019)
  const now = new Date(Date.now() - 3 * 60 * 60 * 1000);
  const year = now.getUTCFullYear();
  const month = now.getUTCMonth() + 1;
  const day = now.getUTCDate();
  const weekday = now.getUTCDay(); // 0=Sun, 6=Sat

  const tomorrowDate = new Date(now.getTime() + 24 * 60 * 60 * 1000);
  const tomorrowDay = tomorrowDate.getUTCDate();

  const isoToday = `${year}-${String(month).padLeft ? String(month).padStart(2, "0") : String(month).padStart(2, "0")}-${String(day).padStart(2, "0")}`;
  return { year, month, day, tomorrowDay, weekday, isoToday };
}

module.exports = async function handler(req, res) {
  // Optional simple secret guard via ?secret=... matching EVOLUTION_API_KEY
  const secret = req.query?.secret || req.headers["x-cron-secret"];
  if (
    process.env.EVOLUTION_API_KEY &&
    secret !== process.env.EVOLUTION_API_KEY
  ) {
    return res.status(403).json({ error: "Forbidden" });
  }

  try {
    const db = getDb();
    const instance = process.env.EVOLUTION_INSTANCE || "Miudo";
    const { day, tomorrowDay, weekday, isoToday } = getBrasiliaDateParts();

    const usersSnap = await db.collection("users").get();
    let sentCount = 0;

    for (const userDoc of usersSnap.docs) {
      const user = userDoc.data() || {};
      const phone = String(user.whatsappPhone || "").replace(/\D/g, "");
      const familyId = user.familyId;
      if (!phone || !familyId) continue;

      const [billsSnap, cardsSnap, incomesSnap] = await Promise.all([
        db.collection("families").doc(familyId).collection("bills").get(),
        db.collection("families").doc(familyId).collection("cards").get(),
        db.collection("families").doc(familyId).collection("incomes").get(),
      ]);

      const alerts = [];

      // 1. Weekend separation reminder
      if (weekday === 6) {
        alerts.push(
          "• *Separação da semana*: hoje é sábado! Abra o Planejamento no Miúdo para separar contas, mercado e imprevistos."
        );
      } else if (weekday === 0) {
        alerts.push(
          "• *Conferência de domingo*: confirme se todas as caixinhas da semana já foram guardadas para começar segunda tranquilo."
        );
      }

      // 2. Bills: variable input day, invoice open day, due tomorrow
      for (const d of billsSnap.docs) {
        const b = d.data();
        if (b.assigneeUid && b.assigneeUid !== userDoc.id) continue;
        if (b.isVariable && b.amountInputDay === day) {
          alerts.push(
            `• *Conta variável*: hoje é dia de informar o valor do mês de *${b.name}* no Miúdo.`
          );
        }
        if (b.invoiceOpenDay === day) {
          alerts.push(
            `• *Fatura aberta*: *${b.name}* já está aberta hoje! Se o valor já estiver na caixinha, já pode pagar.`
          );
        }
        if (!b.isGoal && b.dueDay === tomorrowDay) {
          alerts.push(
            `• *Vence amanhã (dia ${b.dueDay})*: *${b.name}* — confira sua caixinha para pagar sem juros.`
          );
        }
      }

      // 3. Credit cards: closing today or due tomorrow
      for (const d of cardsSnap.docs) {
        const c = d.data();
        if (c.assigneeUid && c.assigneeUid !== userDoc.id) continue;
        if (c.closingDay === day) {
          alerts.push(
            `• *Fechamento de cartão*: a fatura do *${c.name}* fecha hoje.`
          );
        }
        if (c.dueDay === tomorrowDay) {
          alerts.push(
            `• *Fatura vence amanhã*: *${c.name}* (dia ${c.dueDay}) — deixe tudo pago em dia.`
          );
        }
      }

      // 4. Variable income expected today
      for (const d of incomesSnap.docs) {
        const inc = d.data();
        if (inc.uid === userDoc.id && !inc.received && inc.expectedDate === isoToday) {
          alerts.push(
            `• *Recebimento previsto hoje*: *${inc.title}* — confirme no Miúdo quando cair na conta para montar sua separação.`
          );
        }
      }

      if (alerts.length > 0) {
        const firstName = String(user.name || "").trim().split(/\s+/)[0] || "Olá";
        const message = [
          `Bom dia, ${firstName}! Aqui são seus avisos de hoje no *Miúdo*:`,
          "",
          ...alerts,
        ].join("\n");
        await sendEvolutionText(instance, phone, message);
        sentCount++;
      }
    }

    return res.status(200).json({ ok: true, date: isoToday, sentCount });
  } catch (err) {
    console.error("daily_reminders error:", err);
    return res.status(500).json({ error: String(err.message || err) });
  }
};
