-- ============================================================
-- 026 — estado de falha do aviso (item 6, 1.0.35+36)
-- ============================================================
-- O modelo Package só tinha last_notified_at — binário
-- avisado/não avisado, sem "tentativa falhou". Com o envio
-- automático (item 5), uma falha seria indistinguível de "ainda
-- não avisado" e o porteiro não saberia que precisa reenviar.
--
-- Decisão (duas colunas em protocolos, em vez de só
-- last_notify_error_at): o card precisa de um teste de 3 vias
-- (nunca tentado / ok / falhou) numa só coluna — e o "quando" da
-- falha já existe em envios_whatsapp (022), então não há por que
-- duplicar o instante aqui.
--   notificacao_status text check ('ok','falhou')
--     null = nunca tentado (valor inicial de todos os registros)
--     'ok' = último aviso confirmado
--     'falhou' = a última tentativa falhou (selo no card)
--   notificacao_erro text — motivo da última falha (para o porteiro
--     e o suporte; limpo quando um aviso confirma).
--
-- Quem escreve: EvolutionNotifier (sucesso 'ok' / falha 'falhou')
-- e ResidentNotifier (sucesso manual limpa a falha). O update é
-- fail-open no app (markNotifyStatus): se esta migration ainda não
-- rodou, a coluna não existe e o update é ignorado — o
-- last_notified_at continua funcionando sozinho.
-- ============================================================

alter table public.protocolos
  add column if not exists notificacao_status text
    check (notificacao_status in ('ok', 'falhou')),
  add column if not exists notificacao_erro text;

-- ============================================================
-- Verificação (rodar junto, no SQL Editor — só leitura):
-- ============================================================
select column_name, data_type, is_nullable, column_default
  from information_schema.columns
 where table_schema = 'public'
   and table_name = 'protocolos'
   and column_name in ('notificacao_status', 'notificacao_erro')
 order by column_name;
