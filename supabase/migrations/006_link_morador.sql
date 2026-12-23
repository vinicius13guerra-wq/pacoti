-- 006: link secreto do morador (página web do morador, sem login)
-- Cada morador ganha um token único; o link é <base>?m=<token>.
-- Moradores novos já nascem com token (default); os antigos ganham um
-- na hora do ALTER (o default preenche as linhas existentes).

alter table public.moradores
  add column if not exists link_token uuid not null default gen_random_uuid();

do $$
begin
  if not exists (
    select 1 from pg_indexes
    where schemaname = 'public' and indexname = 'moradores_link_token_unique'
  ) then
    create unique index moradores_link_token_unique
      on public.moradores (link_token);
  end if;
end $$;

-- RPC: devolve o morador + as encomendas dele a partir do token.
-- SECURITY DEFINER: o token é a credencial; sem token válido, não devolve nada.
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
      'foto_url', p.foto_url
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

-- Revogar o link de um morador (gera um token novo; o link antigo morre):
-- update public.moradores set link_token = gen_random_uuid() where id = '<id do morador>';
