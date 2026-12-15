-- Pacoti - Supabase Database Schema
-- Gerenciamento de Encomendas para Condomínio
-- LGPD Compliant

-- ============================================
-- EXTENSIONS
-- ============================================
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ============================================
-- PROFILES (extends auth.users)
-- ============================================
CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID REFERENCES auth.users(id) PRIMARY KEY,
  nome TEXT NOT NULL,
  sobrenome TEXT NOT NULL,
  telefone TEXT,
  avatar_url TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Trigger to auto-create profile on signup
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.profiles (id, nome, sobrenome, telefone)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'nome', ''),
    COALESCE(NEW.raw_user_meta_data->>'sobrenome', ''),
    COALESCE(NEW.raw_user_meta_data->>'telefone', '')
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ============================================
-- MORADORES (RESIDENTS)
-- ============================================
CREATE TABLE IF NOT EXISTS public.moradores (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  nome TEXT NOT NULL,
  sobrenome TEXT NOT NULL,
  telefone TEXT NOT NULL,
  whatsapp TEXT,
  bloco TEXT NOT NULL,
  apartamento TEXT NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),

  CONSTRAINT morador_bloco_apto_unique UNIQUE (bloco, apartamento)
);

CREATE INDEX idx_moradores_nome ON public.moradores(nome, sobrenome);
CREATE INDEX idx_moradores_bloco ON public.moradores(bloco);

