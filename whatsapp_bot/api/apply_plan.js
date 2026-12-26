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

module.exports = async function handler(req, res) {
  res.setHeader("Access-Control-Allow-Origin", "*");
  res.setHeader("Access-Control-Allow-Methods", "POST, OPTIONS");
  res.setHeader("Access-Control-Allow-Headers", "Content-Type, Authorization");
  if (req.method === "OPTIONS") return res.status(200).end();
  if (req.method !== "POST") {
    return res.status(405).json({ error: "Method not allowed" });
  }

  try {
    const { familyId, uid, monthKey, monthLabel, isCurrentMonth, plan, remove } = req.body || {};
    if (!familyId || !uid || !monthKey || (!plan && !remove)) {
      return res.status(400).json({ error: "Missing required fields" });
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

    const famRef = db.collection("families").doc(familyId);
    const famSnap = await famRef.get();
    if (!famSnap.exists) {
      return res.status(404).json({ error: "Family not found" });
    }
    const family = famSnap.data() || {};
    if (family.ownerId !== uid) {
      return res.status(403).json({
        error: "Apenas o criador da família pode alterar o planejamento com IA.",
      });
    }

    if (remove) {
      await famRef.collection("monthly_overrides").doc(String(monthKey)).delete();
      return res.status(200).json({ status: "ok", removed: true });
    }

    const overrideData = {
      monthKey: String(monthKey),
      monthLabel: String(monthLabel || monthKey),
      summary: String(plan.summary || plan.title || "Ajuste criado pelo Miúdo IA").slice(0, 200),
      emergencyReserveMonthlyCents: Math.max(0, Math.round(Number(plan.emergencyReserveMonthlyCents) || 0)),
      groceryBudgetMonthlyCents: Math.max(0, Math.round(Number(plan.groceryBudgetMonthlyCents) || 0)),
      minWeeklyFreeCents: Math.max(0, Math.round(Number(plan.minWeeklyFreeCents) || 0)),
      spreadEvenly: plan.spreadEvenly !== false,
      billMaxWeeks:
        plan.billMaxWeeks && typeof plan.billMaxWeeks === "object"
          ? plan.billMaxWeeks
          : {},
      createdBy: uid,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    };

    await famRef.collection("monthly_overrides").doc(String(monthKey)).set(overrideData, {
      merge: true,
    });


    return res.status(200).json({ status: "ok" });
  } catch (err) {
    console.error("apply_plan error:", err);
    return res.status(500).json({ error: String(err.message || err) });
  }
};
