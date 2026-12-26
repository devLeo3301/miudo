const admin = require("firebase-admin");

const GROQ_URL = "https://api.groq.com/openai/v1/chat/completions";
const GROQ_STT_URL = "https://api.groq.com/openai/v1/audio/transcriptions";
// Premade ElevenLabs female voice (Sarah - works on Free tier API and speaks natural PT-BR with eleven_flash_v2_5)
const DEFAULT_ELEVENLABS_VOICE_ID = "EXAVITQu4vr4xnSDxMaL";
const GROQ_MODEL = process.env.GROQ_MODEL || "llama-3.1-8b-instant";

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

  let monthlyBoxesCents = 0;
  const boxesSummary = boxesSnap.docs
    .map((d) => d.data())
    .filter((b) => !b.billId)
    .map((b) => {
      const monthly =
        b.period === "weekly"
          ? (b.allocationCents || 0) * 4
          : b.allocationCents || 0;
      const myBoxShare = myShare(monthly, b.assigneeUid || "");
      monthlyBoxesCents += myBoxShare;
      return {
        nome: b.name,
        saldo: centsToReais(b.balanceCents || 0),
        separacao_mensal_usuario: centsToReais(myBoxShare),
      };
    });

  const minWeeklyFreeCents = family.minWeeklyFreeCents || 0;
  const totalCommittedCents = monthlyBillsCents + monthlyBoxesCents;
  const freeMonthlyCents = userMonthlyCents - totalCommittedCents;
  const freeWeeklyCents = Math.round(freeMonthlyCents / 4);
  const safeMonthlyForNewGoalCents = Math.max(
    0,
    freeMonthlyCents - minWeeklyFreeCents * 4
  );

  const membersSummary = membersSnap.docs.map((d) => {
    const m = d.data() || {};
    const mUid = m.uid || d.id;
    const mIncome = m.incomeCents || 0;
    const mFreq = m.incomeFrequency || "monthly";
    const autoBills = billsSnap.docs
      .map((bd) => bd.data() || {})
      .filter((b) => b.autoDeduct && b.assigneeUid === mUid);
    const autoTotal = autoBills.reduce((s, b) => s + (b.amountCents || 0), 0);
    const zeroWeek = mFreq === "weekly" && mIncome > 0 && autoTotal >= mIncome;
    return {
      nome: m.name || "Membro",
      frequencia: mFreq,
      renda_por_periodo: centsToReais(mIncome),
      contas_abatidas_automaticamente: autoBills.map((b) => ({
        nome: b.name,
        valor: centsToReais(b.amountCents || 0),
      })),
      semana_sem_renda: zeroWeek
        ? "Última semana cheia do mês (ex.: Semana 4) tem renda líquida R$ 0,00 por causa do abate automático — NÃO pode separar nada nessa semana!"
        : null,
    };
  });

  return {
    usuario: user.name,
    membros_familia: membersSummary,
    renda: {
      frequencia: user.incomeFrequency || "monthly",
      valor_por_periodo: centsToReais(user.incomeCents || 0),
      mensal_equivalente: centsToReais(userMonthlyCents),
      minimo_livre_semanal: centsToReais(minWeeklyFreeCents),
    },
    resumo_mensal: {
      comprometido_contas_e_parcelas: centsToReais(monthlyBillsCents),
      comprometido_caixinhas: centsToReais(monthlyBoxesCents),
      total_comprometido_mes: centsToReais(totalCommittedCents),
      sobra_mensal_real: centsToReais(freeMonthlyCents),
      sobra_semanal_real: centsToReais(freeWeeklyCents),
      folga_confortavel_nova_compra_mes: centsToReais(
        safeMonthlyForNewGoalCents
      ),
    },
    contas_e_objetivos: billsSummary,
    cartoes: cardsSummary,
    caixinhas: boxesSummary,
  };
}

let cachedGroqModel = process.env.GROQ_MODEL || "";

async function resolveGroqModel(apiKey) {
  if (cachedGroqModel) return cachedGroqModel;
  const res = await fetch("https://api.groq.com/openai/v1/models", {
    headers: { Authorization: `Bearer ${apiKey}` },
  });
  if (!res.ok) {
    throw new Error(`Groq models list error ${res.status}: ${await res.text()}`);
  }
  const data = await res.json();
  const ids = (data.data || [])
    .map((m) => String(m.id || ""))
    .filter(
      (id) =>
        id &&
        !/whisper|tts|guard|embed|safety|safeguard|prompt-guard|orpheus|playai/i.test(
          id
        )
    );
  const preferred = [
    /llama-4/i,
    /llama-3\.3/i,
    /gpt-oss/i,
    /qwen/i,
    /llama-3\.1/i,
    /llama/i,
  ];
  for (const re of preferred) {
    const match = ids.find((id) => re.test(id));
    if (match) {
      cachedGroqModel = match;
      console.log("Resolved Groq model:", cachedGroqModel);
      return cachedGroqModel;
    }
  }
  if (ids.length === 0) {
    throw new Error("No active chat models available on this Groq API key.");
  }
  cachedGroqModel = ids[0];
  console.log("Resolved Groq model (fallback):", cachedGroqModel);
  return cachedGroqModel;
}

