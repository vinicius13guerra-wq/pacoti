-- ============================================================
-- 024 — "não avisadas" passa a contar só pendentes (item 7, 1.0.35+36)
--
-- A chave 'nao_avisadas' de contagem_resumo_condominio contava
-- todo protocolo com last_notified_at IS NULL — incluindo entregues
-- e canceladas nunca avisadas, que não têm o que fazer (o botão
-- Notificar só existe para pendentes) e ficavam presas no filtro
-- "Não avisadas" do Rastreio para sempre.
--
-- Agora 'nao_avisadas' = status = 'recebido' AND
-- last_notified_at IS NULL — o mesmo valor da chave
-- 'pendentes_nao_avisadas', que já existia. As chaves cruzadas
-- ('entregues_nao_avisadas', 'entregues_avisadas',
-- 'pendentes_avisadas') NÃO mudam: o cruzamento Entregues +
-- Não avisadas continua disponível no app.
--
-- A 009 NÃO foi editada (já rodada): CREATE OR REPLACE aqui, com a
-- MESMA assinatura (p_condominio_id uuid) e o MESMO tipo de retorno
-- (jsonb) — CREATE OR REPLACE não pode mudar o tipo de retorno.
-- Mesmas chaves, mesmos grants, mesmo WHERE de tenant.
-- ============================================================

create or replace function public.contagem_resumo_condominio(p_condominio_id uuid)
returns jsonb language sql stable security definer as $$
  select jsonb_build_object(
    'total', count(*),
    'pendentes', count(*) filter (where status = 'recebido'),
    'entregues', count(*) filter (where status = 'entregue'),
    'avisadas', count(*) filter (where last_notified_at is not null),
    'nao_avisadas', count(*) filter (where status = 'recebido' and last_notified_at is null),
    'pendentes_avisadas', count(*) filter (where status = 'recebido' and last_notified_at is not null),
    'pendentes_nao_avisadas', count(*) filter (where status = 'recebido' and last_notified_at is null),
    'entregues_avisadas', count(*) filter (where status = 'entregue' and last_notified_at is not null),
    'entregues_nao_avisadas', count(*) filter (where status = 'entregue' and last_notified_at is null),
    'moradores', (select count(*) from public.moradores m
                   where m.condominio_id = p_condominio_id
                     and (m.condominio_id = public.current_condominio_id()
                          or public.is_master()))
  )
  from public.protocolos
  where condominio_id = p_condominio_id
    and (condominio_id = public.current_condominio_id()
         or public.is_master());
$$;

revoke execute on function public.contagem_resumo_condominio(uuid) from public;
grant execute on function public.contagem_resumo_condominio(uuid) to authenticated;
