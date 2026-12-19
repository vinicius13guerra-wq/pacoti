-- Migration 001: multi-condomínio (Pacoti)
-- Rodar no editor SQL do Supabase (Dashboard > SQL Editor > New query).
-- NÃO foi aplicada por API: só criar o arquivo e rodar manualmente.
--
-- O isolamento entre condomínios é feito nas queries do app (filtro por
-- condominio_id em moradores, protocolos e profiles). O RLS NÃO foi
-- alterado aqui.
--
-- Depois de rodar: os registros antigos ficam com condominio_id NULL e
-- não aparecem para nenhum condomínio até serem vinculados. Para
-- vincular os dados existentes ao primeiro condomínio criado, rode:
--   update public.moradores set condominio_id = '<id do condomínio>'
--     where condominio_id is null;
--   update public.protocolos set condominio_id = '<id do condomínio>'
--     where condominio_id is null;
--   update public.profiles set condominio_id = '<id do condomínio>'
--     where condominio_id is null;

create table if not exists public.condominios (
  id uuid primary key default gen_random_uuid(),
  nome text not null,
  codigo_convite text not null unique,
  created_at timestamptz not null default now()
);

alter table public.profiles
  add column if not exists condominio_id uuid references public.condominios(id);

alter table public.moradores
  add column if not exists condominio_id uuid references public.condominios(id);

alter table public.protocolos
  add column if not exists condominio_id uuid references public.condominios(id);

create index if not exists idx_moradores_condominio_id
  on public.moradores (condominio_id);

create index if not exists idx_protocolos_condominio_id
  on public.protocolos (condominio_id);

create index if not exists idx_profiles_condominio_id
  on public.profiles (condominio_id);