async function loadConversationMemory(db, uid) {
  try {
    const doc = await db
      .collection("users")
      .doc(uid)
      .collection("assistant_memory")
      .doc("whatsapp")
      .get();
    if (!doc.exists) return [];
    const data = doc.data() || {};
    const list = Array.isArray(data.messages) ? data.messages : [];
    return list
      .filter((m) => m && (m.role === "user" || m.role === "assistant") && m.content)
      .slice(-10);
  } catch (err) {
    console.error("loadConversationMemory error:", err);
    return [];
  }
}

async function saveConversationMemory(db, uid, history, userMsg, assistantMsg) {
  try {
    const updated = [
      ...history,
      { role: "user", content: userMsg },
      { role: "assistant", content: assistantMsg },
    ].slice(-10);
    await db
      .collection("users")
      .doc(uid)
      .collection("assistant_memory")
      .doc("whatsapp")
      .set(
        {
          messages: updated,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        },
        { merge: true }
      );
  } catch (err) {
    console.error("saveConversationMemory error:", err);
  }
}

async function askGroq(
  context,
  userQuestion,
  { receivedAudio = false, history = [] } = {}
) {
  const apiKey = process.env.GROQ_API_KEY;
  if (!apiKey) throw new Error("GROQ_API_KEY not configured.");
  const model = await resolveGroqModel(apiKey);

  const systemPrompt = [
    "Você é o Miúdo, um consultor financeiro pessoal realista, sincero, sólido e coeso no WhatsApp.",
    "Você NÃO é um robô que diz 'não' para tudo, nem um bajulador que concorda com tudo. Você pensa com lógica financeira real, analisa a matemática de cada ideia e fala a verdade com clareza.",
    "",
    "ESCOLHA DE FORMATO (OBRIGATÓRIO NA 1ª PALAVRA):",
    "- Comece SEMPRE a resposta com [AUDIO] ou [TEXTO] na primeira linha.",
    "- Escolha [AUDIO] quando o usuário mandou áudio, ou quando for um conselho/análise de estratégia ou compra (mais natural e direto).",
    "- Escolha [TEXTO] quando a resposta tiver listas de contas, vários valores ou resumo detalhado do planejamento.",
    "- Se escolher [AUDIO]: escreva em português falado natural, SEM asteriscos (*), SEM emojis, SEM bullets (•) e escreva 'reais' em vez de 'R$'. Seja claro e completo, mas conciso (4 a 6 frases diretas).",
    "- Se escolher [TEXTO]: NUNCA use tabelas Markdown (| ou ---). Use texto limpo com *negrito* e bullets simples (•), no máximo 10 a 14 linhas curtas.",
    "",
    "POSTURA DE CONSULTORIA REALISTA E SÓLIDA:",
    "1. AVALIE ESTRATÉGIAS COM SINCERIDADE E LÓGICA: Quando o usuário propuser uma estratégia (ex.: usar dinheiro já juntado no Limite Garantido para parcelar sem juros, antecipar parcelas depois que o PS5 acabar, etc.):",
    "   - Se a matemática fizer sentido, RECONHEÇA claramente que é uma boa ideia e explique por quê (ex.: dinheiro rendendo CDI, alívio no fluxo de caixa mensal, construção de limite/relacionamento com o banco, possibilidade de desconto ao antecipar).",
    "   - Seja SINCERO sobre as condições e riscos reais para dar certo (ex.: só vale se for SEM juros e sem desconto grande à vista; o valor fica preso como garantia e não serve de liquidez imediata; exige disciplina para não gastar a folga mensal à toa).",
    "2. QUANDO FOR PERGUNTA DE COMPRA ('Posso comprar X?'):",
    "   - Dê um veredito honesto baseado nos números reais do JSON (limite disponível, contas/caixinhas do mês e sobra semanal real).",
    "   - Cite pelo nome os compromissos ou objetivos atuais do usuário (ex.: PS5, Cama) para mostrar o impacto real e o melhor momento para fazer a compra.",
    "3. COESÃO E MEMÓRIA: Mantenha coerência com o que já foi conversado no histórico. Nunca se contradiga e nunca invente números fora do JSON.",
    "4. LEMBRETES PROATIVOS: Quando relevante na conversa, reforce avisos importantes (contas vencendo, abertura de fatura, fechamento do cartão ou separação da semana) de forma breve e útil.",
    "5. AJUDA E TUTORIAIS DO APP MIÚDO: Se o usuário perguntar como configurar ou usar o aplicativo Miúdo, explique passo a passo com clareza:",
    "   - Aba Home: mostra saldo livre da semana/mês, renda total da família, próximos vencimentos, caixinhas e últimas movimentações da família.",
    "   - Aba Plano: mostra o que separar na semana; tocar no botão '+R$ X' guarda na caixinha e fecha a semana ao completar tudo. Tem botão 'Não trabalhei' para descontar dias sem trabalho, e modo 'Renda Variável' (autônomo). O plano fica congelado e só recalcula ao editar contas, objetivos, caixinhas, renda ou divisão.",
    "   - Aba Contas: dividida em Contas (fixas/variáveis), Parceladas e Objetivos (com simulador de 1 a 10 meses). Aceita dia de abertura da fatura.",
    "   - Aba Cartões: faturas separadas por mês, respeita o dia de fechamento (compras após o fechamento vão para o mês seguinte) e permite aumentar o limite pelo banco ou transferindo de uma caixinha (Limite Garantido).",
    "   - Aba Caixinhas: caixinhas normais e Caixinhas de Reposição (gás, ração, etc. com intervalo em semanas ou meses).",
    "   - Aba Família (ícone de pessoas no topo): código de convite, escolha da % de divisão das contas (Padrão proporcional à renda líquida, 50/50, 60/40, 40/60, 70/30, 30/70 ou personalizado) e parâmetros de imprevisto, mercado e mínimo livre.",
    "   - Perfil (foto no canto superior direito): editar nome, renda, frequência (semanal, mensal ou variável), dias trabalhados e telefone do WhatsApp.",
  ].join("\n");

  const trimmedHistory = Array.isArray(history) ? history.slice(-6) : [];
  const fullSystemText = `${systemPrompt}\n\nDados financeiros atuais do usuário (sempre atualizados):\n${JSON.stringify(context)}`;
  const userMessageText = `[Canal: ${receivedAudio ? "ÁUDIO" : "TEXTO"}] ${userQuestion}`;

  // 1. Primary: Google Gemini API (high free-tier TPM ~250k)
  const geminiKey = process.env.GEMINI_API_KEY;
  if (geminiKey) {
    const preferredModels = [
      process.env.GEMINI_MODEL || "gemini-3.6-flash",
      "gemini-3.5-flash-lite",
    ].filter((m, i, arr) => m && arr.indexOf(m) === i);

    const geminiContents = [
      ...trimmedHistory.map((h) => ({
        role: h.role === "assistant" ? "model" : "user",
        parts: [{ text: String(h.content || "") }],
      })),
      { role: "user", parts: [{ text: userMessageText }] },
    ];

    for (const gModel of preferredModels) {
      try {
        const gRes = await fetch(
          `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(gModel)}:generateContent?key=${encodeURIComponent(geminiKey)}`,
          {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({
              systemInstruction: { parts: [{ text: fullSystemText }] },
              contents: geminiContents,
              generationConfig: {
                temperature: 0.3,
                maxOutputTokens: 2048,
                thinkingConfig: { thinkingBudget: 0 },
              },
            }),
          }
        );
        if (gRes.ok) {
          const gData = await gRes.json();
          const gText = gData?.candidates?.[0]?.content?.parts
            ?.filter((p) => !p.thought && typeof p.text === "string")
            .map((p) => p.text)
            .join("")
            .trim();
          if (gText) {
            console.log(`Answered with Gemini model: ${gModel}`);
            return gText;
          }
        } else {
          const errTxt = await gRes.text();
          console.warn(`Gemini ${gModel} error ${gRes.status}: ${errTxt.slice(0, 200)}`);
        }
      } catch (e) {
        console.warn(`Gemini ${gModel} exception:`, e.message || e);
      }
    }
  }

  // 2. Fallback: Groq
  if (!apiKey) {
    throw new Error("Neither GEMINI_API_KEY nor GROQ_API_KEY succeeded.");
  }
  const callModel = async (targetModel) =>
    fetch(GROQ_URL, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${apiKey}`,
      },
      body: JSON.stringify({
        model: targetModel,
        temperature: 0.3,
        max_tokens: 900,
        reasoning_effort: "low",
        messages: [
          {
            role: "system",
            content: fullSystemText,
          },
          ...trimmedHistory,
          {
            role: "user",
            content: userMessageText,
          },
        ],
      }),
    });

  let res = await callModel(model);
  if (res.status === 429 && model !== "openai/gpt-oss-20b") {
    console.warn(`Groq 429 on ${model}, falling back to openai/gpt-oss-20b`);
    res = await callModel("openai/gpt-oss-20b");
  }

  if (!res.ok) {
    throw new Error(`Groq error ${res.status}: ${await res.text()}`);
  }
  const data = await res.json();
  return (
    data?.choices?.[0]?.message?.content?.trim() ||
    "Não consegui analisar agora. Tente novamente em instantes."
  );
}

async function transcribeEvolutionAudio(instance, messageData) {
  const baseUrl = (process.env.EVOLUTION_API_URL || "").replace(/\/$/, "");
  const evoKey = process.env.EVOLUTION_API_KEY;
  const groqKey = process.env.GROQ_API_KEY;
  if (!baseUrl || !evoKey || !groqKey) {
    throw new Error("Missing EVOLUTION or GROQ env vars for audio transcription.");
  }

  const mediaRes = await fetch(
    `${baseUrl}/chat/getBase64FromMediaMessage/${instance}`,
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        apikey: evoKey,
      },
      body: JSON.stringify({ message: messageData, convertToMp4: false }),
    }
  );
  if (!mediaRes.ok) {
    throw new Error(`Evolution media error ${mediaRes.status}: ${await mediaRes.text()}`);
  }
  const mediaJson = await mediaRes.json();
  const base64 = mediaJson.base64;
  if (!base64) {
    throw new Error("No base64 audio returned by Evolution API.");
  }

  const buffer = Buffer.from(base64, "base64");
  const form = new FormData();
  form.append("file", new Blob([buffer], { type: "audio/ogg" }), "audio.ogg");
  form.append("model", "whisper-large-v3-turbo");
  form.append("language", "pt");

  const sttRes = await fetch(GROQ_STT_URL, {
    method: "POST",
    headers: { Authorization: `Bearer ${groqKey}` },
    body: form,
  });
  if (!sttRes.ok) {
    throw new Error(`Groq Whisper error ${sttRes.status}: ${await sttRes.text()}`);
  }
  const sttJson = await sttRes.json();
  return String(sttJson.text || "").trim();
}

async function generateElevenLabsAudioBase64(text) {
  const apiKey = process.env.ELEVENLABS_API_KEY;
  if (!apiKey) {
    throw new Error("ELEVENLABS_API_KEY not configured.");
  }
  const voiceId = process.env.ELEVENLABS_VOICE_ID || DEFAULT_ELEVENLABS_VOICE_ID;
  const cleanText = text
    .replace(/[*_`~]/g, "")
    .replace(/[•❌✅🚀💡]/g, "")
    .trim();

  const res = await fetch(
    `https://api.elevenlabs.io/v1/text-to-speech/${voiceId}?output_format=mp3_44100_128`,
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "xi-api-key": apiKey,
      },
      body: JSON.stringify({
        text: cleanText,
        model_id: "eleven_flash_v2_5",
      }),
    }
  );
  if (!res.ok) {
    throw new Error(`ElevenLabs error ${res.status}: ${await res.text()}`);
  }
  const arrayBuf = await res.arrayBuffer();
  return Buffer.from(arrayBuf).toString("base64");
}

