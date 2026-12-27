-- ============================================================
-- 015 — delete_protocolo só para admin (item 7, 1.0.31+32)
-- App: Pacoti 1.0.31+32
--
-- Redefine delete_protocolo (cópia fiel da 013) mudando SÓ a
-- regra de permissão: só admin_master e admin_condominio podem
-- excluir. O porteiro perdia o botão na UI (outro item), mas a
-- trava real passa a ser esta: porteiro e morador recebem
-- 'sem permissao' mesmo chamando a RPC direto.
--
-- Regras que ficam, como na 013:
--   - protocolo sem condominio_id (registro antigo): só o master;
--   - com condomínio: só admin do MESMO condomínio (ou master);
--   - apaga confirmações + notificações, registra na auditoria.
--
-- Casts conferidos (lição do bug 42804):
--   - auditoria_acoes.ator_id é uuid (007) -> auth.uid() NU,
--     sem ::text (foi o que derrubava a função na 009/010);
--   - profiles.id é text -> `where id = auth.uid()::text` fica;
--   - auditoria_acoes.entidade_id é text -> p_protocolo_id::text.
-- Varredura: nenhum outro auth.uid()::text nesta migration cai
-- em coluna uuid.
--
-- Idempotente: pode rodar de novo sem erro. O app continua
-- funcionando antes da 015 rodar (a 013 segue valendo até lá).
-- Rodar no SQL Editor do Supabase (projeto App Pacoti),
-- DEPOIS da 014.
-- ============================================================

create or replace function public.delete_protocolo(p_protocolo_id uuid)
returns void language plpgsql security definer as $$
declare
  v_papel text;
  v_condo uuid;
  v_desc text;
  v_found boolean;
begin
  if auth.uid() is null then
    raise exception 'sem permissao';
  end if;

  select papel into v_papel
    from public.profiles where id = auth.uid()::text;
  if v_papel is null then
    raise exception 'sem permissao';
  end if;
  -- Item 7 (1.0.31+32): só admin exclui encomenda. Antes (013)
  -- qualquer papel menos morador podia; agora porteiro também
  -- recebe 'sem permissao'.
  if v_papel not in ('admin_master', 'admin_condominio') then
    raise exception 'sem permissao';
  end if;

  select exists (select 1 from public.protocolos where id = p_protocolo_id)
    into v_found;
  if not v_found then
    raise exception 'protocolo nao encontrado';
  end if;

  select trim(coalesce(destinatario, '') || ' ' || coalesce(codigo_encomenda, '')),
         condominio_id
    into v_desc, v_condo
    from public.protocolos where id = p_protocolo_id;

  -- Protocolo antigo sem condomínio: só o master apaga.
  if v_condo is null then
    if not public.is_master() then
      raise exception 'sem permissao';
    end if;
  elsif not (v_condo = public.current_condominio_id()
             or public.is_master()) then
    raise exception 'sem permissao';
  end if;

  delete from public.confirmacoes_entrega where protocolo_id = p_protocolo_id;
  delete from public.notificacoes where protocolo_id = p_protocolo_id;
  delete from public.protocolos where id = p_protocolo_id;

  insert into public.auditoria_acoes
    (ator_id, ator_nome, acao, entidade, entidade_id, condominio_id, detalhes)
  values (
    auth.uid(),
    (select trim(nome || ' ' || coalesce(sobrenome, '')) from public.profiles where id = auth.uid()::text),
    'excluir_protocolo', 'protocolo', p_protocolo_id::text, v_condo,
    jsonb_build_object('descricao', v_desc)
  );
end;
$$;

revoke execute on function public.delete_protocolo(uuid) from public;
grant execute on function public.delete_protocolo(uuid) to authenticated;
