-- Migration 007 — Pacoti (Lote B)
--
-- Auditoria de operações com restrição + exclusões por RPC.
--
-- 1) Tabela public.auditoria_acoes: registra exclusões de condomínio /
--    usuário / protocolo, redefinições de senha e mudanças de papel.
--    ator_id SEM FK: o ator pode ser excluído depois e o registro fica.
--    O app (AuditService) grava aqui de forma best-effort; as RPCs
--    de exclusão (§3–§5) gravam DENTRO da função, então o registro
--    existe mesmo que o app não chame logAction.
-- 2) RPC contagem_condominio: contagens de um condomínio (para a
--    confirmação antes de excluir).
-- 3) RPC delete_condominio: apaga um condomínio inteiro, na ordem de
--    dependência, e registra a exclusão na auditoria.
-- 4) RPC delete_usuario: apaga o perfil (o login exige perfil, então
--    apagar o perfil já desabilita o login; apagar o usuário do
--    Supabase Auth não é possível com anon key).
-- 5) RPC delete_protocolo: apaga um protocolo do próprio condomínio
--    (ou qualquer um, se master) e registra na auditoria.
--
-- Rodar no SQL Editor do Supabase (projeto App Pacoti). Idempotente:
-- pode rodar de novo sem erro. Nada aqui apaga dados existentes —
-- só cria a tabela e as funções.
--
-- Desvios do plano original (verificados no schema real):
-- - profiles.id é TEXT no banco ao vivo (não uuid): contas antigas
--   (era Firebase) têm id texto. Por isso as checagens de papel usam
--   `id = auth.uid()::text`, como nas migrations 004 e 005, e o
--   parâmetro de delete_usuario é text (não uuid) — igual ao
--   reset_user_password (004). O cast para uuid quebraria antes da
--   função executar para ids antigos.
-- - configuracoes NÃO entra na ordem de exclusão do condomínio: a
--   tabela é global, sem condominio_id (005 §8 / A3). Apagá-la
--   apagaria a configuração de todos os condomínios.
-- - notificacoes e confirmacoes_entrega NÃO têm condominio_id: são
--   apagadas pelo vínculo com os protocolos do condomínio.
-- - A política de SELECT da auditoria libera também o
--   admin_condominio, mas só para as linhas do próprio condomínio:
--   a tela de Relatórios mostra as operações ao síndico. Porteiro
--   e morador não leem nada.

create extension if not exists pgcrypto;

-- ============================================================
-- 1) Tabela de auditoria
-- ============================================================
create table if not exists public.auditoria_acoes (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  ator_id uuid,
  ator_nome text,
  acao text not null,
  entidade text,
  entidade_id text,
  condominio_id uuid,
  detalhes jsonb
);

create index if not exists idx_auditoria_created_at
  on public.auditoria_acoes (created_at desc);
create index if not exists idx_auditoria_condominio
  on public.auditoria_acoes (condominio_id);
create index if not exists idx_auditoria_acao
  on public.auditoria_acoes (acao);

alter table public.auditoria_acoes enable row level security;

drop policy if exists "auditoria_insert" on public.auditoria_acoes;
create policy "auditoria_insert" on public.auditoria_acoes
  for insert to authenticated
  with check (true);

drop policy if exists "auditoria_select_admin" on public.auditoria_acoes;
create policy "auditoria_select_admin" on public.auditoria_acoes
  for select to authenticated using (
    exists (
      select 1 from public.profiles
      where id = auth.uid()::text and papel = 'admin_master'
    )
    or (
      condominio_id is not null
      and exists (
        select 1 from public.profiles
        where id = auth.uid()::text
          and papel = 'admin_condominio'
          and condominio_id = auditoria_acoes.condominio_id
      )
    )
  );

-- ============================================================
-- 2) Contagens de um condomínio (confirmação antes de excluir)
-- ============================================================
create or replace function public.contagem_condominio(p_condominio_id uuid)
returns jsonb
language plpgsql
security definer
as $$
declare
  v_papel text;
  v_moradores int;
  v_protocolos int;
  v_usuarios int;
  v_notificacoes int;