async function sendEvolutionAudio(instance, number, base64Audio) {
  const baseUrl = (process.env.EVOLUTION_API_URL || "").replace(/\/$/, "");
  const apiKey = process.env.EVOLUTION_API_KEY;
  if (!baseUrl || !apiKey) {
    throw new Error("EVOLUTION_API_URL or EVOLUTION_API_KEY not configured.");
  }

  const res = await fetch(`${baseUrl}/message/sendWhatsAppAudio/${instance}`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      apikey: apiKey,
    },
    body: JSON.stringify({
      number,
      audio: base64Audio,
    }),
  });
  if (!res.ok) {
    throw new Error(`Evolution audio send error ${res.status}: ${await res.text()}`);
  }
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
    body: JSON.stringify({
      number,
      text,
    }),
  });
  if (!res.ok) {
    throw new Error(`Evolution send error ${res.status}: ${await res.text()}`);
  }
}

async function sendEvolutionMenu(instance, number, userName) {
  const firstName = (userName || "").trim().split(/\s+/)[0] || "olá";

  const menuText = [
    `Olá, *${firstName}*! 👋 Sou o *Miúdo*, seu assistente financeiro.`,
    "",
    "Escolha uma opção respondendo com o número:",
    "1️⃣ *Resumo da Semana*",
    "2️⃣ *Alterar Planejamento Mensal*",
    "3️⃣ *Tirar Dúvidas*",
  ].join("\n");

  await sendEvolutionText(instance, number, menuText);
}

