-- Migration 005 — Pacoti 1.0.18+19
-- Correção dos 4 itens Críticos da revisão de segurança (22/12/2026):
--   C1  banco inteiro legível sem login (RLS + políticas por condomínio)
--   A5  políticas não isolavam condomínios (junto com o C1)
--   C2  qualquer usuário se promovia a admin_master (trigger de proteção)
--   C3  PIN de 4 dígitos como SHA-256 sem sal (RPC + bcrypt, PINs zerados)
--   C4  código de retirada legível via API (RPC de validação)
--
-- Rodar no SQL Editor do Supabase (projeto App Pacoti), ANTES de
-- instalar o APK 1.0.18+19: o cadastro depende da função
-- validate_invite_code e o app depende das RPCs check_pin/set_pin/
-- has_pin/check_pickup_code. Idempotente: pode rodar de novo sem erro.
-- Nada aqui apaga dados — só zera pin_hash (os PINs atuais já estão
-- expostos; cada morador cria um PIN novo depois).

create extension if not exists pgcrypto;

-- ============================================================
-- 1) Funções auxiliares (SECURITY DEFINER: leem profiles sem
--    passar pelo RLS — evitam recursão nas políticas).
-- ============================================================
create or replace function public.current_condominio_id()
returns uuid language sql stable security definer as $$
  select condominio_id from public.profiles where id = auth.uid()::text;
$$;

create or replace function public.is_master()
returns boolean language sql stable security definer as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid()::text and papel = 'admin_master'
  );
$$;

create or replace function public.is_condo_admin()
returns boolean language sql stable security definer as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid()::text and papel = 'admin_condominio'
  );
$$;

-- ============================================================
-- 2) Ligar o RLS em tudo (se alguma tabela estiver desligada,
--    este é o C1).
-- ============================================================
alter table public.profiles enable row level security;
alter table public.moradores enable row level security;
alter table public.protocolos enable row level security;
alter table public.notificacoes enable row level security;
alter table public.tipos_entrega enable row level security;
alter table public.condominios enable row level security;
alter table public.configuracoes enable row level security;
alter table public.moradores_autorizados enable row level security;
alter table public.confirmacoes_entrega enable row level security;

-- ============================================================
-- 3) Apagar TODAS as políticas atuais dessas tabelas (o ponto de
--    partida é desconhecido — o banco ao vivo divergiu das
--    migrations do repo).
-- ============================================================
do $$
declare r record;
begin
  for r in select schemaname, tablename, policyname from pg_policies
           where schemaname = 'public'
             and tablename in ('profiles','moradores','protocolos',
               'notificacoes','tipos_entrega','condominios',
               'configuracoes','moradores_autorizados','confirmacoes_entrega')
  loop
    execute format('drop policy if exists %I on %I.%I',
      r.policyname, r.schemaname, r.tablename);
  end loop;
end $$;

-- ============================================================
-- 4) profiles — leitura: a própria linha, master, ou admin do
--    mesmo condomínio. Criação: só a própria linha (o cadastro
--    cria o perfil como o próprio usuário, inclusive no cadastro
--    feito pelo síndico/master). Update: a própria linha ou
--    master. Sem DELETE. A trigger do §9 bloqueia a troca de
--    papel/condomínio/código por não-master.
-- ============================================================
create policy "profiles_select" on public.profiles for select using (
  auth.uid()::text = id
  or public.is_master()
  or (public.is_condo_admin()
      and condominio_id = public.current_condominio_id())
);
create policy "profiles_insert_own" on public.profiles for insert
  with check (auth.uid()::text = id);
create policy "profiles_update" on public.profiles for update using (
  auth.uid()::text = id or public.is_master()
) with check (
  auth.uid()::text = id or public.is_master()
);

-- ============================================================
-- 5) condominios — leitura: só autenticado, e só o próprio
--    condomínio (ou todos, se master). Anônimo NÃO lê: o lookup
--    do código de convite vira a RPC validate_invite_code (§12).
--    Criação/alteração: só master (o INSERT aberto para anon
--    some aqui).
-- ============================================================
create policy "condominios_select" on public.condominios for select using (
  auth.role() = 'authenticated'
  and (public.is_master() or id = public.current_condominio_id())
);
create policy "condominios_insert_master" on public.condominios for insert
  with check (public.is_master());
create policy "condominios_update_master" on public.condominios for update
  using (public.is_master()) with check (public.is_master());