-- ============================================
-- TIPOS DE ENTREGA (DELIVERY TYPES)
-- ============================================
CREATE TABLE IF NOT EXISTS public.tipos_entrega (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  nome TEXT NOT NULL UNIQUE,
  ativo BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Insert default delivery types
INSERT INTO public.tipos_entrega (nome) VALUES
  ('Correios'),
  ('Mercado Livre'),
  ('Shopee'),
  ('Amazon'),
  ('Shein'),
  ('Outro')
ON CONFLICT (nome) DO NOTHING;

-- ============================================
-- PROTOCOLOS (PACKAGES)
-- ============================================
CREATE TABLE IF NOT EXISTS public.protocolos (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  codigo_encomenda TEXT NOT NULL,
  morador_id UUID REFERENCES public.moradores(id) NOT NULL,
  tipo_entrega_id UUID REFERENCES public.tipos_entrega(id) NOT NULL,
  tipo_entrega_outro TEXT, -- filled when tipo_entrega is 'Outro'
  foto_url TEXT,
  status TEXT DEFAULT 'recebido' CHECK (status IN ('recebido', 'entregue', 'cancelado')),
  data_recebimento TIMESTAMPTZ DEFAULT NOW(),
  data_entrega TIMESTAMPTZ,
  observacoes TEXT,
  porteiro_id UUID REFERENCES auth.users(id),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_protocolos_morador ON public.protocolos(morador_id);
CREATE INDEX idx_protocolos_data ON public.protocolos(data_recebimento);
CREATE INDEX idx_protocolos_status ON public.protocolos(status);
CREATE INDEX idx_protocolos_tipo_entrega ON public.protocolos(tipo_entrega_id);

-- ============================================
-- HISTÓRICO DE NOTIFICAÇÕES
-- ============================================
CREATE TABLE IF NOT EXISTS public.notificacoes (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  protocolo_id UUID REFERENCES public.protocolos(id) NOT NULL,
  morador_id UUID REFERENCES public.moradores(id) NOT NULL,
  tipo TEXT NOT NULL CHECK (tipo IN ('whatsapp', 'sms', 'push')),
  enviado_em TIMESTAMPTZ DEFAULT NOW(),
  sucesso BOOLEAN DEFAULT FALSE,
  mensagem TEXT
);

CREATE INDEX idx_notificacoes_protocolo ON public.notificacoes(protocolo_id);

-- ============================================
-- RLS POLICIES
-- ============================================

-- Enable RLS on all tables
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.moradores ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tipos_entrega ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.protocolos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notificacoes ENABLE ROW LEVEL SECURITY;

-- PROFILES policies
CREATE POLICY "Users can view own profile" ON public.profiles
  FOR SELECT USING (auth.uid() = id);

CREATE POLICY "Users can update own profile" ON public.profiles
  FOR UPDATE USING (auth.uid() = id);

-- MORADORES policies (all authenticated users can manage)
CREATE POLICY "Authenticated users can view moradores" ON public.moradores
  FOR SELECT USING (auth.role() = 'authenticated');

CREATE POLICY "Authenticated users can insert moradores" ON public.moradores
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

CREATE POLICY "Authenticated users can update moradores" ON public.moradores
  FOR UPDATE USING (auth.role() = 'authenticated');

CREATE POLICY "Authenticated users can delete moradores" ON public.moradores
  FOR DELETE USING (auth.role() = 'authenticated');

-- TIPOS_ENTREGA policies (read-only for all authenticated)
CREATE POLICY "Authenticated users can view tipos_entrega" ON public.tipos_entrega
  FOR SELECT USING (auth.role() = 'authenticated');

-- PROTOCOLOS policies
CREATE POLICY "Authenticated users can view protocolos" ON public.protocolos
  FOR SELECT USING (auth.role() = 'authenticated');

CREATE POLICY "Authenticated users can insert protocolos" ON public.protocolos
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

CREATE POLICY "Authenticated users can update protocolos" ON public.protocolos
  FOR UPDATE USING (auth.role() = 'authenticated');

-- NOTIFICACOES policies
CREATE POLICY "Authenticated users can view notificacoes" ON public.notificacoes
  FOR SELECT USING (auth.role() = 'authenticated');

CREATE POLICY "Authenticated users can insert notificacoes" ON public.notificacoes
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

-- ============================================
-- FUNCTIONS & TRIGGERS
-- ============================================

-- Update timestamps
CREATE OR REPLACE FUNCTION public.update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS update_moradores_updated_at ON public.moradores;
CREATE TRIGGER update_moradores_updated_at
  BEFORE UPDATE ON public.moradores
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at();

DROP TRIGGER IF EXISTS update_protocolos_updated_at ON public.protocolos;
CREATE TRIGGER update_protocolos_updated_at
  BEFORE UPDATE ON public.protocolos
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at();

DROP TRIGGER IF EXISTS update_profiles_updated_at ON public.profiles;
CREATE TRIGGER update_profiles_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at();

-- Search function for residents (used by autocomplete)
CREATE OR REPLACE FUNCTION public.search_moradores(search_term TEXT)
RETURNS TABLE (
  id UUID,
  nome TEXT,
  sobrenome TEXT,
  telefone TEXT,
  whatsapp TEXT,
  bloco TEXT,
  apartamento TEXT
) AS $$
BEGIN
  RETURN QUERY
  SELECT m.id, m.nome, m.sobrenome, m.telefone, m.whatsapp, m.bloco, m.apartamento
  FROM public.moradores m
  WHERE
    LOWER(m.nome || ' ' || m.sobrenome) LIKE LOWER('%' || search_term || '%')
    OR LOWER(m.sobrenome || ' ' || m.nome) LIKE LOWER('%' || search_term || '%')
    OR LOWER(m.nome) LIKE LOWER('%' || search_term || '%')
    OR LOWER(m.sobrenome) LIKE LOWER('%' || search_term || '%')
  ORDER BY m.nome, m.sobrenome
  LIMIT 20;
END;
$$ LANGUAGE plpgsql STABLE;

-- ============================================
-- STORAGE BUCKETS
-- ============================================

-- Create storage bucket for package photos
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'fotos-encomendas',
  'fotos-encomendas',
  false,
  5242880, -- 5MB
  ARRAY['image/jpeg', 'image/png', 'image/webp']
)
ON CONFLICT (id) DO NOTHING;

-- Storage policies
CREATE POLICY "Authenticated users can upload photos" ON storage.objects
  FOR INSERT WITH CHECK (
    bucket_id = 'fotos-encomendas'
    AND auth.role() = 'authenticated'
  );

CREATE POLICY "Authenticated users can view photos" ON storage.objects
  FOR SELECT USING (
    bucket_id = 'fotos-encomendas'
    AND auth.role() = 'authenticated'
  );

CREATE POLICY "Authenticated users can delete photos" ON storage.objects
  FOR DELETE USING (
    bucket_id = 'fotos-encomendas'
    AND auth.role() = 'authenticated'
  );