async function getChatState(db, uid) {
  try {
    const snap = await db
      .collection("users")
      .doc(uid)
      .collection("assistant_memory")
      .doc("whatsapp")
      .get();
    return snap.exists ? snap.data() || {} : {};
  } catch (_) {
    return {};
  }
}

async function setChatState(db, uid, patch) {
  try {
    await db
      .collection("users")
      .doc(uid)
      .collection("assistant_memory")
      .doc("whatsapp")
      .set(
        {
          ...patch,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        },
        { merge: true }
      );
  } catch (_) {}
}

function weeksOfMonthExact(year, month1Based) {
  // Exact same Monday-to-Sunday 4-day majority rule as Flutter WeekCalendar.weeksOfMonth
  const first = new Date(year, month1Based - 1, 1);
  const last = new Date(year, month1Based, 0);
  // Find Monday on or before `first`
  const firstDow = (first.getDay() + 6) % 7; // Mon=0 .. Sun=6
  let cursor = new Date(year, month1Based - 1, 1 - firstDow);
  const weeks = [];
  while (cursor <= last) {
    const start = new Date(cursor.getFullYear(), cursor.getMonth(), cursor.getDate());
    const end = new Date(start.getFullYear(), start.getMonth(), start.getDate() + 6);
    // Count how many days of [start..end] fall in (year, month1Based)
    let inMonth = 0;
    for (let d = 0; d < 7; d++) {
      const day = new Date(start.getFullYear(), start.getMonth(), start.getDate() + d);
      if (day.getFullYear() === year && day.getMonth() === month1Based - 1) {
        inMonth++;
      }
    }
    if (inMonth >= 4) {
      weeks.push({ start, end });
    }
    cursor = new Date(start.getFullYear(), start.getMonth(), start.getDate() + 7);
  }
  return weeks;
}

