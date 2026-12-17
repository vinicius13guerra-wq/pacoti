-- ============================================
-- Migration: Confirmação de Entrega com PIN e Face
-- Projeto: Pacoti (Supabase)
-- ============================================

-- 1. Adicionar coluna pin_hash na tabela moradores
-- PIN de 4 dígitos armazenado como SHA-256
ALTER TABLE moradores
  ADD COLUMN IF NOT EXISTS pin_hash TEXT;

COMMENT ON COLUMN moradores.pin_hash IS 'PIN de 4 dígitos hasheado (SHA-256) para confirmação de entrega';

-- 2. Criar tabela de confirmações de entrega
CREATE TABLE IF NOT EXISTS confirmacoes_entrega (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  protocolo_id UUID NOT NULL REFERENCES protocolos(id) ON DELETE CASCADE,
  morador_id UUID NOT NULL REFERENCES moradores(id) ON DELETE CASCADE,
  metodo TEXT NOT NULL CHECK (metodo IN ('pin', 'face')),
  confirmado BOOLEAN NOT NULL DEFAULT TRUE,
  confirmado_em TIMESTAMPTZ NOT NULL DEFAULT now(),
  ip_address TEXT,
  foto_url TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Índices para performance
CREATE INDEX IF NOT EXISTS idx_confirmacoes_protocolo
  ON confirmacoes_entrega(protocolo_id);

CREATE INDEX IF NOT EXISTS idx_confirmacoes_morador
  ON confirmacoes_entrega(morador_id);

CREATE INDEX IF NOT EXISTS idx_confirmacoes_metodo
  ON confirmacoes_entrega(metodo);

COMMENT ON TABLE confirmacoes_entrega IS 'Registro de confirmações de entrega (PIN ou reconhecimento facial)';

-- 3. RLS (Row Level Security) - ajustar conforme necessidade
-- Por padrão, apenas usuários autenticados podem ver/inserir confirmações
ALTER TABLE confirmacoes_entrega ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Usuários autenticados podem ver confirmações"
  ON confirmacoes_entrega
  FOR SELECT
  TO authenticated
  USING (true);

CREATE POLICY "Usuários autenticados podem inserir confirmações"
  ON confirmacoes_entrega
  FOR INSERT
  TO authenticated
  WITH CHECK (true);

-- 4. Permitir que porteiros atualizem pin_hash dos moradores
-- (via service role no app; RLS ajustável conforme auth)
ALTER TABLE moradores ENABLE ROW LEVEL SECURITY;

-- Se já existir política, não recria
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'moradores' AND policyname = 'Porteiros podem gerenciar PINs'
  ) THEN
    CREATE POLICY "Porteiros podem gerenciar PINs"
      ON moradores
      FOR ALL
      TO authenticated
      USING (true)
      WITH CHECK (true);
  END IF;
END
$$;
