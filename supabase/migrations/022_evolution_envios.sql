-- ============================================================
-- 022 — envios_whatsapp (item 5, 1.0.35+36)
-- ============================================================
-- Tabela de envios do aviso automático (Evolution API): idempotência
-- + auditoria do auto-envio e do reenvio manual.
--
-- Regra de escrita (lado do app, EvolutionNotifier.send):
--   1. Insere uma linha por pacote do lote com status 'enviando'
--      ANTES de chamar a Edge Function, com idempotency_key do lote.
--   2. Se o insert falhar por conflito único, o disparo é abortado
--      como duplicata (a pré-checagem no app evita o caso comum;
--      a trava real é o UNIQUE aqui + o índice abaixo).
--   3. Depois da resposta da função, as linhas viram 'enviado'
--      (com evolution_message_id) ou 'falhou' (com erro).
-- `last_notified_at` continua sendo atualizado SÓ no sucesso
-- confirmado (200 + key.id) — o selo "Avisado" continua
-- significando "morador realmente avisado".
--
-- Trava anti-duplicata por pacote+janela: 1 envio por pacote a
-- cada minuto (o cooldown de 60s do app é por morador; isto aqui
-- é por pacote e vale entre dois celulares de porteiros).
--
-- Tipos conferidos contra as migrations: protocolos.id uuid (001),
-- moradores.id uuid (001), condominios.id uuid (001_condominios).
-- Nenhum ON CONFLICT aqui (a trava é UNIQUE + pré-checagem no app).
-- RLS espelha o padrão tenant-wide da 010 (protocolos_select /
-- protocolos_update): o porteiro insere a linha 'enviando' e
-- atualiza para 'enviado'/'falhou'; DELETE só admin (como
-- notificacoes_delete_admin). Não há UPDATE admin-only aqui porque
-- o próprio porteiro precisa atualizar o status após o envio.
-- ============================================================

create table if not exists public.envios_whatsapp (
  id uuid primary key default uuid_generate_v4(),
  protocolo_id uuid not null references public.protocolos(id),
  morador_id uuid not null references public.moradores(id),
  condominio_id uuid not null references public.condominios(id),
  origem text not null check (origem in ('auto', 'manual')),
  idempotency_key text not null unique,
  status text not null default 'enviando'
    check (status in ('enviando', 'enviado', 'falhou')),
  evolution_message_id text,
  erro text,
  enviado_em timestamptz default now()
);

create index if not exists idx_envios_protocolo
  on public.envios_whatsapp (protocolo_id);

-- AT TIME ZONE 'UTC': date_trunc sobre timestamptz NÃO é IMMUTABLE
-- (erro 42P17 no índice) — sobre timestamp é. O minuto é em UTC,
-- igual à idempotency_key do app (<morador_id>:<origem>:<yyyyMMddHHmm>).
create unique index if not exists idx_envios_idempotente
  on public.envios_whatsapp (protocolo_id, date_trunc('minute', enviado_em AT TIME ZONE 'UTC'));

alter table public.envios_whatsapp enable row level security;

drop policy if exists "envios_select" on public.envios_whatsapp;
create policy "envios_select" on public.envios_whatsapp
  for select to authenticated
  using (condominio_id = public.current_condominio_id()
         or public.is_master());

drop policy if exists "envios_insert" on public.envios_whatsapp;
create policy "envios_insert" on public.envios_whatsapp
  for insert to authenticated
  with check (condominio_id = public.current_condominio_id()
              or public.is_master());

drop policy if exists "envios_update" on public.envios_whatsapp;
create policy "envios_update" on public.envios_whatsapp
  for update to authenticated
  using (condominio_id = public.current_condominio_id()
         or public.is_master())
  with check (condominio_id = public.current_condominio_id()
              or public.is_master());

drop policy if exists "envios_delete_admin" on public.envios_whatsapp;
create policy "envios_delete_admin" on public.envios_whatsapp
  for delete to authenticated
  using ((condominio_id = public.current_condominio_id()
          and public.is_admin())
         or public.is_master());

-- ============================================================
-- Verificação (rodar junto, no SQL Editor — só leitura):
-- ============================================================
-- 1. A tabela existe com as colunas e os tipos certos:
select column_name, data_type, is_nullable, column_default
  from information_schema.columns
 where table_schema = 'public'
   and table_name = 'envios_whatsapp'
 order by ordinal_position;

-- 2. As policies existem:
select policyname, cmd
  from pg_policies
 where schemaname = 'public'
   and tablename = 'envios_whatsapp'
 order by policyname;
