-- ============================================================
-- 016 — Início do turno por condomínio (item 9, 1.0.31+32)
-- App: Pacoti 1.0.31+32
--
-- Adiciona turno_inicio_min em configuracoes_condominio (012):
-- a hora do dia em que os turnos do condomínio começam, em
-- minutos desde meia-noite (ex.: 07:00 = 420, 13:54 = 834).
--
-- Por que int e não `time`: a tabela já usa int para
-- logout_horas (012) e o app lê/grava o valor sem parse — um
-- `time` voltaria do PostgREST como string ("07:00:00") e
-- precisaria de parse nos dois lados. E a âncora é hora de
-- parede local, nunca um instante: timestamptz seria o tipo
-- errado (amarraria a âncora a um dia e a um fuso).
--
-- Default 07:00 = 420. Com a âncora, os limites do turno são
-- âncora + k × logout_horas e a sessão do porteiro encerra no
-- próximo limite depois do login (ex.: âncora 13:54, intervalo
-- 6h -> limites 13:54/19:54/01:54/07:54; turno começado às
-- 13:54 encerra às 19:54).
--
-- Sem esta migration o app mantém o comportamento atual
-- (intervalo em horas a partir do login): o getCondoSettings
-- detecta a coluna ausente e devolve hasShiftAnchor=false.
-- Idempotente: pode rodar de novo sem erro.
-- Rodar no SQL Editor do Supabase (projeto App Pacoti),
-- DEPOIS da 015.
-- ============================================================

alter table public.configuracoes_condominio
  add column if not exists turno_inicio_min int not null default 420
    check (turno_inicio_min between 0 and 1439);