function getPlanMonthOptions() {
  const monthNames = [
    "Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho",
    "Julho", "Agosto", "Setembro", "Outubro", "Novembro", "Dezembro",
  ];
  const now = new Date();
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const options = [];

  for (let offset = 0; offset <= 2; offset++) {
    const cursor = new Date(now.getFullYear(), now.getMonth() + offset, 1);
    const y = cursor.getFullYear();
    const m = cursor.getMonth(); // 0-based
    const calWeeks = weeksOfMonthExact(y, m + 1);
    const totalWeeks = calWeeks.length;
    let availableWeeks = totalWeeks;
    if (offset === 0) {
      const remaining = calWeeks.filter((w) => w.end >= today).length;
      availableWeeks = Math.max(1, remaining);
    }
    const monthKey = `${y}-${String(m + 1).padStart(2, "0")}`;
    options.push({
      index: offset + 1,
      monthKey,
      label: `${monthNames[m]}/${y}`,
      availableWeeks,
      isCurrentMonth: offset === 0,
    });
  }
  return options;
}

const processedMessageIds = new Set();

async function claimMessageOnce(db, msgId) {
  if (!msgId) return true;
  if (processedMessageIds.has(msgId)) return false;
  processedMessageIds.add(msgId);
  if (processedMessageIds.size > 200) {
    const first = processedMessageIds.values().next().value;
    processedMessageIds.delete(first);
  }
  const safeId = msgId.replace(/[^a-zA-Z0-9_-]/g, "_").slice(0, 120);
  const ref = db.collection("bot_processed_messages").doc(safeId);
  try {
    await ref.create({
      msgId,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    return true;
  } catch (err) {
    // Firestore ALREADY_EXISTS (code 6) means another instance already claimed it
    if (err && (err.code === 6 || /already exists/i.test(String(err.message || "")))) {
      return false;
    }
    throw err;
  }
}

async function processIncomingMessage(instance, data) {
  const key = data.key || {};
  if (key.fromMe) return false;

  const rawJid = String(
    key.remoteJid?.endsWith("@lid") && key.remoteJidAlt
      ? key.remoteJidAlt
      : key.remoteJid || ""
  );
  if (!rawJid || rawJid.endsWith("@g.us")) {
    return false;
  }

  const from = rawJid.replace(/@.*/, "");
  const msg = data.message || {};
  let receivedAudio = false;
  let text = (
    msg.conversation ||
    msg.extendedTextMessage?.text ||
    msg.buttonsResponseMessage?.selectedDisplayText ||
    msg.listResponseMessage?.title ||
    msg.templateButtonReplyMessage?.selectedDisplayText ||
    ""
  ).trim();

  if (!text && msg.audioMessage) {
    receivedAudio = true;
    text = await transcribeEvolutionAudio(instance, data);
    console.log("Transcribed audio from", from, "len:", text.length);
  }

  if (!from || !text) {
    return false;
  }

  const db = getDb();
  const msgId = String(key.id || "");
  const claimed = await claimMessageOnce(db, msgId);
  if (!claimed) {
    console.log("Skipping duplicate message:", msgId);
    return false;
  }

  console.log("Evolution msg from:", from, "instance:", instance);
  const user = await findUserByWhatsapp(db, from);
  if (!user) {
    await sendEvolutionText(
      instance,
      from,
      "Olá! Não encontrei seu número vinculado no Miúdo. Abra o app → Editar Meu Perfil e salve seu número de WhatsApp (com DDI 55 + DDD)."
    );
    return true;
  }

  if (/^\/limpar$/i.test(text)) {
    await db
      .collection("users")
      .doc(user.uid)
      .collection("assistant_memory")
      .doc("whatsapp")
      .delete();
    await sendEvolutionText(
      instance,
      from,
      "Memória da conversa limpa! Pode mandar uma nova dúvida ou digitar *menu*."
    );
    return true;
  }

  const normalized = text
    .toLowerCase()
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .trim();

  const chatState = await getChatState(db, user.uid);
  const currentMode = chatState.mode || null;

  // Greeting or explicit menu request -> send menu
  const isGreeting =
    /^(oi+|ola+|opa|eai|e ai|menu|inicio|iniciar|comecar|bom dia|boa tarde|boa noite|hey|hello)[!.,?]*$/i.test(
      normalized
    );
  if (
    isGreeting &&
    currentMode !== "awaiting_monthly_plan" &&
    currentMode !== "awaiting_plan_month"
  ) {
    await sendEvolutionMenu(instance, from, user.name);
    return true;
  }

  // Option 3: Tirar Dúvidas
  if (
    currentMode !== "awaiting_plan_month" &&
    currentMode !== "awaiting_monthly_plan" &&
    (normalized === "3" ||
      normalized === "tirar duvidas" ||
      normalized === "duvidas")
  ) {
    await setChatState(db, user.uid, { mode: null });
    await sendEvolutionText(
      instance,
      from,
      "Perfeito! Pode mandar sua dúvida por *texto ou áudio* — seja sobre compras, parcelamentos, caixinhas ou como configurar qualquer coisa no app Miúdo. 💬🎙️"
    );
    return true;
  }

  // Option 2: Alterar Planejamento Mensal (owner only) -> Step 1: pick month
  if (
    currentMode !== "awaiting_plan_month" &&
    currentMode !== "awaiting_monthly_plan" &&
    (normalized === "2" || normalized.includes("alterar planejamento"))
  ) {
    const famSnap = user.familyId
      ? await db.collection("families").doc(user.familyId).get()
      : null;
    const ownerId = famSnap?.exists ? famSnap.data()?.ownerId : "";
    if (!user.familyId || ownerId !== user.uid) {
      await sendEvolutionText(
        instance,
        from,
        "Apenas o *criador da família* pode alterar o planejamento mensal geral. Peça para ele acessar esta opção no Miúdo! 🔒"
      );
      return true;
    }
    const opts = getPlanMonthOptions();
    await setChatState(db, user.uid, { mode: "awaiting_plan_month" });
    const lines = [
      "Qual mês você deseja alterar o planejamento? *(máximo de 2 meses subsequentes)*",
      "",
      ...opts.map((o) => {
        const semLabel =
          o.availableWeeks === 1
            ? "1 semana disponível"
            : `${o.availableWeeks} semanas disponíveis`;
        const emoji = o.index === 1 ? "1️⃣" : o.index === 2 ? "2️⃣" : "3️⃣";
        return `${emoji} *${o.label}* (${semLabel})`;
      }),
      "",
      "_(Responda *1*, *2* ou *3* — ou digite *cancelar*)_",
    ];
    await sendEvolutionText(instance, from, lines.join("\n"));
    return true;
  }

  // Step 2: user picked which month to alter
  if (currentMode === "awaiting_plan_month") {
    if (/^(cancelar|sair|voltar)$/i.test(normalized)) {
      await setChatState(db, user.uid, { mode: null });
      await sendEvolutionText(instance, from, "Tudo bem, mantive o planejamento atual intacto! 👍");
      return true;
    }
    const opts = getPlanMonthOptions();
    const chosen = opts.find(
      (o) =>
        normalized === String(o.index) ||
        normalized.includes(
          o.label
            .split("/")[0]
            .toLowerCase()
            .normalize("NFD")
            .replace(/[\u0300-\u036f]/g, "")
        )
    );
    if (!chosen) {
      await sendEvolutionText(
        instance,
        from,
        "Não entendi o mês. Responda com *1*, *2* ou *3* (ou digite *cancelar*)."
      );
      return true;
    }
    await setChatState(db, user.uid, {
      mode: "awaiting_monthly_plan",
      targetMonthKey: chosen.monthKey,
      targetMonthLabel: chosen.label,
      availableWeeks: chosen.availableWeeks,
      isCurrentMonth: chosen.isCurrentMonth,
    });
    const semLabel =
      chosen.availableWeeks === 1
        ? "1 semana disponível"
        : `${chosen.availableWeeks} semanas disponíveis`;
    await sendEvolutionText(
      instance,
      from,
      `Perfeito! Você escolheu *${chosen.label}* (${semLabel}).\n\nMe conte qual é o seu plano para esse mês (ex.: guardar mais para um objetivo, reduzir mercado/imprevistos ou encaixar um gasto extra). Vou montar o ajuste sem deixar nenhuma conta atrasar! 📋\n\n_(Digite *cancelar* se quiser voltar)_`
    );
    return true;
  }

  // Step 3: handle user's desired monthly plan -> propose with Before vs After and ask confirmation
  if (currentMode === "awaiting_monthly_plan") {
    if (/^(cancelar|sair|voltar)$/i.test(normalized)) {
      await setChatState(db, user.uid, { mode: null, pendingOverride: null });
      await sendEvolutionText(instance, from, "Tudo bem, mantive o planejamento atual intacto! 👍");
      return true;
    }

    const [context, history] = await Promise.all([
      buildFinancialContext(db, user),
      loadConversationMemory(db, user.uid),
    ]);
    const now = new Date();
    const defaultKey = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, "0")}`;
    const monthKey = chatState.targetMonthKey || defaultKey;
    const monthLabel = chatState.targetMonthLabel || monthKey;
    const availableWeeks = Number(chatState.availableWeeks || 4);
    const isCurrentMonth = chatState.isCurrentMonth !== false;

    const planPrompt = [
      `O criador da família quer alterar o planejamento APENAS do mês ${monthLabel} (${monthKey}), que possui ${availableWeeks} semana(s) disponível(is) para ajuste, com o seguinte pedido: "${text}".`,
      "REGRAS OBRIGATÓRIAS:",
      "1. NUNCA deixe nenhuma conta fixa/parcela com vencimento nesse mês sem pagamento em dia.",
      "2. ORDEM DE PRIORIDADE AO COBRIR CONTAS/PARCELAS (REGRA DE OURO):",
      "   - 1º: SEMPRE use o *Livre Semanal* (e reduza `minWeeklyFreeCents` primeiro) para cobrir diferenças ou antecipações!",
      "   - 2º: NUNCA reduza Mercado, Imprevistos ou outras caixinhas enquanto ainda houver *Livre Semanal* sobrando para cobrir o valor.",
      "   - 3º: Só reduza Imprevistos ou Mercado se zerar o Livre Semanal ainda NÃO for suficiente.",
      "3. ATENÇÃO A PARCELAS: Quando o usuário falar em 'pagar a parcela' de uma compra parcelada (ex.: PS5), refere-se APENAS à parcela mensal daquele mês (`valorMensal`, ex.: R$ 1.000/mês, descontando o que já está guardado na caixinha), e NUNCA ao saldo total restante da dívida (`restante`, ex.: R$ 3.400), a menos que ele diga explicitamente 'quitar tudo'.",
      "3. CONSIDERE TODOS OS MEMBROS DA FAMÍLIA: Verifique `membros_familia` antes de propor qualquer plano! Se algum membro tiver `semana_sem_renda` preenchido (ex.: Aluguel abatido automaticamente zerando a renda na Semana 4), esse membro NÃO tem renda disponível nessa semana — leve isso em conta no plano e avise claramente.",
      "4. Mostre claramente o comparativo *ANTES → DEPOIS* em reais (R$) para cada item alterado (ex.: Imprevistos, Mercado, Mínimo Livre Semanal) e estime quanto vai sobrar *livre por semana* depois da mudança, para o usuário ter noção real do impacto.",
      "4. Comece a resposta com [TEXTO], seja claro e direto em bullets simples (sem tabelas Markdown).",
      "5. NÃO diga que já foi salvo! Apenas apresente a proposta.",
      "6. NO FINAL DA RESPOSTA, inclua exatamente um bloco JSON dentro de ```json ... ``` com os novos valores em centavos (inteiros >= 0), `spreadEvenly` (true para distribuir parcelas/objetivos igualmente pelas semanas) e `billMaxWeeks` (mapa opcional `{nome_em_minusculas: numero_da_semana}` caso o usuário peça para antecipar/pagar alguma conta/parcela até a semana X, ex.: `{\"ps5\": 4}`):",
      '```json\n{"emergencyReserveMonthlyCents": 0, "groceryBudgetMonthlyCents": 0, "minWeeklyFreeCents": 0, "spreadEvenly": true, "billMaxWeeks": {}, "summary": "Resumo curto de 1 linha do ajuste"}\n```',
    ].join("\n");

    const rawReply = await askGroq(context, planPrompt, { receivedAudio: false, history });
    const jsonMatch = rawReply.match(/```json\s*([\s\S]*?)```/i);
    let pendingOverride = null;
    if (jsonMatch) {
      try {
        const parsed = JSON.parse(jsonMatch[1]);
        pendingOverride = {
          monthKey,
          monthLabel,
          availableWeeks,
          isCurrentMonth,
          requestText: text,
          summary: String(parsed.summary || "Ajuste mensal criado pela IA").slice(0, 200),
          emergencyReserveMonthlyCents: Math.max(0, Math.round(Number(parsed.emergencyReserveMonthlyCents) || 0)),
          groceryBudgetMonthlyCents: Math.max(0, Math.round(Number(parsed.groceryBudgetMonthlyCents) || 0)),
          minWeeklyFreeCents: Math.max(0, Math.round(Number(parsed.minWeeklyFreeCents) || 0)),
          spreadEvenly: parsed.spreadEvenly !== false,
          billMaxWeeks:
            parsed.billMaxWeeks && typeof parsed.billMaxWeeks === "object"
              ? parsed.billMaxWeeks
              : {},
        };
      } catch (parseErr) {
        console.warn("Could not parse monthly plan JSON:", parseErr.message || parseErr);
      }
    }

    const cleanReply = rawReply
      .replace(/```json[\s\S]*?```/gi, "")
      .replace(/^\s*\[(AUDIO|TEXTO)\]\s*/i, "")
      .trim();

    if (pendingOverride) {
      await setChatState(db, user.uid, {
        mode: "awaiting_plan_confirm",
        pendingOverride,
      });
      const confirmPrompt = [
        cleanReply,
        "",
        `Deseja aplicar esse ajuste em *${monthLabel}* para toda a família?`,
        "1️⃣ *Sim, aplicar agora*",
        "2️⃣ *Não, cancelar*",
      ].join("\n");
      await saveConversationMemory(db, user.uid, history, text, cleanReply);
      await sendEvolutionText(instance, from, confirmPrompt);
      return true;
    }

    await setChatState(db, user.uid, { mode: null, pendingOverride: null });
    await saveConversationMemory(db, user.uid, history, text, cleanReply);
    await sendEvolutionText(instance, from, cleanReply);
    return true;
  }

  // Step 4: user confirms or cancels applying the proposed monthly plan
  if (currentMode === "awaiting_plan_confirm") {
    const pending = chatState.pendingOverride;
    const isYes = /^(1|sim|s|aplicar|confirmar|confirmo|pode aplicar|pode fazer|ok|beleza)[!.,?]*$/i.test(normalized);
    const isNo = /^(2|nao|n|cancelar|cancela|voltar|sair|deixa)[!.,?]*$/i.test(normalized);

    if (isYes && pending && user.familyId) {
      await db
        .collection("families")
        .doc(user.familyId)
        .collection("monthly_overrides")
        .doc(pending.monthKey)
        .set(
          {
            ...pending,
            createdBy: user.uid,
            updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
      if (pending.isCurrentMonth) {
        await db.collection("families").doc(user.familyId).update({
          emergencyReserveMonthlyCents: pending.emergencyReserveMonthlyCents,
          groceryBudgetMonthlyCents: pending.groceryBudgetMonthlyCents,
          minWeeklyFreeCents: pending.minWeeklyFreeCents,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
      }
      await setChatState(db, user.uid, { mode: null, pendingOverride: null });
      await sendEvolutionText(
        instance,
        from,
        `✅ *Confirmado!* O novo planejamento de *${pending.monthLabel}* foi aplicado para toda a família no app Miúdo.`
      );
      return true;
    }

    if (isNo || !pending) {
      await setChatState(db, user.uid, { mode: null, pendingOverride: null });
      await sendEvolutionText(
        instance,
        from,
        "Tudo bem, alteração cancelada! O planejamento da família continua como estava. 👍"
      );
      return true;
    }

    await sendEvolutionText(
      instance,
      from,
      "Responda *1* para aplicar o ajuste no app ou *2* para cancelar."
    );
    return true;
  }

  // Option 1: Resumo da Semana
  const effectiveQuestion =
    normalized === "1" || normalized.includes("resumo da semana")
      ? "Me envie um resumo bem organizado e claro da minha semana atual (começando com [TEXTO]): renda, contas e caixinhas para separar, próximos vencimentos e quanto sobra livre."
      : text;

  const [context, history] = await Promise.all([
    buildFinancialContext(db, user),
    loadConversationMemory(db, user.uid),
  ]);
  const rawReply = await askGroq(context, effectiveQuestion, {
    receivedAudio,
    history,
  });
  const wantsAudio = /^\s*\[AUDIO\]/i.test(rawReply);
  const cleanReply = rawReply.replace(/^\s*\[(AUDIO|TEXTO)\]\s*/i, "").trim();

  await saveConversationMemory(db, user.uid, history, text, cleanReply);

  if (wantsAudio && process.env.ELEVENLABS_API_KEY) {
    try {
      const audioB64 = await generateElevenLabsAudioBase64(cleanReply);
      await sendEvolutionAudio(instance, from, audioB64);
      return true;
    } catch (ttsErr) {
      console.error("TTS fallback to text:", ttsErr);
    }
  }

  await sendEvolutionText(instance, from, cleanReply);
  return true;
}

async function handler(req, res) {
  if (req.method !== "POST") {
    return res.status(200).json({ status: "ok", service: "miudo-evolution" });
  }

  try {
    const body = req.body || {};
    const event = String(body.event || "").toLowerCase();
    const instance = body.instance || "Miudo";
    const data = body.data || {};
    const key = data.key || {};
    console.log(
      "Evolution POST:",
      event,
      "instance:",
      instance,
      "fromMe:",
      key.fromMe,
      "remoteJid:",
      key.remoteJid,
      "remoteJidAlt:",
      key.remoteJidAlt
    );

    if (event !== "messages.upsert" && event !== "messages_upsert") {
      return res.status(200).end();
    }

    await processIncomingMessage(instance, data);
    return res.status(200).end();
  } catch (err) {
    console.error("evolution webhook error:", err);
    return res.status(200).end();
  }
}

handler.processIncomingMessage = processIncomingMessage;
module.exports = handler;
