-- ============================================================
-- 012 — Configurações por condomínio (item 6, 1.0.30+31)
-- App: Pacoti 1.0.30+31
--
-- Fecha o achado A3 (005 §8): as configurações deixam de ser só
-- globais (tabela `configuracoes`) e ganham uma linha POR
-- condomínio — sem mexer na tabela global (o WhatsApp continua
-- nela):
--   - pin_fixo_habilitado: o PIN fixo de 4 dígitos do morador vale
--     neste condomínio (default true = como hoje).
--   - logout_horas: duração do turno do porteiro em horas
--     (default 12 = como hoje; 1–24).
--
-- Sem esta tabela o app usa os defaults (fail-open): nada muda
-- até o SQL ser rodado. Idempotente: pode rodar de novo sem erro.
-- Rodar no SQL Editor do Supabase (projeto App Pacoti).
-- ============================================================

create table if not exists public.configuracoes_condominio (
  condominio_id uuid primary key
    references public.condominios(id) on delete cascade,
  pin_fixo_habilitado boolean not null default true,
  logout_horas int not null default 12
    check (logout_horas between 1 and 24),
  updated_at timestamptz not null default now()
);

alter table public.configuracoes_condominio enable row level security;

-- Leitura: o próprio condomínio (ou o master, que vê todos).
drop policy if exists "config_condo_select"
  on public.configuracoes_condominio;
create policy "config_condo_select" on public.configuracoes_condominio
  for select to authenticated
  using (condominio_id = public.current_condominio_id()
         or public.is_master());

-- Escrita: só admin do condomínio (ou master). O porteiro lê os
-- defaults pela tela de entrega, mas não altera nada.
drop policy if exists "config_condo_write_admin"
  on public.configuracoes_condominio;
create policy "config_condo_write_admin" on public.configuracoes_condominio
  for all to authenticated
  using ((condominio_id = public.current_condominio_id()
          and public.is_admin())
         or public.is_master())
  with check ((condominio_id = public.current_condominio_id()
               and public.is_admin())
              or public.is_master());