begin
  select papel into v_papel
    from public.profiles where id = auth.uid()::text;
  if v_papel is distinct from 'admin_master' then
    raise exception 'sem permissao';
  end if;

  select count(*) into v_moradores
    from public.moradores where condominio_id = p_condominio_id;
  select count(*) into v_protocolos
    from public.protocolos where condominio_id = p_condominio_id;
  select count(*) into v_usuarios
    from public.profiles where condominio_id = p_condominio_id;
  select count(*) into v_notificacoes
    from public.notificacoes n
    join public.protocolos p on p.id = n.protocolo_id
   where p.condominio_id = p_condominio_id;

  return jsonb_build_object(
    'moradores', v_moradores,
    'protocolos', v_protocolos,
    'usuarios', v_usuarios,
    'notificacoes', v_notificacoes
  );
end;
$$;

revoke execute on function public.contagem_condominio(uuid) from public;
grant execute on function public.contagem_condominio(uuid) to authenticated;

-- ============================================================
-- 3) Excluir um condomínio inteiro (só admin_master)
--    Ordem de dependência: notificacoes e confirmacoes_entrega
--    (via protocolos) -> protocolos -> moradores_autorizados
--    (via moradores) -> moradores -> profiles -> condominios.
--    configuracoes é global e NÃO é apagada.
-- ============================================================
create or replace function public.delete_condominio(p_condominio_id uuid)
returns jsonb
language plpgsql
security definer
as $$
declare
  v_papel text;
  v_ator_nome text;
  v_condo_nome text;
  v_moradores int;
  v_protocolos int;
  v_usuarios int;
  v_notificacoes int;
begin
  select papel into v_papel
    from public.profiles where id = auth.uid()::text;
  if v_papel is distinct from 'admin_master' then
    raise exception 'sem permissao';
  end if;

  -- Não apagar o próprio condomínio: apagaria o perfil de quem
  -- chama (o master perderia o login). Para remover esse
  -- condomínio, outro master (ou SQL direto) precisa fazê-lo.
  if exists (select 1 from public.profiles
              where id = auth.uid()::text
                and condominio_id = p_condominio_id) then
    raise exception 'nao e possivel excluir o proprio condominio';
  end if;

  select nome into v_condo_nome
    from public.condominios where id = p_condominio_id;
  if v_condo_nome is null then
    raise exception 'condominio nao encontrado';
  end if;

  -- Contagens ANTES de apagar (vão para a auditoria e para o retorno).
  select count(*) into v_moradores
    from public.moradores where condominio_id = p_condominio_id;
  select count(*) into v_protocolos
    from public.protocolos where condominio_id = p_condominio_id;
  select count(*) into v_usuarios
    from public.profiles where condominio_id = p_condominio_id;
  select count(*) into v_notificacoes
    from public.notificacoes n
    join public.protocolos p on p.id = n.protocolo_id
   where p.condominio_id = p_condominio_id;

  delete from public.notificacoes n
   using public.protocolos p
   where n.protocolo_id = p.id
     and p.condominio_id = p_condominio_id;
  delete from public.confirmacoes_entrega c
   using public.protocolos p
   where c.protocolo_id = p.id
     and p.condominio_id = p_condominio_id;
  delete from public.protocolos
   where condominio_id = p_condominio_id;
  delete from public.moradores_autorizados ma
   using public.moradores m
   where ma.morador_id = m.id
     and m.condominio_id = p_condominio_id;
  delete from public.moradores
   where condominio_id = p_condominio_id;
  -- Os usuários do Auth continuam existindo, mas sem perfil o login
  -- não entra no app (o login exige perfil com condomínio/papel).
  delete from public.profiles
   where condominio_id = p_condominio_id;
  delete from public.condominios
   where id = p_condominio_id;

  select trim(nome || ' ' || sobrenome) into v_ator_nome
    from public.profiles where id = auth.uid()::text;

  insert into public.auditoria_acoes
    (ator_id, ator_nome, acao, entidade, entidade_id, condominio_id, detalhes)
  values (
    auth.uid(), v_ator_nome, 'excluir_condominio', 'condominio',
    p_condominio_id::text, p_condominio_id,
    jsonb_build_object(
      'nome', v_condo_nome,
      'moradores', v_moradores,
      'protocolos', v_protocolos,
      'usuarios', v_usuarios,
      'notificacoes', v_notificacoes
    )
  );

  return jsonb_build_object(
    'moradores', v_moradores,
    'protocolos', v_protocolos,
    'usuarios', v_usuarios,
    'notificacoes', v_notificacoes
  );
