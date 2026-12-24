-- ============================================================
-- 011 — Solicitação de redefinição de senha (U1)
-- App: Pacoti 1.0.22+23 (top 10 da revisão geral de 23/12/2026)
--
-- Sem e-mail/SMS (os e-mails são sintéticos): o porteiro pede
-- a redefinição no login e o síndico/master aprova com um toque
-- na área do admin, definindo uma senha temporária.
--   - solicitar_redefinicao_senha: RPC aberta para anon (o
--     porteiro pede sem estar logado); resolve o condomínio e o
--     usuário pelos códigos, sem duplicar pedido pendente.
--   - solicitacoes_senha: SELECT para o admin do condomínio (o
--     master vê todas); UPDATE para o admin do condomínio;
--     INSERT só pela RPC (não há política de INSERT).
-- ============================================================

create table if not exists public.solicitacoes_senha (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  condominio_id uuid not null references public.condominios(id),
  user_id text not null,
  codigo int not null,
  nome text,
  status text not null default 'pendente',
  resolvido_por text,
  resolvido_em timestamptz
);

alter table public.solicitacoes_senha enable row level security;

-- Leitura: admin do condomínio (o master vê todas).
drop policy if exists "solicitacoes_senha_select_admin" on public.solicitacoes_senha;
create policy "solicitacoes_senha_select_admin" on public.solicitacoes_senha
  for select to authenticated
  using ((condominio_id = public.current_condominio_id()
          and public.is_admin())
         or public.is_master());

-- Atualização (aprovar/recusar): admin do condomínio.
drop policy if exists "solicitacoes_senha_update_admin" on public.solicitacoes_senha;
create policy "solicitacoes_senha_update_admin" on public.solicitacoes_senha
  for update to authenticated
  using ((condominio_id = public.current_condominio_id()
          and public.is_admin())
         or public.is_master())
  with check ((condominio_id = public.current_condominio_id()
               and public.is_admin())
              or public.is_master());

-- Sem política de INSERT/DELETE: o pedido só entra pela RPC
-- abaixo (SECURITY DEFINER) e nunca é apagado pela API.

create or replace function public.solicitar_redefinicao_senha(p_codigo_condominio text, p_codigo int)
returns jsonb language plpgsql security definer as $$
declare
  v_condo_id uuid;
  v_user_id text;
  v_nome text;
  v_existing uuid;
  v_bloqueado boolean;
begin
  select id into v_condo_id
    from public.condominios
   where upper(codigo_convite) = upper(trim(p_codigo_condominio));
  if v_condo_id is null then
    raise exception 'codigo de condominio nao encontrado';
  end if;

  select id, trim(nome || ' ' || coalesce(sobrenome, ''))
    into v_user_id, v_nome
    from public.profiles
   where condominio_id = v_condo_id and codigo = p_codigo;
  if v_user_id is null then
    raise exception 'codigo nao encontrado neste condominio';
  end if;

  -- Conta desativada (009) não pede redefinição.
  if v_user_id ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
    select exists (select 1 from public.usuarios_bloqueados where auth_uid = v_user_id::uuid)
      into v_bloqueado;
    if v_bloqueado then
      raise exception 'conta desativada';
    end if;
  end if;

  -- Já existe pedido pendente: não duplica, devolve o existente.
  select id into v_existing
    from public.solicitacoes_senha
   where user_id = v_user_id and status = 'pendente';
  if v_existing is not null then
    return jsonb_build_object('ok', true, 'ja_existe', true);
  end if;

  insert into public.solicitacoes_senha (condominio_id, user_id, codigo, nome)
  values (v_condo_id, v_user_id, p_codigo, v_nome);

  return jsonb_build_object('ok', true, 'ja_existe', false);
end;
$$;

revoke execute on function public.solicitar_redefinicao_senha(text, int) from public;
grant execute on function public.solicitar_redefinicao_senha(text, int) to anon, authenticated;
