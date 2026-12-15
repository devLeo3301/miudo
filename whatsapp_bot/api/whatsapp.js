const admin = require("firebase-admin");

const GROQ_URL = "https://api.groq.com/openai/v1/chat/completions";
const GROQ_MODEL = process.env.GROQ_MODEL || "llama-3.1-8b-instant";

function getDb() {
  if (!admin.apps.length) {
    const raw = process.env.FIREBASE_SERVICE_ACCOUNT_JSON;
    if (!raw) {
      throw new Error("FIREBASE_SERVICE_ACCOUNT_JSON not configured.");
    }
    const serviceAccount = JSON.parse(raw);
    admin.initializeApp({
      credential: admin.credential.cert(serviceAccount),
    });
  }
  return admin.firestore();
}

function brPhoneVariants(raw) {
  const digits = String(raw || "").replace(/\D/g, "");
  const variants = new Set();
  if (!digits) return [];
  variants.add(digits);
  if (digits.startsWith("55") && digits.length === 13 && digits[4] === "9") {
    variants.add(digits.slice(0, 4) + digits.slice(5));
  } else if (digits.startsWith("55") && digits.length === 12) {
    variants.add(digits.slice(0, 4) + "9" + digits.slice(4));
  }
  return Array.from(variants);
}

function centsToReais(cents) {
  return Number(((cents || 0) / 100).toFixed(2));
}

async function findUserByWhatsapp(db, fromPhone) {
  for (const phone of brPhoneVariants(fromPhone)) {
    const snap = await db
      .collection("users")
      .where("whatsappPhone", "==", phone)
      .limit(1)
      .get();
    if (!snap.empty) {
      return { id: snap.docs[0].id, ...snap.docs[0].data() };
    }
  }
  return null;
}

async function buildFinancialContext(db, user) {
  const familyId = user.familyId;
  const familySnap = await db.collection("families").doc(familyId).get();
  const family = familySnap.data() || {};

  const [membersSnap, billsSnap, boxesSnap, cardsSnap] = await Promise.all([
    db.collection("families").doc(familyId).collection("members").get(),
    db.collection("families").doc(familyId).collection("bills").get(),
    db.collection("families").doc(familyId).collection("boxes").get(),
    db.collection("families").doc(familyId).collection("cards").get(),
  ]);

  const members = membersSnap.docs.map((d) => ({ id: d.id, ...d.data() }));
  const totalFamilyIncomeCents = members.reduce((sum, m) => {
    const freq = m.incomeFrequency || "monthly";
    const inc = m.incomeCents || 0;
    return sum + (freq === "weekly" ? inc * 4 : inc);
  }, 0);

  const userMonthlyCents =
    user.incomeFrequency === "weekly"
      ? (user.incomeCents || 0) * 4
      : user.incomeCents || 0;

  const userShareRatio =
    totalFamilyIncomeCents > 0 ? userMonthlyCents / totalFamilyIncomeCents : 1;

  const myShare = (cents, assigneeUid) => {
    if (assigneeUid && assigneeUid.length > 0) {
      return assigneeUid === user.uid ? cents : 0;
    }
    return Math.round(cents * userShareRatio);
  };

  let monthlyBillsCents = 0;
  const billsSummary = billsSnap.docs.map((d) => {
    const b = d.data();
    const share = myShare(b.amountCents || 0, b.assigneeUid || "");
    monthlyBillsCents += share;
    return {
      nome: b.name,
      tipo: b.isGoal ? "objetivo" : b.isInstallment ? "parcelada" : "conta",
      valor_mensal_usuario: centsToReais(share),
      vencimento_dia: b.dueDay || 1,
      restante_total:
        b.isGoal || b.isInstallment
          ? centsToReais(
              Math.max(
                0,
                (b.totalDebtCents || 0) -
                  (b.downPaymentCents || 0) -
                  (b.paidInstallmentsCents || 0)
              )
            )
          : 0,
    };
  });

  const cardsSummary = cardsSnap.docs.map((d) => {
    const c = d.data();
    const subs = (c.subscriptions || []).reduce(
      (s, x) => s + (x.amountCents || 0),
      0
    );
    const purchasesMonthly = (c.purchases || []).reduce((s, p) => {
      const inst = Math.max(1, p.installments || 1);
      return s + Math.ceil((p.totalAmountCents || 0) / inst);
    }, 0);
    const totalDue = (c.currentInvoiceCents || 0) + subs + purchasesMonthly;
    const limit = c.limitCents || 0;
    return {
      nome: c.name,
      limite_total: centsToReais(limit),
      fatura_mensal_estimada: centsToReais(totalDue),
      limite_disponivel_estimado: centsToReais(Math.max(0, limit - totalDue)),
      fechamento_dia: c.closingDay || 1,
      vencimento_dia: c.dueDay || 10,
    };
  });

  const boxesSummary = boxesSnap.docs
    .map((d) => d.data())
    .filter((b) => !b.billId)
    .map((b) => ({
      nome: b.name,
      saldo: centsToReais(b.balanceCents || 0),
      separacao_mensal: centsToReais(
        b.period === "weekly"
          ? (b.allocationCents || 0) * 4
          : b.allocationCents || 0
      ),
    }));

  const minWeeklyFreeCents = family.minWeeklyFreeCents || 0;
  const freeMonthlyCents = userMonthlyCents - monthlyBillsCents;
  const safeMonthlyForNewGoalCents = Math.max(
    0,
    freeMonthlyCents - minWeeklyFreeCents * 4
  );

  return {
    usuario: user.name,
    renda: {
      frequencia: user.incomeFrequency || "monthly",
      valor_por_periodo: centsToReais(user.incomeCents || 0),
      mensal_equivalente: centsToReais(userMonthlyCents),
      minimo_livre_semanal: centsToReais(minWeeklyFreeCents),
    },
    resumo_mensal: {
      comprometido_contas_e_parcelas: centsToReais(monthlyBillsCents),
      sobra_mensal_estimada: centsToReais(freeMonthlyCents),
      folga_confortavel_nova_compra_mes: centsToReais(
        safeMonthlyForNewGoalCents
      ),
    },
    contas_e_objetivos: billsSummary,
    cartoes: cardsSummary,
    caixinhas: boxesSummary,
  };
}

