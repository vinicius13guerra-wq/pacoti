// ============================================================
// enviar-whatsapp — Edge Function (item 5, 1.0.35+36)
//
// Proxy fino entre o app Pacoti e a Evolution API: o app NUNCA vê
// a API key da Evolution (ela é segredo desta função). O app chama
// via supabase.functions.invoke('enviar-whatsapp', body: {...}).
//
// CONTRATO (o app manda exatamente isto — ver EvolutionNotifier):
//   POST body JSON:
//     {
//       "to": "5531999999999",        // morador, só dígitos com DDI
//       "message": "Olá ...",         // texto pronto (mesmo do manual)
//       "idempotencyKey": "<morador_id>:auto:202612291805",
//       "protocoloIds": ["<uuid>", ...],
//       "moradorId": "<uuid>",
//       "condominioId": "<uuid>",
//       "origem": "auto" | "manual"
//     }
//   Resposta (sempre JSON):
//     { "ok": true, "messageId": "3EB0..." }   // Evolution aceitou
//     { "ok": false, "error": "<motivo>" }     // recusado / falhou
//   HTTP: 200 no caminho normal (inclusive ok:false — a função rodou,
//   a Evolution é que recusou); 400 para corpo inválido; 500 quando
//   a função não está configurada (falta segredo).
//
// "ENVIADO" = ACEITO PELA EVOLUTION (2xx + key.id). NÃO é entrega
// nem leitura no celular do morador — a prova real só virá com o
// webhook da Evolution (passo da VPS). Um 2xx SEM key.id é tratado
// como falha (o app só marca last_notified_at no sucesso confirmado).
//
// SEGREDOS (nunca no body, nunca no app):
//   EVOLUTION_BASE_URL  ex.: https://evolution.seudominio.com
//   EVOLUTION_API_KEY   API key global da Evolution
//   EVOLUTION_INSTANCE  ex.: portaria-ideale
//
// IDEMPOTÊNCIA: o app insere a linha 'enviando' em envios_whatsapp
// ANTES de chamar esta função (a trava real é o UNIQUE da 022).
// A função NÃO grava no banco — só envia. O idempotencyKey vem no
// body para rastreio/log e para uma futura dedup aqui dentro.
//
// LIMITAÇÃO CONHECIDA: a função confia no JWT do usuário (o gate
// verify_jwt da plataforma) e não revalida se o morador pertence
// ao condomínio do chamador — qualquer usuário autenticado do
// projeto poderia chamá-la direto. Endurecimento futuro: validar
// morador/condomínio contra o JWT com service_role.
// ============================================================

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  const baseUrl = Deno.env.get("EVOLUTION_BASE_URL");
  const apiKey = Deno.env.get("EVOLUTION_API_KEY");
  const instance = Deno.env.get("EVOLUTION_INSTANCE");
  if (!baseUrl || !apiKey || !instance) {
    console.error("enviar-whatsapp: segredo ausente (EVOLUTION_*)");
    return jsonResponse(
      { ok: false, error: "evolution_nao_configurada" },
      500,
    );
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return jsonResponse({ ok: false, error: "corpo_invalido" }, 400);
  }

  const to = typeof body.to === "string" ? body.to.trim() : "";
  const message = typeof body.message === "string" ? body.message : "";
  if (!/^\d{10,15}$/.test(to) || message.trim() === "") {
    return jsonResponse({ ok: false, error: "parametros_invalidos" }, 400);
  }

  const cleanBase = baseUrl.replace(/\/+$/, "");
  const url = `${cleanBase}/message/sendText/${encodeURIComponent(instance)}`;

  let evoRes: Response;
  try {
    evoRes = await fetch(url, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "apikey": apiKey,
      },
      body: JSON.stringify({ number: to, text: message }),
    });
  } catch (e) {
    console.error("enviar-whatsapp: rede Evolution falhou", e);
    return jsonResponse({ ok: false, error: "evolution_inacessivel" });
  }

  if (!evoRes.ok) {
    const detail = await evoRes.text().catch(() => "");
    console.error(
      `enviar-whatsapp: Evolution HTTP ${evoRes.status}: ${detail}`,
    );
    return jsonResponse({
      ok: false,
      error: `evolution_http_${evoRes.status}`,
    });
  }

  const data = await evoRes.json().catch(() => null) as
    | { key?: { id?: string } }
    | null;
  const messageId = data?.key?.id;
  if (typeof messageId !== "string" || messageId === "") {
    console.error("enviar-whatsapp: Evolution 2xx sem key.id", data);
    return jsonResponse({ ok: false, error: "evolution_sem_key_id" });
  }

  console.log(
    `enviar-whatsapp: ok origem=${body.origem ?? "?"} ` +
      `morador=${body.moradorId ?? "?"} key=${body.idempotencyKey ?? "?"}`,
  );
  return jsonResponse({ ok: true, messageId });
});