-- ============================================================
-- 6) Tabelas por condomínio — só do próprio condomínio (ou
--    master). Vale para SELECT, INSERT, UPDATE e DELETE.
--    Registros antigos com condominio_id NULL ficam invisíveis
--    para todos exceto o master (hoje não há nenhum — verificado
--    em 22/12/2026).
-- ============================================================
create policy "moradores_tenant" on public.moradores for all using (
  condominio_id = public.current_condominio_id() or public.is_master()
) with check (
  condominio_id = public.current_condominio_id() or public.is_master()
);
create policy "protocolos_tenant" on public.protocolos for all using (
  condominio_id = public.current_condominio_id() or public.is_master()
) with check (
  condominio_id = public.current_condominio_id() or public.is_master()
);
create policy "notificacoes_tenant" on public.notificacoes for all using (
  exists (select 1 from public.protocolos p
          where p.id = notificacoes.protocolo_id
            and (p.condominio_id = public.current_condominio_id()
                 or public.is_master()))
) with check (
  exists (select 1 from public.protocolos p
          where p.id = notificacoes.protocolo_id
            and (p.condominio_id = public.current_condominio_id()
                 or public.is_master()))
);
create policy "moradores_autorizados_tenant" on public.moradores_autorizados for all using (
  exists (select 1 from public.moradores m
          where m.id = moradores_autorizados.morador_id
            and (m.condominio_id = public.current_condominio_id()
                 or public.is_master()))
) with check (
  exists (select 1 from public.moradores m
          where m.id = moradores_autorizados.morador_id
            and (m.condominio_id = public.current_condominio_id()
                 or public.is_master()))
);
create policy "confirmacoes_tenant" on public.confirmacoes_entrega for all using (
  exists (select 1 from public.protocolos p
          where p.id = confirmacoes_entrega.protocolo_id
            and (p.condominio_id = public.current_condominio_id()
                 or public.is_master()))
) with check (
  exists (select 1 from public.protocolos p
          where p.id = confirmacoes_entrega.protocolo_id
            and (p.condominio_id = public.current_condominio_id()
                 or public.is_master()))
);

-- ============================================================
-- 7) tipos_entrega — tabela global: leitura para autenticado;
--    INSERT para autenticado porque o app cria tipos novos ao
--    registrar encomendas (ensureDeliveryType).
-- ============================================================
create policy "tipos_entrega_select" on public.tipos_entrega for select
  using (auth.role() = 'authenticated');
create policy "tipos_entrega_insert" on public.tipos_entrega for insert
  with check (auth.role() = 'authenticated');

-- ============================================================
-- 8) configuracoes — anônimo não lê mais (C1). Leitura para
--    autenticado; escrita só para master ou admin do condomínio
--    (fecha o desvio de notificações por porteiro/morador).
--    A separação por condomínio (coluna condominio_id + telas por
--    papel) é follow-up (A3) — as linhas atuais são globais.
-- ============================================================
create policy "configuracoes_select" on public.configuracoes for select
  using (auth.role() = 'authenticated');
create policy "configuracoes_write_admin" on public.configuracoes
  for all using (
    public.is_master() or public.is_condo_admin()
  ) with check (
    public.is_master() or public.is_condo_admin()
  );

-- ============================================================
-- 9) Trigger anti-escalonamento de papel (C2). Bloqueia troca
--    de papel/condomínio/código por quem não é master, mas
--    permite a primeira vinculação do cadastro (valores NULL ->
--    valor) e o acesso direto ao banco (SQL Editor /
--    service_role, sem auth.uid() — é assim que o flip de master
--    é feito).
-- ============================================================
create or replace function public.protect_profile_role()
returns trigger language plpgsql security definer as $$
declare v_caller_papel text;
begin
  if auth.uid() is null then
    return NEW;
  end if;

  if TG_OP = 'INSERT' then
    if NEW.papel is not null and NEW.papel not in ('porteiro', 'morador') then
      raise exception 'papel invalido no cadastro';
    end if;
    return NEW;
  end if;

  -- UPDATE: mudou papel, condomínio ou código?
  if NEW.papel is distinct from OLD.papel
     or NEW.condominio_id is distinct from OLD.condominio_id
     or NEW.codigo is distinct from OLD.codigo then
    -- Primeira vinculação (cadastro / setup): cada campo só pode
    -- sair de NULL para o seu valor — e papel só pode nascer como
    -- porteiro ou morador, nunca como admin.
    if (OLD.papel is null and NEW.papel in ('porteiro', 'morador')
        or NEW.papel = OLD.papel)
       and (OLD.condominio_id is null
            or NEW.condominio_id = OLD.condominio_id)
       and (OLD.codigo is null or NEW.codigo = OLD.codigo) then
      return NEW;
    end if;
    select papel into v_caller_papel
      from public.profiles where id = auth.uid()::text;
    if v_caller_papel is distinct from 'admin_master' then
      raise exception 'sem permissao para alterar papel ou condominio';
    end if;
  end if;
  return NEW;