async function askGroq(context, userQuestion) {
  const apiKey = process.env.GROQ_API_KEY;
  if (!apiKey) throw new Error("GROQ_API_KEY not configured.");

  const systemPrompt = [
    "Você é o Miúdo, um assistente financeiro pessoal direto, educado e realista no WhatsApp.",
    "Responda em português do Brasil, de forma curta e fácil de ler no celular (use bullet points simples).",
    "REGRAS OBRIGATÓRIAS:",
    "1. NUNCA recomende uma compra que deixe alguma semana negativa ou fure o minimo_livre_semanal sem avisar claramente.",
    "2. Para compra parcelada no cartão, verifique se o VALOR TOTAL cabe no limite_disponivel_estimado do cartão E se a PARCELA MENSAL cabe na folga_confortavel_nova_compra_mes.",
    "3. Se não couber agora, sugira alternativas práticas: parcelar em mais vezes (se couber no limite), esperar uma parcela atual acabar, ou criar um Objetivo no app para juntar à vista.",
    "4. Use apenas os números fornecidos no JSON. Não invente dados.",
  ].join("\n");

  const res = await fetch(GROQ_URL, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${apiKey}`,
    },
    body: JSON.stringify({
      model: GROQ_MODEL,
      temperature: 0.3,
      max_tokens: 500,
      messages: [
        { role: "system", content: systemPrompt },
        {
          role: "user",
          content: `Dados financeiros atuais:\n${JSON.stringify(context)}\n\nPergunta do usuário:\n${userQuestion}`,
        },
      ],
    }),
  });

  if (!res.ok) {
    throw new Error(`Groq error ${res.status}: ${await res.text()}`);
  }
  const data = await res.json();
  return (
    data?.choices?.[0]?.message?.content?.trim() ||
    "Não consegui analisar agora. Tente novamente em instantes."
  );
}

async function sendWhatsappText(toPhone, text) {
  const token = process.env.WHATSAPP_TOKEN;
  const phoneId = process.env.WHATSAPP_PHONE_ID;
  if (!token || !phoneId) {
    throw new Error("WHATSAPP_TOKEN or WHATSAPP_PHONE_ID not configured.");
  }

  const res = await fetch(
    `https://graph.facebook.com/v22.0/${phoneId}/messages`,
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify({
        messaging_product: "whatsapp",
        to: toPhone,
        type: "text",
        text: { body: text },
      }),
    }
  );
  if (!res.ok) {
    throw new Error(`WhatsApp send error ${res.status}: ${await res.text()}`);
  }
}

module.exports = async function handler(req, res) {
  // 1. Meta Webhook Verification (GET)
  if (req.method === "GET") {
    const mode = req.query["hub.mode"];
    const token = req.query["hub.verify_token"];
    const challenge = req.query["hub.challenge"];
    if (
      mode === "subscribe" &&
      token &&
      token === process.env.WHATSAPP_VERIFY_TOKEN
    ) {
      return res.status(200).send(challenge);
    }
    return res.status(403).end();
  }

  // 2. Incoming WhatsApp Message (POST)
  if (req.method === "POST") {
    try {
      const entry = req.body?.entry?.[0];
      const change = entry?.changes?.[0]?.value;
      const message = change?.messages?.[0];
      if (!message || message.type !== "text") {
        return res.status(200).end();
      }

      const from = message.from;
      const text = message.text?.body?.trim() || "";
      console.log("Incoming WhatsApp message from:", from, "len:", text.length);
      if (!from || !text) {
        return res.status(200).end();
      }

      const db = getDb();
      const user = await findUserByWhatsapp(db, from);
      console.log("User lookup:", user ? `found (${user.uid})` : "not found");
      if (!user) {
        await sendWhatsappText(
          from,
          "Olá! Não encontrei seu número vinculado no Miúdo. Abra o app → Editar Meu Perfil e salve seu número de WhatsApp (com DDI 55 + DDD)."
        );
        return res.status(200).end();
      }

      const context = await buildFinancialContext(db, user);
      const reply = await askGroq(context, text);
      console.log("Groq reply len:", reply.length);
      await sendWhatsappText(from, reply);
      console.log("WhatsApp reply sent successfully");
      return res.status(200).end();
    } catch (err) {
      console.error("whatsapp webhook error:", err);
      return res.status(200).end();
    }
  }

  return res.status(405).end();
};