end;
$$;

revoke execute on function public.delete_condominio(uuid) from public;
grant execute on function public.delete_condominio(uuid) to authenticated;

-- ============================================================
-- 4) Excluir um usuário / perfil (só admin_master)
--    Parâmetro text (não uuid): ver o cabeçalho — ids antigos
--    (era Firebase) não são uuid e o cast quebraria a chamada.
--    Bloqueia a exclusão de outro admin_master.
-- ============================================================
create or replace function public.delete_usuario(p_user_id text)
returns jsonb
language plpgsql
security definer
as $$
declare
  v_papel text;
  v_ator_nome text;
  v_alvo_papel text;
  v_alvo_condo uuid;
  v_alvo_nome text;
begin
  select papel into v_papel
    from public.profiles where id = auth.uid()::text;
  if v_papel is distinct from 'admin_master' then
    raise exception 'sem permissao';
  end if;

  select papel, condominio_id, trim(nome || ' ' || sobrenome)
    into v_alvo_papel, v_alvo_condo, v_alvo_nome
    from public.profiles where id = p_user_id;
  if v_alvo_papel is null then
    raise exception 'usuario nao encontrado';
  end if;
  if v_alvo_papel = 'admin_master' then
    raise exception 'nao e possivel excluir um admin_master';
  end if;

  delete from public.profiles where id = p_user_id;

  select trim(nome || ' ' || sobrenome) into v_ator_nome
    from public.profiles where id = auth.uid()::text;

  insert into public.auditoria_acoes
    (ator_id, ator_nome, acao, entidade, entidade_id, condominio_id, detalhes)
  values (
    auth.uid(), v_ator_nome, 'excluir_usuario', 'usuario',
    p_user_id, v_alvo_condo,
    jsonb_build_object('nome', v_alvo_nome, 'papel', v_alvo_papel)
  );

  return jsonb_build_object('ok', true);
end;
$$;

revoke execute on function public.delete_usuario(text) from public;
grant execute on function public.delete_usuario(text) to authenticated;

-- ============================================================
-- 5) Excluir um protocolo (master, ou usuário do mesmo condomínio)
--    Existe para o caso de não haver política DELETE client-side
--    para protocolos; pode ficar sem uso.
-- ============================================================
create or replace function public.delete_protocolo(p_protocolo_id uuid)
returns jsonb
language plpgsql
security definer
as $$
declare
  v_papel text;
  v_caller_condo uuid;
  v_ator_nome text;
  v_proto_condo uuid;
  v_proto_codigo text;
  v_found boolean;
begin
  select papel, condominio_id into v_papel, v_caller_condo
    from public.profiles where id = auth.uid()::text;
  if v_papel is null then
    raise exception 'sem permissao';
  end if;

  select exists (select 1 from public.protocolos where id = p_protocolo_id)
    into v_found;
  if not v_found then
    raise exception 'protocolo nao encontrado';
  end if;

  select condominio_id, codigo_encomenda
    into v_proto_condo, v_proto_codigo
    from public.protocolos where id = p_protocolo_id;

  -- Protocolo antigo sem condomínio: só o master apaga.
  if v_papel <> 'admin_master'
     and (v_proto_condo is null
          or v_caller_condo is distinct from v_proto_condo) then
    raise exception 'sem permissao';
  end if;

  delete from public.notificacoes where protocolo_id = p_protocolo_id;
  delete from public.confirmacoes_entrega where protocolo_id = p_protocolo_id;
  delete from public.protocolos where id = p_protocolo_id;

  select trim(nome || ' ' || sobrenome) into v_ator_nome
    from public.profiles where id = auth.uid()::text;

  insert into public.auditoria_acoes
    (ator_id, ator_nome, acao, entidade, entidade_id, condominio_id, detalhes)
  values (
    auth.uid(), v_ator_nome, 'excluir_protocolo', 'protocolo',
    p_protocolo_id::text, v_proto_condo,
    jsonb_build_object('codigo_encomenda', v_proto_codigo)
  );

  return jsonb_build_object('ok', true);
end;
$$;

revoke execute on function public.delete_protocolo(uuid) from public;
grant execute on function public.delete_protocolo(uuid) to authenticated;
