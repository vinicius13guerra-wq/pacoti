# Edge Function `enviar-whatsapp` — deploy

Função que o app Pacoti chama para enviar o aviso ao morador via
Evolution API. O app nunca vê a API key — ela vive só aqui, como
segredo da função.

> **Não faça deploy por conta própria sem o Vinicius saber:** o
> deploy e os segredos abaixo precisam do acesso ao projeto Supabase
> (dashboard ou CLI). Este README é só o passo a passo.

## 1. Deploy da função

No terminal, na raiz do repositório (com a Supabase CLI logada no
projeto do Pacoti):

```bash
supabase functions deploy enviar-whatsapp
```

Ou pelo dashboard: **Edge Functions → Deploy a new function**,
nome `enviar-whatsapp`, e cole o conteúdo de `index.ts`.

## 2. Segredos (obrigatórios)

Pela CLI:

```bash
supabase secrets set EVOLUTION_BASE_URL=https://evolution.seudominio.com
supabase secrets set EVOLUTION_API_KEY=<api-key-global-da-evolution>
supabase secrets set EVOLUTION_INSTANCE=portaria-ideale
```

Ou pelo dashboard: **Edge Functions → enviar-whatsapp → Secrets**.

| Segredo | Valor | De onde vem |
|---|---|---|
| `EVOLUTION_BASE_URL` | URL pública da Evolution, sem barra no fim | Instalação na VPS (passo posterior) |
| `EVOLUTION_API_KEY` | API key global gerada na instalação | Instalação na VPS |
| `EVOLUTION_INSTANCE` | Nome da instância (ex.: `portaria-ideale`) | Dashboard da Evolution (`/manager`), após escanear o QR com o número da portaria |

Sem os três, a função responde `{ok:false, error:"evolution_nao_configurada"}`
e o app registra a falha (selo "Falha no aviso" no card).

## 3. Apontar o app para ela

Nada a configurar no app para achar a função: o nome
`enviar-whatsapp` está fixo no `EvolutionNotifier`. Só falta dizer
ao app **que a Evolution existe** — duas chaves na tabela global
`configuracoes` (o WhatsApp hoje é global, não por condomínio).
Rodar no SQL Editor do Supabase (a escrita em `configuracoes` é
só admin — policy `configuracoes_write_admin`, 005 §8):

```sql
insert into public.configuracoes (chave, valor)
values
  ('evolution_url', 'https://evolution.seudominio.com'),
  ('evolution_instance', 'portaria-ideale')
on conflict (chave) do update set valor = excluded.valor;
```

Sem essas duas chaves, o app usa o fluxo manual (wa.me) — ausência
de config **não** é erro. Com elas, o envio vira automático.

## 4. Migrations antes (ordem)

Rodar no SQL Editor, nesta ordem, antes de testar o app novo
(ordem completa do lote: 022 → 023 → 024 → 025 → 026; aqui só as
duas que o caminho da Evolution exige):

1. `022_evolution_envios.sql` (tabela de envios + idempotência)
2. `026_notificacao_status_falha.sql` (estado de falha no card)

Sem a 022, o app não consegue inserir a linha `enviando` e o
envio automático falha (o erro aparece no selo do card).

## 5. Teste

1. Com a Evolution no ar e a instância conectada (QR escaneado),
   registre uma encomenda no app.
2. O morador deve receber o WhatsApp automático em segundos.
3. No banco: `select * from public.envios_whatsapp order by enviado_em desc limit 5;`
   — a linha deve estar `enviado` com `evolution_message_id`.
4. Sem a Evolution (ou com a instância desconectada): o registro
   conclui do mesmo jeito, o card mostra "Falha no aviso — tentar
   novamente" e o botão vira "Reenviar".

Para testar a função isolada (com um JWT de usuário válido):

```bash
curl -X POST https://<project-ref>.supabase.co/functions/v1/enviar-whatsapp \
  -H "Authorization: Bearer <jwt-do-usuario>" \
  -H "Content-Type: application/json" \
  -d '{"to":"5531999999999","message":"teste","idempotencyKey":"teste-manual","protocoloIds":[],"moradorId":"00000000-0000-0000-0000-000000000000","condominioId":"00000000-0000-0000-0000-000000000000","origem":"manual"}'
```

Resposta esperada: `{"ok":true,"messageId":"..."}` (e o número de
teste recebe a mensagem).

## 6. O que NÃO está aqui (passos posteriores)

- **Instalação da Evolution na VPS + QR** — precisa de acesso SSH
  do Vinicius. Sem ela, não há `EVOLUTION_BASE_URL` nem instância.
- **Webhook de entrega/leitura** — hoje "enviado" significa
  "aceito pela Evolution" (200 + key.id), não entrega no celular do
  morador. A prova real virá com o webhook (a Evolution chama um
  endpoint de volta e atualiza o status).
- **Multi-condomínio** — hoje a config é global (uma instância para
  todos os condomínios). Com vários condomínios usando a Evolution,
  a config migra para `configuracoes_condominio` (uma instância por
  condomínio).
