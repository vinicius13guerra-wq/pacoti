-- ============================================================
-- 014 — Corrige o erro 42804 ao excluir usuário/condomínio
-- (item 10 do lote 1.0.30+31; foto do erro enviada 26/12 ~20:50)
--
-- Causa: a 009 redefiniu delete_usuario e delete_condominio com o
-- INSERT na auditoria usando auth.uid()::text no campo ator_id.
-- ator_id é uuid; o Postgres recusa texto ali (erro 42804:
-- 'column "ator_id" is of type uuid but expression is of type text')
-- e a função inteira volta atrás — o porteiro NÃO era excluído e o
-- diálogo mostrava o erro. A 007 usava auth.uid() (certo); a 009
-- quebrou. O mesmo bug estava na 010 (delete_protocolo) e na 013
-- (delete_protocolo e delete_morador) — a 013 já foi corrigida.
--
-- Este arquivo redefine as duas funções da 009 com auth.uid()
-- (uuid, sem o ::text) no INSERT. Todo o resto é idêntico à 009.
-- Os outros auth.uid()::text (comparações `where id = ...`) estão
-- certos e foram mantidos: profiles.id é text.
--
-- Idempotente: pode rodar de novo sem erro.
-- Ordem: rodar a 012, a 013 (versão corrigida) e depois esta 014.
-- Rodar no SQL Editor do Supabase (projeto App Pacoti).
-- ============================================================

create or replace function public.delete_usuario(p_user_id text)
returns void language plpgsql security definer as $$
declare
  v_papel text;
  v_nome text;
  v_condo uuid;
begin
  if auth.uid() is null then
    raise exception 'sem permissao';
  end if;

  select papel, trim(nome || ' ' || coalesce(sobrenome, '')), condominio_id
    into v_papel, v_nome, v_condo
    from public.profiles where id = p_user_id;
  if v_papel is null then
    raise exception 'usuario nao encontrado';
  end if;
  if v_papel = 'admin_master' then
    raise exception 'o master nao pode ser excluido';
  end if;
  if not (public.is_master()
          or (public.is_condo_admin()
              and v_condo = public.current_condominio_id())) then
    raise exception 'sem permissao';
  end if;

  -- S1: bloqueia o Auth uid (só quando o id é um uuid válido —
  -- contas antigas, da era Firebase, não existem no Auth).
  if p_user_id ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
    insert into public.usuarios_bloqueados (auth_uid, motivo, bloqueado_por)
    values (p_user_id::uuid, 'usuario excluido', auth.uid())
    on conflict (auth_uid) do nothing;
  end if;

  delete from public.profiles where id = p_user_id;

  insert into public.auditoria_acoes
    (ator_id, ator_nome, acao, entidade, entidade_id, condominio_id, detalhes)
  values (
    auth.uid(),
    (select trim(nome || ' ' || coalesce(sobrenome, '')) from public.profiles where id = auth.uid()::text),
    'excluir_usuario', 'usuario', p_user_id, v_condo,
    jsonb_build_object('nome', v_nome, 'papel', v_papel)
  );
end;
$$;

revoke execute on function public.delete_usuario(text) from public;
grant execute on function public.delete_usuario(text) to authenticated;

create or replace function public.delete_condominio(p_condominio_id uuid)
returns void language plpgsql security definer as $$
declare
  v_nome text;
begin
  if auth.uid() is null or not public.is_master() then
    raise exception 'sem permissao';
  end if;

  select nome into v_nome
    from public.condominios where id = p_condominio_id;
  if v_nome is null then
    raise exception 'condominio nao encontrado';
  end if;
  if p_condominio_id = public.current_condominio_id() then
    raise exception 'nao e possivel excluir o proprio condominio';
  end if;

  -- S1: bloqueia os Auth uids do condomínio (só ids uuid válidos).
  insert into public.usuarios_bloqueados (auth_uid, motivo, bloqueado_por)
  select id::uuid, 'condominio excluido', auth.uid()
    from public.profiles
   where condominio_id = p_condominio_id
     and id ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
  on conflict (auth_uid) do nothing;

  -- Apaga dados do condomínio (configuracoes é global e fica).
  delete from public.confirmacoes_entrega
   where protocolo_id in (select id from public.protocolos where condominio_id = p_condominio_id);
  delete from public.notificacoes
   where protocolo_id in (select id from public.protocolos where condominio_id = p_condominio_id);
  delete from public.protocolos where condominio_id = p_condominio_id;
  delete from public.moradores_autorizados
   where morador_id in (select id from public.moradores where condominio_id = p_condominio_id);
  delete from public.moradores where condominio_id = p_condominio_id;
  delete from public.profiles where condominio_id = p_condominio_id;
  delete from public.auditoria_acoes where condominio_id = p_condominio_id;
  delete from public.condominios where id = p_condominio_id;

  insert into public.auditoria_acoes
    (ator_id, ator_nome, acao, entidade, entidade_id, condominio_id, detalhes)
  values (
    auth.uid(),
    (select trim(nome || ' ' || coalesce(sobrenome, '')) from public.profiles where id = auth.uid()::text),
    'excluir_condominio', 'condominio', p_condominio_id::text, null,
    jsonb_build_object('nome', v_nome)
  );
end;
$$;

revoke execute on function public.delete_condominio(uuid) from public;
grant execute on function public.delete_condominio(uuid) to authenticated;
