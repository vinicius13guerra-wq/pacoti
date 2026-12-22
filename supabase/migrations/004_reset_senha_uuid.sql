-- Migration 004 — Pacoti 1.0.17+18
-- Redefinição de senha (reset_user_password):
--
-- 1) O parâmetro p_user_id vira text. Contas antigas (era Firebase)
--    têm id texto (ex.: 'xrqzFIdCSyVIgycGfdG0fbi4URw1') e o cast
--    automático para uuid quebrava antes da função executar
--    ('invalid input syntax for type uuid'). Agora o formato é
--    validado dentro da função, com erro claro.
-- 2) A função antiga (uuid, text) é apagada: create or replace com
--    outra assinatura criaria uma sobrecarga, não substituiria.
-- 3) profiles.id é text: as comparações com auth.uid() usam cast
--    explícito (::text) — 'text = uuid' não tem operador no
--    Postgres, e a função 003 falhava também para usuários válidos.
--
-- Rodar no SQL Editor do Supabase (projeto App Pacoti).
-- Idempotente: pode rodar de novo sem erro.

drop function if exists public.reset_user_password(uuid, text);

create extension if not exists pgcrypto;

create or replace function public.reset_user_password(
  p_user_id text,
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
  v_target_uuid uuid;
begin
  if length(p_new_password) < 6 then
    raise exception 'senha muito curta (minimo 6 caracteres)';
  end if;

  -- Conta antiga (era Firebase): id texto, sem UUID, sem login no
  -- Supabase Auth. Erro claro em vez de erro de sintaxe do Postgres.
  if p_user_id !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
    raise exception 'conta antiga sem login no novo sistema';
  end if;
  v_target_uuid := p_user_id::uuid;

  -- Quem está chamando (papel + condomínio). profiles.id é text.
  select condominio_id, papel
    into v_caller_condo, v_caller_papel
    from public.profiles
   where id = auth.uid()::text;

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
   where id = v_target_uuid;

  if not found then
    raise exception 'usuario nao encontrado no sistema de login';
  end if;
end;
$$;

grant execute on function public.reset_user_password(text, text)
  to anon, authenticated;