end;
$$;

drop trigger if exists protect_profile_role on public.profiles;
create trigger protect_profile_role
  before insert or update on public.profiles
  for each row execute function public.protect_profile_role();

-- ============================================================
-- 10) PIN com bcrypt (C3). Zerar os atuais: os hashes SHA-256
--     sem sal já estão expostos — cada morador cria um PIN novo.
--     O hash nunca volta para o app: validação e gravação só por
--     RPC. has_pin diz só se o morador TEM pin (para a folha de
--     entrega sugerir o PIN).
-- ============================================================
update public.moradores set pin_hash = null;

create or replace function public.check_pin(p_morador uuid, p_pin text)
returns boolean language sql stable security definer as $$
  select exists (
    select 1 from public.moradores
    where id = p_morador
      and pin_hash is not null
      and pin_hash = crypt(p_pin, pin_hash)
      and (condominio_id = public.current_condominio_id()
           or public.is_master())
  );
$$;
revoke execute on function public.check_pin(uuid, text) from public;
grant execute on function public.check_pin(uuid, text) to authenticated;

create or replace function public.has_pin(p_morador uuid)
returns boolean language sql stable security definer as $$
  select exists (
    select 1 from public.moradores
    where id = p_morador
      and pin_hash is not null
      and (condominio_id = public.current_condominio_id()
           or public.is_master())
  );
$$;
revoke execute on function public.has_pin(uuid) from public;
grant execute on function public.has_pin(uuid) to authenticated;

create or replace function public.set_pin(p_morador uuid, p_pin text)
returns void language plpgsql security definer as $$
declare v_condo uuid;
begin
  if p_pin !~ '^[0-9]{4}$' then
    raise exception 'PIN deve ter 4 digitos';
  end if;
  select condominio_id into v_condo
    from public.moradores where id = p_morador;
  if v_condo is null
     or (v_condo is distinct from public.current_condominio_id()
         and not public.is_master()) then
    raise exception 'sem permissao';
  end if;
  update public.moradores
     set pin_hash = crypt(p_pin, gen_salt('bf'))
   where id = p_morador;
end;
$$;
revoke execute on function public.set_pin(uuid, text) from public;
grant execute on function public.set_pin(uuid, text) to authenticated;

-- ============================================================
-- 11) Código de retirada (C4): validação dentro do banco. O
--     código nunca volta para o app em listagens; o porteiro vê
--     o código de UM pacote por leitura direta da linha (o RLS
--     restringe ao condomínio dele).
-- ============================================================
create or replace function public.check_pickup_code(p_package uuid, p_code text)
returns boolean language sql stable security definer as $$
  select exists (
    select 1 from public.protocolos
    where id = p_package
      and codigo_retirada_usado_em is null
      and codigo_retirada is not null
      and codigo_retirada = p_code
      and (condominio_id = public.current_condominio_id()
           or public.is_master())
  );
$$;
revoke execute on function public.check_pickup_code(uuid, text) from public;
grant execute on function public.check_pickup_code(uuid, text) to authenticated;

-- ============================================================
-- 12) validate_invite_code — lookup do código de convite para o
--     cadastro/login (C1/A2): anônimo não lê mais a tabela
--     condominios, então a validação vira RPC. Devolve só id+nome
--     quando o código existe (nada quando não existe).
-- ============================================================
create or replace function public.validate_invite_code(p_codigo text)
returns table(id uuid, nome text)
language sql stable security definer as $$
  select c.id, c.nome from public.condominios c
  where upper(c.codigo_convite) = upper(trim(p_codigo));
$$;
revoke execute on function public.validate_invite_code(text) from public;
grant execute on function public.validate_invite_code(text) to anon, authenticated;

-- ============================================================
-- Notas (não rodam nada):
-- - next_codigo continua com grant para anon: o cadastro aloca o
--   código ANTES do signUp (ainda sem sessão). Fechar para anon é
--   follow-up (M1) e exige reordenar o cadastro no app.
-- - reset_user_password (004) não muda aqui (A1 é follow-up).
-- - Depois de rodar: repetir as sondas anônimas — tudo deve voltar
--   vazio/negado. Testar cadastro novo, login, cadastro pelo
--   síndico, promoção a síndico, reset de senha, PIN novo e
--   entrega por código de retirada.
-- ============================================================
