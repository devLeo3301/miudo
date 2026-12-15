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
  ].join("\n");

  const res = await fetch(GROQ_URL, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${apiKey}`,
    },
    body: JSON.stringify({
      model,
      temperature: 0.3,
      max_tokens: 1500,
      reasoning_effort: "low",
      messages: [
        {
          role: "system",
          content: `${systemPrompt}\n\nDados financeiros atuais do usuário (sempre atualizados):\n${JSON.stringify(context)}`,
        },
        ...history,
        {
          role: "user",
          content: `[Canal: ${receivedAudio ? "ÁUDIO" : "TEXTO"}] ${userQuestion}`,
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

const processedMessageIds = new Set();

module.exports = async function handler(req, res) {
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

    if (key.fromMe) {
      return res.status(200).end();
    }

    // Deduplicate when both Global Webhook and Instance Webhook fire for the same message
    const msgId = String(key.id || "");
    if (msgId) {
      if (processedMessageIds.has(msgId)) {
        return res.status(200).end();
      }
      processedMessageIds.add(msgId);
      if (processedMessageIds.size > 200) {
        const first = processedMessageIds.values().next().value;
        processedMessageIds.delete(first);
      }
    }

    const rawJid = String(
      key.remoteJid?.endsWith("@lid") && key.remoteJidAlt
        ? key.remoteJidAlt
        : key.remoteJid || ""
    );
    if (!rawJid || rawJid.endsWith("@g.us")) {
      // Ignore group messages
      return res.status(200).end();
    }

    const from = rawJid.replace(/@.*/, "");
    const msg = data.message || {};
    let receivedAudio = false;
    let text = (
      msg.conversation ||
      msg.extendedTextMessage?.text ||
      ""
    ).trim();

    if (!text && msg.audioMessage) {
      receivedAudio = true;
      text = await transcribeEvolutionAudio(instance, data);
      console.log("Transcribed audio from", from, "len:", text.length);
    }

    if (!from || !text) {
      return res.status(200).end();
    }

    console.log("Evolution msg from:", from, "instance:", instance);
    const db = getDb();
    const user = await findUserByWhatsapp(db, from);
    if (!user) {
      await sendEvolutionText(
        instance,
        from,
        "Olá! Não encontrei seu número vinculado no Miúdo. Abra o app → Editar Meu Perfil e salve seu número de WhatsApp (com DDI 55 + DDD)."
      );
      return res.status(200).end();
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
        "Memória da conversa limpa! Pode mandar uma nova dúvida."
      );
      return res.status(200).end();
    }

    const [context, history] = await Promise.all([
      buildFinancialContext(db, user),
      loadConversationMemory(db, user.uid),
    ]);
    const rawReply = await askGroq(context, text, { receivedAudio, history });
    const wantsAudio = /^\s*\[AUDIO\]/i.test(rawReply);
    const cleanReply = rawReply.replace(/^\s*\[(AUDIO|TEXTO)\]\s*/i, "").trim();

    await saveConversationMemory(db, user.uid, history, text, cleanReply);

    if (wantsAudio && process.env.ELEVENLABS_API_KEY) {
      try {
        const audioB64 = await generateElevenLabsAudioBase64(cleanReply);
        await sendEvolutionAudio(instance, from, audioB64);
        return res.status(200).end();
      } catch (ttsErr) {
        console.error("TTS fallback to text:", ttsErr);
      }
    }

    await sendEvolutionText(instance, from, cleanReply);
    return res.status(200).end();
  } catch (err) {
    console.error("evolution webhook error:", err);
    return res.status(200).end();
  }
};
