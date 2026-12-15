module.exports = function handler(req, res) {
  res.setHeader("Content-Type", "text/html; charset=utf-8");
  res.status(200).send(`<!DOCTYPE html>
<html lang="pt-BR">
<head><meta charset="utf-8"><title>Política de Privacidade - Miúdo</title></head>
<body style="font-family:sans-serif;max-width:680px;margin:40px auto;padding:0 20px;line-height:1.6">
  <h1>Política de Privacidade — Miúdo Assistente</h1>
  <p>O Miúdo Assistente é um assistente financeiro pessoal e familiar que utiliza a API do WhatsApp exclusivamente para responder dúvidas enviadas voluntariamente pelo usuário cadastrado no aplicativo Miúdo.</p>
  <p>Os dados financeiros são armazenados de forma privada no Firebase Firestore e nunca são vendidos ou compartilhados com terceiros para fins comerciais.</p>
  <p>Para solicitar exclusão dos seus dados, basta remover seu número de WhatsApp nas configurações do perfil no aplicativo Miúdo.</p>
</body>
</html>`);
};
