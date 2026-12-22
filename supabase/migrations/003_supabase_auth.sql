-- Migration 003 — Pacoti 1.0.16+17
-- Autenticação passa a ser só Supabase Auth. Remove o mecanismo
-- temporário de senha da 1.0.15+16 (hash em profiles.senha_hash +
-- função verificar_senha) e cria a função de redefinição de senha
-- para síndico/master (reset_user_password).
--
-- Rodar no SQL Editor do Supabase (projeto App Pacoti).
-- Idempotente: pode rodar de novo sem erro.
-- Reafirma também o que a migration 002 já trouxe (papel com
-- admin_master/admin_condominio, criado_por, next_codigo).

-- ============================================================
-- 1) Remover o mecanismo de senha da 1.0.15+16 (não usado mais)
-- ============================================================
drop function if exists public.verificar_senha(uuid, integer, text);
alter table public.profiles drop column if exists senha_hash;

-- ============================================================
-- 2) Reafirmar o que a 1.0.14+15 / 1.0.15+16 já criou
-- ============================================================
alter table public.profiles drop constraint if exists profiles_papel_check;
alter table public.profiles
  add constraint profiles_papel_check
  check (papel in ('porteiro', 'morador', 'admin_master', 'admin_condominio'));

alter table public.condominios add column if not exists criado_por text;
alter table public.profiles add column if not exists codigo integer;
alter table public.condominios
  add column if not exists proximo_codigo integer not null default 1;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'profiles_codigo_por_condominio'
  ) then
    alter table public.profiles
      add constraint profiles_codigo_por_condominio
      unique (condominio_id, codigo);
  end if;
end $$;

-- ============================================================
-- 3) next_codigo — aloca o próximo código sequencial de um
--    condomínio, de forma atômica (o UPDATE trava a linha, então
--    dois cadastros ao mesmo tempo nunca pegam o mesmo código).
-- ============================================================
create or replace function public.next_codigo(p_condo uuid)
returns integer
language plpgsql
security definer
as $$
declare
  v_codigo integer;
begin
  update public.condominios
     set proximo_codigo = proximo_codigo + 1
   where id = p_condo
   returning proximo_codigo - 1 into v_codigo;

  if v_codigo is null then
    raise exception 'condominio nao encontrado';
  end if;

  return v_codigo;
end;
$$;

grant execute on function public.next_codigo(uuid) to anon, authenticated;

-- ============================================================
-- 4) reset_user_password — síndico/master redefine a senha de
--    um usuário do condomínio (ou o master, de qualquer um).
--    Grava a senha nova direto em auth.users (hash bcrypt).
--    O app chama via rpc('reset_user_password').
-- ============================================================
create extension if not exists pgcrypto;

create or replace function public.reset_user_password(
  p_user_id uuid,
  p_new_password text
)
returns void
language plpgsql
security definer
as $$
declare
  v_caller_condo uuid;
  v_caller_papel text;
  v_target_condo uuid;
begin
  if length(p_new_password) < 6 then
    raise exception 'senha muito curta (minimo 6 caracteres)';
  end if;

  -- Quem está chamando (papel + condomínio).
  select condominio_id, papel
    into v_caller_condo, v_caller_papel
    from public.profiles
   where id = auth.uid();

  if v_caller_papel is null then
    raise exception 'sem permissao';
  end if;

  -- Condomínio do usuário alvo.
  select condominio_id
    into v_target_condo
    from public.profiles
   where id = p_user_id;

  if v_target_condo is null then
    raise exception 'usuario nao encontrado';
  end if;

  -- Master pode redefinir qualquer senha. Admin do condomínio só
  -- as do próprio condomínio.
  if v_caller_papel <> 'admin_master'
     and (v_caller_papel <> 'admin_condominio'
          or v_caller_condo is distinct from v_target_condo) then
    raise exception 'sem permissao';
  end if;

  update auth.users
     set encrypted_password = crypt(p_new_password, gen_salt('bf')),
         updated_at = now()
   where id = p_user_id;
end;
$$;

grant execute on function public.reset_user_password(uuid, text)
  to anon, authenticated;
