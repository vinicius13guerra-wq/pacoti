-- Migration 002: cadastro/login por códigos (Pacoti 1.0.15+16)
-- Rodar no editor SQL do Supabase (Dashboard > SQL Editor > New query).
-- NOTA (1.0.16+17): a migration 003 substitui o mecanismo de senha
-- daqui (senha_hash/verificar_senha) pelo Supabase Auth e já inclui
-- tudo desta migration. Rode SÓ a 003 se ainda não rodou a 002; se
-- já rodou a 002, rode a 003 depois (ela remove o que não é mais
-- usado). Inclui os SQLs da 1.0.14+15 que ainda não foram rodados
-- (check de papel + criado_por): SIM, eles continuam necessários —
-- sem o check de papel, promover alguém a admin_condominio falha;
-- sem criado_por, o app cria condomínio sem registrar quem criou.
--
-- RESUMO DA NOVA ROTINA:
-- - Cadastro sem e-mail e sem CPF: nome + senha + papel + código do
--   condomínio. O usuário ganha um código sequencial (1, 2, 3...),
--   único dentro do condomínio, gerado pela função next_codigo
--   (atômica: dois cadastros ao mesmo tempo nunca pegam o mesmo
--   número). O código fica em profiles.codigo.
-- - Login: código do condomínio + código pessoal + senha. Por baixo o
--   Supabase Auth usa um e-mail interno sintetizado (nunca mostrado).
--   A senha escolhida é guardada como hash em profiles.senha_hash e
--   conferida DENTRO do banco pela função verificar_senha (o hash
--   nunca volta para o app) — é isso que permite o síndico/master
--   redefinir a senha de um usuário pelo app.
-- - Contas antigas (por e-mail) continuam entrando com e-mail: elas
--   não têm codigo nem senha_hash (null) e não são afetadas.

-- ============ (a) SQLs da 1.0.14+15 (reafirmados) ============

-- Papéis: admin_master, admin_condominio, porteiro, morador.
alter table public.profiles drop constraint if exists profiles_papel_check;
alter table public.profiles add constraint profiles_papel_check
  check (papel in ('porteiro', 'morador', 'admin_master', 'admin_condominio'));

-- Quem criou cada condomínio (uid do Supabase Auth).
alter table public.condominios add column if not exists criado_por text;

-- ============ (b) SQLs NOVOS da 1.0.15+16 ============

-- Código sequencial do usuário dentro do condomínio.
alter table public.profiles add column if not exists codigo integer;

-- Hash SHA-256 da senha escolhida (sal = condomínio + código).
alter table public.profiles add column if not exists senha_hash text;

-- Código único por condomínio (NULLs não conflitam entre si).
-- Guardado num DO block para o arquivo poder ser rodado de novo
-- sem erro.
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

-- Contador do próximo código, por condomínio.
alter table public.condominios
  add column if not exists proximo_codigo integer not null default 1;

-- Ajusta o contador para condomínios que já tenham usuários com
-- código (hoje nenhum tem, mas fica correto se rodar depois).
update public.condominios c
   set proximo_codigo = coalesce(
     (select max(p.codigo) from public.profiles p
       where p.condominio_id = c.id), 0) + 1;

-- Aloca o próximo código do condomínio, de forma atômica. A trava de
-- linha do UPDATE serializa chamadas simultâneas: cada uma recebe um
-- número diferente. SECURITY DEFINER: roda como dono da função, então
-- funciona mesmo com o RLS (o app usa a anon key).
create or replace function public.next_codigo(p_condo uuid)
returns integer
language plpgsql
security definer
as $$
declare v integer;
begin
  update public.condominios
     set proximo_codigo = coalesce(proximo_codigo, 1) + 1
   where id = p_condo
   returning proximo_codigo - 1 into v;
  if v is null then
    raise exception 'condominio nao encontrado';
  end if;
  return v;
end;
$$;

grant execute on function public.next_codigo(uuid) to anon, authenticated;

-- Verifica a senha dentro do banco: recebe o hash calculado pelo app
-- e devolve só true/false. O hash armazenado nunca sai do banco.
create or replace function public.verificar_senha(
  p_condo uuid, p_codigo integer, p_hash text)
returns boolean
language sql
security definer
as $$
  select exists (
    select 1 from public.profiles
    where condominio_id = p_condo
      and codigo = p_codigo
      and senha_hash = p_hash
  );
$$;

grant execute on function public.verificar_senha(uuid, integer, text)
  to anon, authenticated;

-- ============ (c) Flip do master (rodar DEPOIS de criar a conta) ============
-- O Vinicius se cadastra no app (nome + senha + código de qualquer
-- condomínio, ex. Ideale 8GTXNF) e depois roda:
--   update public.profiles
--     set papel = 'admin_master'
--     where id = 'UID_DA_CONTA_AQUI';
-- O UID está no Supabase Dashboard > Authentication > Users (profiles
-- não tem coluna de e-mail). Depois do flip, sair e entrar de novo.
