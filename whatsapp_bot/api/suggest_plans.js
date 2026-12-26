const admin = require("firebase-admin");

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

function centsToReais(c) {
  return Number(((Number(c) || 0) / 100).toFixed(2));
}

async function askAiJson(promptText) {
  const geminiKey = process.env.GEMINI_API_KEY;
  if (geminiKey) {
    const models = [
      process.env.GEMINI_MODEL || "gemini-3.6-flash",
      "gemini-3.5-flash-lite",
    ].filter((m, i, a) => m && a.indexOf(m) === i);

    for (const m of models) {
      try {
        const res = await fetch(
          `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(m)}:generateContent?key=${encodeURIComponent(geminiKey)}`,
          {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({
              contents: [{ role: "user", parts: [{ text: promptText }] }],
              generationConfig: {
                temperature: 0.35,
                maxOutputTokens: 2048,
                thinkingConfig: { thinkingBudget: 0 },
              },
            }),
          }
        );
        if (res.ok) {
          const data = await res.json();
          const txt = data?.candidates?.[0]?.content?.parts
            ?.filter((p) => !p.thought && typeof p.text === "string")
            .map((p) => p.text)
            .join("")
            .trim();
          if (txt) return txt;
        }
      } catch (e) {
        console.warn(`suggest_plans Gemini ${m} error:`, e.message || e);
      }
    }
  }

  const groqKey = process.env.GROQ_API_KEY;
  if (!groqKey) throw new Error("No AI API key configured.");
  const gRes = await fetch("https://api.groq.com/openai/v1/chat/completions", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${groqKey}`,
    },
    body: JSON.stringify({
      model: "openai/gpt-oss-20b",
      temperature: 0.35,
      max_tokens: 1800,
      reasoning_effort: "low",
      messages: [{ role: "user", content: promptText }],
    }),
  });
  if (!gRes.ok) {
    throw new Error(`Groq error ${gRes.status}: ${await gRes.text()}`);
  }
  const gData = await gRes.json();
  return gData?.choices?.[0]?.message?.content?.trim() || "";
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
    const { familyId, uid, monthKey, monthLabel, availableWeeks } = req.body || {};
    if (!familyId || !uid || !monthKey) {
      return res.status(400).json({ error: "Missing familyId, uid or monthKey" });
    }

    const db = getDb();
    const bearer = /^Bearer (.+)$/i.exec(req.headers.authorization || "");
    let identity;
    try {
      if (!bearer) throw new Error("Missing token");
      identity = await admin.auth().verifyIdToken(bearer[1]);
    } catch (_) {
      return res.status(401).json({ error: "Sessão inválida. Entre novamente." });
    }
    if (identity.uid !== uid) {
      return res.status(403).json({ error: "Identidade inválida." });
    }

    const famDoc = await db.collection("families").doc(familyId).get();
    if (!famDoc.exists) {
      return res.status(404).json({ error: "Family not found" });
    }
    const family = famDoc.data() || {};
    const memberIds = Array.isArray(family.memberIds) ? family.memberIds : [];
    if (!memberIds.includes(uid) && family.ownerId !== uid) {
      return res.status(403).json({ error: "Not a member of this family" });
    }

    const [membersSnap, billsSnap, boxesSnap] = await Promise.all([
      db.collection("families").doc(familyId).collection("members").get(),
      db.collection("families").doc(familyId).collection("bills").get(),
      db.collection("families").doc(familyId).collection("boxes").get(),
    ]);

    const bills = billsSnap.docs.map((d) => d.data() || {});
    const boxes = boxesSnap.docs.map((d) => d.data() || {}).filter((b) => !b.billId);
    const members = membersSnap.docs.map((d) => {
      const m = d.data() || {};
      const mUid = m.uid || d.id;
      const autoBills = bills.filter((b) => b.autoDeduct && b.assigneeUid === mUid);
      const autoTotal = autoBills.reduce((s, b) => s + (b.amountCents || 0), 0);
      return {
        nome: m.name || "Membro",
        frequencia: m.incomeFrequency || "monthly",
        renda: centsToReais(m.incomeCents || 0),
        abate_automatico: centsToReais(autoTotal),
        semana_sem_renda:
          m.incomeFrequency === "weekly" && (m.incomeCents || 0) > 0 && autoTotal >= (m.incomeCents || 0),
      };
    });

    // Find current real Mercado & Imprevistos box allocations
    const mercadoBox = boxes.find((b) => /mercado/i.test(b.name || ""));
    const imprevBox = boxes.find((b) => /imprevist|emerg/i.test(b.name || ""));
    const currentMercadoCents = mercadoBox?.allocationCents ?? (family.groceryBudgetMonthlyCents || 0);
    const currentImprevCents = imprevBox?.allocationCents ?? (family.emergencyReserveMonthlyCents || 0);
    const currentMinWeeklyCents = family.minWeeklyFreeCents || 0;

    const contextObj = {
      mes: monthLabel || monthKey,
      semanas_disponiveis: Number(availableWeeks || 4),
      membros: members,
      parametros_atuais_centavos: {
        emergencyReserveMonthlyCents: currentImprevCents,
        groceryBudgetMonthlyCents: currentMercadoCents,
        minWeeklyFreeCents: currentMinWeeklyCents,
      },
      contas: bills.map((b) => ({
        nome: b.name,
        tipo: b.isGoal ? "objetivo" : b.isInstallment ? "parcelada" : "conta",
        valor_mensal: centsToReais(b.amountCents || 0),
        vencimento_dia: b.dueDay || 1,
        auto_deduct: Boolean(b.autoDeduct),
      })),
      caixinhas: boxes.map((b) => ({
        nome: b.name,
        valor: centsToReais(b.allocationCents || 0),
        periodo: b.period || "monthly",
        saldo: centsToReais(b.balanceCents || 0),
      })),
    };

    const prompt = [
      `Você é o Miúdo IA, consultor financeiro familiar. Crie EXATAMENTE 3 opções de planejamento perfeitas e distintas para o mês ${monthLabel || monthKey} (${availableWeeks || 4} semanas disponíveis).`,
      "REGRAS OBRIGATÓRIAS:",
      "1. NUNCA deixe nenhuma conta fixa ou parcela atrasar.",
      "2. REGRA DE OURO: Use o Livre Semanal (`minWeeklyFreeCents`) ANTES de reduzir Mercado ou Imprevistos. Nas opções 1 e 2, MANTENHA `groceryBudgetMonthlyCents` EXATAMENTE igual ao valor atual em `parametros_atuais_centavos`!",
      "3. Considere membros com `semana_sem_renda: true` (na última semana cheia do mês eles têm R$ 0 líquido).",
      "4. As 3 opções devem ser claramente diferentes:",
      "   - Opção 1: 'Equilibrado' (badge: 'Recomendado') — mantém contas, mercado e imprevistos saudáveis e distribui parcelas igualmente.",
      "   - Opção 2: 'Foco em Metas' (badge: 'Mais rápido') — usa parte do livre semanal para antecipar parcelas/objetivos importantes sem atrasar nada.",
      "   - Opção 3: 'Máximo Respiro' (badge: 'Mais folga') — maximiza a sobra livre semanal da família ajustando o que for flexível temporariamente.",
      "5. Retorne APENAS um JSON válido (sem texto fora do JSON) no formato:",
      '{"plans":[{"id":"equilibrado","title":"Equilibrado","badge":"Recomendado","description":"Explicação clara em 2 frases curtas.","estimatedWeeklyFreeText":"Ex.: ~R$ 160/sem livre","emergencyReserveMonthlyCents":10000,"groceryBudgetMonthlyCents":100000,"minWeeklyFreeCents":2000,"spreadEvenly":true,"billMaxWeeks":{},"summary":"Resumo de 1 linha"}]}',
      "",
      `Dados financeiros da família:\n${JSON.stringify(contextObj)}`,
    ].join("\n");

    const raw = await askAiJson(prompt);
    const jsonMatch = raw.match(/\{[\s\S]*\}/);
    if (!jsonMatch) {
      throw new Error("AI did not return valid JSON.");
    }
    const parsed = JSON.parse(jsonMatch[0]);
    const plans = Array.isArray(parsed.plans) ? parsed.plans.slice(0, 3) : [];
    if (plans.length === 0) {
      throw new Error("AI returned empty plans list.");
    }

    const sanitized = plans.map((p, idx) => ({
      id: String(p.id || `plan_${idx + 1}`),
      title: String(p.title || `Opção ${idx + 1}`).slice(0, 40),
      badge: String(p.badge || (idx === 0 ? "Recomendado" : "")).slice(0, 24),
      description: String(p.description || "").slice(0, 260),
      estimatedWeeklyFreeText: String(p.estimatedWeeklyFreeText || "").slice(0, 60),
      emergencyReserveMonthlyCents: Math.max(0, Math.round(Number(p.emergencyReserveMonthlyCents) || 0)),
      groceryBudgetMonthlyCents: Math.max(0, Math.round(Number(p.groceryBudgetMonthlyCents) || 0)),
      minWeeklyFreeCents: Math.max(0, Math.round(Number(p.minWeeklyFreeCents) || 0)),
      spreadEvenly: p.spreadEvenly !== false,
      billMaxWeeks:
        p.billMaxWeeks && typeof p.billMaxWeeks === "object" ? p.billMaxWeeks : {},
      summary: String(p.summary || p.title || "Ajuste criado pelo Miúdo IA").slice(0, 180),
    }));

    return res.status(200).json({ status: "ok", plans: sanitized });
  } catch (err) {
    console.error("suggest_plans error:", err);
    return res.status(500).json({ error: String(err.message || err) });
  }
};
