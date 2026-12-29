-- ============================================================
-- 025 — confirmar / contestar pelo morador (item 3, 1.0.35+36)
-- ============================================================
-- A confirmação/contestação sai da folha do porteiro (os botões
-- "Morador confirmou" / "Contestar" saem do app) e passa a ser ação
-- do morador na página dele (pacoti.app/m/<link_token>), via as duas
-- RPCs abaixo, autenticadas pelo link_token — mesmo padrão da
-- get_morador_packages (006): SECURITY DEFINER, token como
-- credencial, GRANT para anon e authenticated.
--
-- Divergência live-vs-repo (mesmo caso de last_notified_at na 017):
-- as colunas confirmacao_pendente / contestada_em /
-- contestacao_motivo existem no banco live mas nenhuma migration do
-- repo as criava (001 não as tem; a 20251217 só criou
-- confirmacoes_entrega). O ADD COLUMN IF NOT EXISTS documenta-as no
-- repo para bancos novos e é no-op no live. Tipos conferidos contra
-- o uso no app: delivery_service.dart grava confirmacao_pendente
-- boolean, contestada_em como ISO UTC em timestamptz e
-- contestacao_motivo text; Package.fromJson lê os três.
--
-- Não existe canal de push para "avisar o síndico/admin"
-- proativamente — a superfície da contestação é o selo "Contestada"
-- no card do app + o filtro de contestadas (outro agente).
-- ============================================================

alter table public.protocolos
  add column if not exists confirmacao_pendente boolean not null default false,
  add column if not exists contestada_em timestamptz,
  add column if not exists contestacao_motivo text;

-- get_morador_packages passa a devolver também o estado de
-- confirmação/contestação, para a página do morador mostrar os
-- botões só enquanto pendente (e o estado depois). CREATE OR REPLACE
-- preserva o GRANT da 006; o corpo é idêntico ao da 006, só com os
-- três campos a mais no jsonb de cada encomenda.
create or replace function public.get_morador_packages(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_morador record;
  v_condominio text;
  v_pkgs jsonb;
begin
  select m.id, m.nome, m.sobrenome, m.bloco, m.apartamento, m.condominio_id
    into v_morador
    from public.moradores m
   where m.link_token::text = p_token;

  if v_morador.id is null then
    return jsonb_build_object('ok', false, 'error', 'link_invalido');
  end if;

  select c.nome into v_condominio
    from public.condominios c
   where c.id = v_morador.condominio_id;

  select coalesce(
    jsonb_agg(jsonb_build_object(
      'id', p.id,
      'codigo_encomenda', p.codigo_encomenda,
      'tipo_entrega', coalesce(t.nome, p.tipo_entrega_outro, 'Encomenda'),
      'status', p.status,
      'data_recebimento', p.data_recebimento,
      'data_entrega', p.data_entrega,
      'codigo_retirada', p.codigo_retirada,
      'foto_url', p.foto_url,
      'confirmacao_pendente', p.confirmacao_pendente,
      'contestada_em', p.contestada_em,
      'contestacao_motivo', p.contestacao_motivo
    ) order by p.data_recebimento desc),
    '[]'::jsonb
  )
  into v_pkgs
  from public.protocolos p
  left join public.tipos_entrega t on t.id = p.tipo_entrega_id
  where p.morador_id = v_morador.id;

  return jsonb_build_object(
    'ok', true,
    'morador', jsonb_build_object(
      'nome', v_morador.nome,
      'sobrenome', v_morador.sobrenome,
      'bloco', v_morador.bloco,
      'apartamento', v_morador.apartamento
    ),
    'condominio', v_condominio,
    'encomendas', v_pkgs
  );
end;
$$;

grant execute on function public.get_morador_packages(text) to anon, authenticated;

-- Morador confirma que recebeu: só vale para encomenda ENTREGUE
-- daquele morador (o link_token prova quem ele é). Limpa também
-- contestacao_motivo, para não ficar motivo órfão com
-- contestada_em NULL (o motivo só existe enquanto há contestação).
create or replace function public.confirmar_recebimento(p_token text, p_protocolo_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_morador_id uuid;
begin
  select m.id into v_morador_id
    from public.moradores m
   where m.link_token::text = p_token;

  if v_morador_id is null then
    return jsonb_build_object('ok', false, 'error', 'link_invalido');
  end if;

  update public.protocolos p
     set confirmacao_pendente = false,
         contestada_em = null,
         contestacao_motivo = null
   where p.id = p_protocolo_id
     and p.morador_id = v_morador_id
     and p.status = 'entregue';

  if not found then
    return jsonb_build_object('ok', false, 'error', 'protocolo_nao_encontrado');
  end if;

  return jsonb_build_object('ok', true);
end;
$$;

grant execute on function public.confirmar_recebimento(text, uuid) to anon, authenticated;

-- Morador informa que NÃO recebeu: mesma validação; grava a
-- contestação com now() (UTC, timestamptz) e o motivo informado.
-- Motivo em branco vira NULL (a página exige motivo, mas a RPC não
-- depende disso para não quebrar chamadas diretas).
create or replace function public.contestar_entrega(p_token text, p_protocolo_id uuid, p_motivo text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_morador_id uuid;
begin
  select m.id into v_morador_id
    from public.moradores m
   where m.link_token::text = p_token;

  if v_morador_id is null then
    return jsonb_build_object('ok', false, 'error', 'link_invalido');
  end if;

  update public.protocolos p
     set confirmacao_pendente = false,
         contestada_em = now(),
         contestacao_motivo = nullif(btrim(coalesce(p_motivo, '')), '')
   where p.id = p_protocolo_id
     and p.morador_id = v_morador_id
     and p.status = 'entregue';

  if not found then
    return jsonb_build_object('ok', false, 'error', 'protocolo_nao_encontrado');
  end if;

  return jsonb_build_object('ok', true);
end;
$$;

grant execute on function public.contestar_entrega(text, uuid, text) to anon, authenticated;

-- ============================================================
-- Verificação (rodar junto, no SQL Editor — só leitura):
-- ============================================================
-- 1. As três colunas existem em protocolos, com os tipos certos:
select column_name, data_type, is_nullable, column_default
  from information_schema.columns
 where table_schema = 'public'
   and table_name = 'protocolos'
   and column_name in ('confirmacao_pendente', 'contestada_em', 'contestacao_motivo')
 order by column_name;

-- 2. As três funções existem com as assinaturas certas:
select p.proname as funcao,
       pg_get_function_identity_arguments(p.oid) as argumentos
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname in ('get_morador_packages', 'confirmar_recebimento', 'contestar_entrega')
 order by p.proname;
