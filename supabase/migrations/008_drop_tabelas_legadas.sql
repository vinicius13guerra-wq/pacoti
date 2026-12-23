-- Migration 008 — remover tabelas legadas não utilizadas
--
-- morador, condominio, usuario, encomenda: resto de um schema antigo,
-- criado fora das migrations do repo. O app usa moradores,
-- condominios, protocolos e profiles (plural) — essas NÃO são tocadas.
-- Verificado em 2026-12-23: nenhuma referência a essas 4 tabelas em
-- lib/ (só os nomes no plural + auditoria_acoes) e nenhuma migration
-- as cria. As políticas de RLS delas estavam quebradas (recursão
-- infinita na policy de "usuario", erro 42P17).
--
-- Sem CASCADE de propósito: se algum objeto depender dessas tabelas,
-- o DROP falha sem apagar nada e o erro mostra o que depende delas.
-- Rodar no SQL Editor do Supabase (projeto App Pacoti).

drop table if exists public.morador;
drop table if exists public.condominio;
drop table if exists public.usuario;
drop table if exists public.encomenda;
