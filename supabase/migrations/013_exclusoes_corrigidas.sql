-- ============================================================
-- 013 — Exclusões corrigidas (itens 7 e 8, 1.0.30+31)
-- App: Pacoti 1.0.30+31
--
-- 1) delete_protocolo corrigido (item 7): a versão da 010
--    levantava 'protocolo nao encontrado' quando o protocolo não
--    tinha condominio_id (registros antigos) ANTES de checar o
--    master — então nem o master conseguia excluir esses
--    protocolos. Nova ordem: existe? -> quem pode? -> apaga.
--    Protocolo antigo sem condomínio: só o master apaga (como na
--    007). Do mesmo condomínio: qualquer papel menos morador.
--
-- 2) Excluir morador com histórico preservado (item 8): nova
--    regra — só barra quando há encomenda PENDENTE; as entregues
--    ficam no histórico, sem o morador vinculado. Para isso,
--    morador_id deixa de ser NOT NULL em protocolos, notificacoes
--    e confirmacoes_entrega (a FK continua valendo).
--    A RPC delete_morador faz a checagem + a desvinculação +
--    a exclusão, e registra na auditoria.
--
-- Idempotente: pode rodar de novo sem erro. Nada aqui apaga dados
-- existentes — só afrouxa o NOT NULL e (re)cria as funções.
--
-- CORREÇÃO 26/12 ~20:55 (bug 42804): o INSERT na auditoria usava
-- auth.uid()::text no campo ator_id (uuid) — o Postgres recusava
-- ('column ator_id is of type uuid but expression is of type text')
-- e a função inteira voltava atrás. Agora é auth.uid() (uuid).
-- O mesmo bug existia na 009/010 e foi corrigido na 014.
-- Rodar no SQL Editor do Supabase (projeto App Pacoti).
-- ============================================================

-- ------------------------------------------------------------
-- 1) delete_protocolo (007 §5, reescrito na 010) — corrigido
-- ------------------------------------------------------------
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
  if v_papel = 'morador' then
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

-- ------------------------------------------------------------
-- 2) Excluir morador (item 8)
-- ------------------------------------------------------------
alter table public.protocolos
  alter column morador_id drop not null;
alter table public.notificacoes
  alter column morador_id drop not null;
alter table public.confirmacoes_entrega
  alter column morador_id drop not null;

create or replace function public.delete_morador(p_morador_id uuid)
returns void language plpgsql security definer as $$
declare
  v_condo uuid;
  v_nome text;
  v_pendentes int;
begin
  if auth.uid() is null then
    raise exception 'sem permissao';
  end if;

  select condominio_id, trim(nome || ' ' || coalesce(sobrenome, ''))
    into v_condo, v_nome
    from public.moradores where id = p_morador_id;
  -- nome é NOT NULL: null aqui significa "morador não existe".
  if v_nome is null then
    raise exception 'morador nao encontrado';
  end if;

  -- Só admin do condomínio (ou master) exclui morador.
  if not (public.is_master()
          or (v_condo is not null
              and v_condo = public.current_condominio_id()
              and public.is_admin())) then
    raise exception 'sem permissao';
  end if;

  -- Nova regra: encomenda pendente barra; entregue não.
  select count(*) into v_pendentes
    from public.protocolos
   where morador_id = p_morador_id
     and status = 'recebido';
  if v_pendentes > 0 then
    raise exception 'morador tem % encomenda(s) pendente(s)', v_pendentes;
  end if;

  -- O histórico das entregues fica, sem o morador vinculado.
  update public.protocolos
     set morador_id = null
   where morador_id = p_morador_id;
  update public.notificacoes
     set morador_id = null
   where morador_id = p_morador_id;
  update public.confirmacoes_entrega
     set morador_id = null
   where morador_id = p_morador_id;
  -- Pessoas autorizadas são do morador: vão junto com ele.
  -- (A tabela foi criada fora das migrations; checa antes.)
  if to_regclass('public.moradores_autorizados') is not null then
    delete from public.moradores_autorizados
     where morador_id = p_morador_id;
  end if;

  delete from public.moradores where id = p_morador_id;

  insert into public.auditoria_acoes
    (ator_id, ator_nome, acao, entidade, entidade_id, condominio_id, detalhes)
  values (
    auth.uid(),
    (select trim(nome || ' ' || coalesce(sobrenome, '')) from public.profiles where id = auth.uid()::text),
    'excluir_morador', 'morador', p_morador_id::text, v_condo,
    jsonb_build_object('nome', v_nome)
  );
end;
$$;

revoke execute on function public.delete_morador(uuid) from public;
grant execute on function public.delete_morador(uuid) to authenticated;
