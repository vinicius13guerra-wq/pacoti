-- ============================================================
-- 009 — Bloqueio de usuário excluído (S1) + contagens (P1/R3)
-- App: Pacoti 1.0.22+23 (top 10 da revisão geral de 23/12/2026)
--
-- S1: excluir um usuário apagava só o perfil; a conta Auth
--     continuava viva e o login recriava o perfil em branco.
--     Agora delete_usuario / delete_condominio (007, recriadas
--     aqui) gravam o uid em usuarios_bloqueados, e o app checa
--     essa tabela no login/splash (getCurrentUserProfile e
--     AuthService.signInWithCode) e barra a entrada.
-- P1: RPCs de contagem para a Home, o Rastreio e Moradores não
--     baixarem o condomínio inteiro só para contar.
-- ============================================================

-- ------------------------------------------------------------
-- 1) Tabela de bloqueio
-- ------------------------------------------------------------
create table if not exists public.usuarios_bloqueados (
  auth_uid uuid primary key,
  bloqueado_em timestamptz not null default now(),
  motivo text,
  bloqueado_por uuid
);

alter table public.usuarios_bloqueados enable row level security;

-- Leitura: o próprio usuário (o app checa o bloqueio no login) e
-- o master. Nenhum INSERT/UPDATE/DELETE pela API: só as RPCs
-- SECURITY DEFINER abaixo gravam aqui.
drop policy if exists "usuarios_bloqueados_select" on public.usuarios_bloqueados;
create policy "usuarios_bloqueados_select" on public.usuarios_bloqueados
  for select to authenticated
  using (auth_uid = auth.uid() or public.is_master());

-- ------------------------------------------------------------
-- 2) delete_usuario (007 §4) — agora bloqueia o Auth uid
-- ------------------------------------------------------------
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
    auth.uid()::text,
    (select trim(nome || ' ' || coalesce(sobrenome, '')) from public.profiles where id = auth.uid()::text),
    'excluir_usuario', 'usuario', p_user_id, v_condo,
    jsonb_build_object('nome', v_nome, 'papel', v_papel)
  );
end;
$$;

revoke execute on function public.delete_usuario(text) from public;
grant execute on function public.delete_usuario(text) to authenticated;

-- ------------------------------------------------------------
-- 3) delete_condominio (007 §3) — bloqueia todos os uids
-- ------------------------------------------------------------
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
    auth.uid()::text,
    (select trim(nome || ' ' || coalesce(sobrenome, '')) from public.profiles where id = auth.uid()::text),
    'excluir_condominio', 'condominio', p_condominio_id::text, null,
    jsonb_build_object('nome', v_nome)
  );
end;
$$;

revoke execute on function public.delete_condominio(uuid) from public;
grant execute on function public.delete_condominio(uuid) to authenticated;

-- ------------------------------------------------------------
-- 4) Contagem resumo do condomínio (P1 — Home + Rastreio)
--    Matriz 3x3 (status x aviso) + total de moradores.
-- ------------------------------------------------------------
create or replace function public.contagem_resumo_condominio(p_condominio_id uuid)
returns jsonb language sql stable security definer as $$
  select jsonb_build_object(
    'total', count(*),
    'pendentes', count(*) filter (where status = 'recebido'),
    'entregues', count(*) filter (where status = 'entregue'),
    'avisadas', count(*) filter (where last_notified_at is not null),
    'nao_avisadas', count(*) filter (where last_notified_at is null),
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

-- ------------------------------------------------------------
-- 5) Contagem por morador (P1 — Moradores; R3 — pré-checagem)
-- ------------------------------------------------------------
create or replace function public.contagem_por_morador(p_condominio_id uuid)
returns table(morador_id uuid, total bigint, pendentes bigint)
language sql stable security definer as $$
  select p.morador_id,
         count(*),
         count(*) filter (where p.status = 'recebido')
    from public.protocolos p
   where p.condominio_id = p_condominio_id
     and (p.condominio_id = public.current_condominio_id()
          or public.is_master())
   group by p.morador_id;
$$;

revoke execute on function public.contagem_por_morador(uuid) from public;
grant execute on function public.contagem_por_morador(uuid) to authenticated;
