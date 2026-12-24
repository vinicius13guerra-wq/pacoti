-- ============================================================
-- 010 — RLS por operação (S2)
-- App: Pacoti 1.0.22+23 (top 10 da revisão geral de 23/12/2026)
--
-- As políticas FOR ALL da 005 deixavam qualquer usuário do
-- condomínio apagar/editar tudo pela API direta. Agora cada
-- operação tem sua política:
--   - moradores: SELECT/INSERT para todos do condomínio (o
--     porteiro cadastra moradores); UPDATE e DELETE só admin
--     (master ou síndico do próprio condomínio).
--   - notificacoes: SELECT/INSERT para todos do condomínio (o
--     porteiro registra os avisos); UPDATE e DELETE só admin.
--   - protocolos: SELECT/INSERT/UPDATE para todos do condomínio;
--     DELETE direto só admin — o porteiro continua excluindo
--     protocolos no Rastreio, mas pela RPC delete_protocolo (007),
--     que apaga notificações + confirmações e registra na
--     auditoria. delete_protocolo passa a barrar o papel morador.
-- moradores_autorizados e confirmacoes_entrega não mudam (o
-- porteiro precisa inserir/remover autorizados e confirmar
-- entregas; não há exclusão direta dessas tabelas no app).
-- ============================================================

-- ------------------------------------------------------------
-- 1) Helper: admin (master ou síndico)
-- ------------------------------------------------------------
create or replace function public.is_admin()
returns boolean language sql stable security definer as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid()::text
      and papel in ('admin_master', 'admin_condominio')
  );
$$;

-- ------------------------------------------------------------
-- 2) moradores — derruba o FOR ALL e recria por operação
-- ------------------------------------------------------------
drop policy if exists "moradores_tenant" on public.moradores;

create policy "moradores_select" on public.moradores
  for select to authenticated
  using (condominio_id = public.current_condominio_id()
         or public.is_master());

create policy "moradores_insert" on public.moradores
  for insert to authenticated
  with check (condominio_id = public.current_condominio_id()
              or public.is_master());

create policy "moradores_update_admin" on public.moradores
  for update to authenticated
  using ((condominio_id = public.current_condominio_id()
          and public.is_admin())
         or public.is_master())
  with check ((condominio_id = public.current_condominio_id()
               and public.is_admin())
              or public.is_master());

create policy "moradores_delete_admin" on public.moradores
  for delete to authenticated
  using ((condominio_id = public.current_condominio_id()
          and public.is_admin())
         or public.is_master());

-- ------------------------------------------------------------
-- 3) notificacoes — derruba o FOR ALL e recria por operação
-- ------------------------------------------------------------
drop policy if exists "notificacoes_tenant" on public.notificacoes;

create policy "notificacoes_select" on public.notificacoes
  for select to authenticated
  using (exists (
    select 1 from public.protocolos p
    where p.id = notificacoes.protocolo_id
      and (p.condominio_id = public.current_condominio_id()
           or public.is_master())
  ));

create policy "notificacoes_insert" on public.notificacoes
  for insert to authenticated
  with check (exists (
    select 1 from public.protocolos p
    where p.id = notificacoes.protocolo_id
      and (p.condominio_id = public.current_condominio_id()
           or public.is_master())
  ));

create policy "notificacoes_update_admin" on public.notificacoes
  for update to authenticated
  using (exists (
    select 1 from public.protocolos p
    where p.id = notificacoes.protocolo_id
      and ((p.condominio_id = public.current_condominio_id()
            and public.is_admin())
           or public.is_master())
  ))
  with check (exists (
    select 1 from public.protocolos p
    where p.id = notificacoes.protocolo_id
      and ((p.condominio_id = public.current_condominio_id()
            and public.is_admin())
           or public.is_master())
  ));

create policy "notificacoes_delete_admin" on public.notificacoes
  for delete to authenticated
  using (exists (
    select 1 from public.protocolos p
    where p.id = notificacoes.protocolo_id
      and ((p.condominio_id = public.current_condominio_id()
            and public.is_admin())
           or public.is_master())
  ));

-- ------------------------------------------------------------
-- 4) protocolos — derruba o FOR ALL; DELETE direto só admin
--    (o porteiro usa a RPC delete_protocolo, que continua
--    permitida para ele).
-- ------------------------------------------------------------
drop policy if exists "protocolos_tenant" on public.protocolos;

create policy "protocolos_select" on public.protocolos
  for select to authenticated
  using (condominio_id = public.current_condominio_id()
         or public.is_master());

create policy "protocolos_insert" on public.protocolos
  for insert to authenticated
  with check (condominio_id = public.current_condominio_id()
              or public.is_master());

create policy "protocolos_update" on public.protocolos
  for update to authenticated
  using (condominio_id = public.current_condominio_id()
         or public.is_master())
  with check (condominio_id = public.current_condominio_id()
              or public.is_master());

create policy "protocolos_delete_admin" on public.protocolos
  for delete to authenticated
  using ((condominio_id = public.current_condominio_id()
          and public.is_admin())
         or public.is_master());

-- ------------------------------------------------------------
-- 5) delete_protocolo (007 §5) — morador não exclui
-- ------------------------------------------------------------
create or replace function public.delete_protocolo(p_protocolo_id uuid)
returns void language plpgsql security definer as $$
declare
  v_papel text;
  v_condo uuid;
  v_desc text;
begin
  if auth.uid() is null then
    raise exception 'sem permissao';
  end if;

  select papel, condominio_id into v_papel, v_condo
    from public.profiles where id = auth.uid()::text;
  if v_papel is null then
    raise exception 'sem permissao';
  end if;
  if v_papel = 'morador' then
    raise exception 'sem permissao';
  end if;

  select trim(coalesce(destinatario, '') || ' ' || coalesce(codigo_encomenda, '')),
         condominio_id
    into v_desc, v_condo
    from public.protocolos where id = p_protocolo_id;
  if v_condo is null then
    raise exception 'protocolo nao encontrado';
  end if;
  if not (v_condo = public.current_condominio_id()
          or public.is_master()) then
    raise exception 'sem permissao';
  end if;

  delete from public.confirmacoes_entrega where protocolo_id = p_protocolo_id;
  delete from public.notificacoes where protocolo_id = p_protocolo_id;
  delete from public.protocolos where id = p_protocolo_id;

  insert into public.auditoria_acoes
    (ator_id, ator_nome, acao, entidade, entidade_id, condominio_id, detalhes)
  values (
    auth.uid()::text,
    (select trim(nome || ' ' || coalesce(sobrenome, '')) from public.profiles where id = auth.uid()::text),
    'excluir_protocolo', 'protocolo', p_protocolo_id::text, v_condo,
    jsonb_build_object('descricao', v_desc)
  );
end;
$$;

revoke execute on function public.delete_protocolo(uuid) from public;
grant execute on function public.delete_protocolo(uuid) to authenticated;
