-- ============================================================
-- 017 — TikTok Shop + last_notified_at (lote 1.0.32+33, worker C)
-- ============================================================
-- Item 5: novo tipo de entrega "TikTok Shop" na tabela
-- tipos_entrega (seed original em 001_initial_schema.sql).
-- A tabela não tem coluna de ordem: o app ordena por nome.
-- ON CONFLICT (nome) DO NOTHING = idempotente, mesmo padrão do
-- seed original. Rodar no SQL Editor depois das 012–016.
--
-- Item 6: a coluna protocolos.last_notified_at é lida pelo app
-- (packageSelect, contagem 009) e escrita por recordNotification,
-- mas nenhuma migration do repo a criava — existia só no banco
-- live. ADD COLUMN IF NOT EXISTS = no-op no live; documenta a
-- coluna no repo para bancos novos.
-- ============================================================

INSERT INTO public.tipos_entrega (nome) VALUES
  ('TikTok Shop')
ON CONFLICT (nome) DO NOTHING;

ALTER TABLE public.protocolos
  ADD COLUMN IF NOT EXISTS last_notified_at TIMESTAMPTZ;
