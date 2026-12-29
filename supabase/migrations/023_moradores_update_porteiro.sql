-- ============================================================
-- 023 — UPDATE de moradores para o porteiro (item 1, 1.0.35+36)
-- App: Pacoti 1.0.35+36
--
-- A 010 liberava UPDATE de moradores só para admin (master ou
-- síndico do próprio condomínio). O porteiro já cadastra
-- moradores (INSERT liberado para todos do condomínio) e define
-- PIN / gerencia autorizados; agora ele também edita os dados
-- do morador, no próprio condomínio. O papel 'morador'
-- continua SEM update (só porteiro + admins). Excluir segue
-- só admin (política moradores_delete_admin, da 010, não muda).
--
-- NÃO mexe na constraint UNIQUE (bloco, apartamento) da 001:
-- ela é global (sem condominio_id) e corrigi-la não foi
-- aprovado neste lote. Se o porteiro trombar nela, o UPDATE
-- falha com violação de unique e o app agora mostra o erro
-- no snackbar de salvar (residents_screen.dart, _save).
--
-- Tipos conferidos contra 001/005/010:
--   - profiles.id é texto; auth.uid() é uuid -> auth.uid()::text
--     (mesmo padrão de is_admin() na 010:30 e de
--     current_condominio_id()/is_master() na 005:22-31).
--   - moradores.condominio_id é uuid; current_condominio_id()
--     retorna uuid (005:22-25).
--   - O EXISTS em profiles lê a própria linha do chamador, que
--     a política de profiles da 005 já permite
--     (auth.uid()::text = id).
-- Rodar no SQL Editor do Supabase (projeto App Pacoti), na
-- ordem 022–026 (012–016, 017b e 021 já foram aplicadas e
-- verificadas em 29/12). Idempotente:
-- pode rodar de novo sem erro.
-- ============================================================

drop policy if exists "moradores_update_admin" on public.moradores;

create policy "moradores_update" on public.moradores
  for update to authenticated
  using ((condominio_id = public.current_condominio_id()
          and exists (
            select 1 from public.profiles
            where id = auth.uid()::text
              and papel in ('porteiro', 'admin_master', 'admin_condominio')
          ))
         or public.is_master())
  with check ((condominio_id = public.current_condominio_id()
               and exists (
                 select 1 from public.profiles
                 where id = auth.uid()::text
                   and papel in ('porteiro', 'admin_master', 'admin_condominio')
               ))
              or public.is_master());

-- ------------------------------------------------------------
-- Verificação: a política nova existe e a antiga sumiu.
-- Esperado: 1 linha, moradores_update / UPDATE.
-- ------------------------------------------------------------
select schemaname, tablename, policyname, cmd, roles
from pg_policies
where schemaname = 'public'
  and tablename = 'moradores'
  and policyname in ('moradores_update', 'moradores_update_admin')
order by policyname;
