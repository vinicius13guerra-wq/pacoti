# Pacoti - Gerenciamento de Encomendas para Condomínio

App mobile para gerenciamento de encomendas em condomínios, facilitando o trabalho dos porteiros no registro e notificação de entregas aos moradores.

## 🚀 Tecnologias

- **Flutter 3.27.1** - Framework mobile cross-platform
- **Dart 3.6.0**
- **Supabase** - Banco de dados PostgreSQL + Storage
- **Firebase Auth** - Autenticação de usuários (Email + Google)
- **ML Kit** - Leitura de QR Code / Código de Barras

## 📱 Funcionalidades

### ✅ Implementado
- [x] Splash screen com animação da logo
- [x] Autenticação via Firebase (Email/Google)
- [x] Navegação por menu inferior (5 abas)
- [x] **Protocolo de Encomendas** - Registro com:
  - Leitura de QR Code / Código de Barras (câmera)
  - Entrada manual do código
  - Seleção do tipo de entrega (Correios, Mercado Livre, Shopee, Amazon, Shein, Outros)
  - Busca de morador com autocomplete
  - Cadastro rápido de morador (popup)
- [x] **Acompanhamento** - Lista de encomendas com filtros:
  - Por nome do morador, bloco, apartamento
  - Por tipo de entrega
  - Por período (data inicial e final)
- [x] **Moradores** - CRUD completo:
  - Cadastro, edição, exclusão
  - Busca por nome, telefone, bloco ou apartamento
- [x] **Perfil do Usuário** - Visualização e edição de dados (nome, telefone)
- [x] **Configurações**:
  - Tema claro/escuro (auto ou manual)
  - Perfil do usuário
  - Política de Privacidade (LGPD)
  - Logout
- [x] Internacionalização em Português-BR

## 🛠️ Setup do Projeto

### Pré-requisitos

1. **Flutter SDK** (3.6.0+) - [Download](https://docs.flutter.dev/get-started/install)
2. **Android Studio** com SDK Android API 34+ - [Download](https://developer.android.com/studio)
3. **Conta no Supabase** - [Supabase](https://supabase.com)
4. **Conta no Firebase** - [Firebase Console](https://console.firebase.google.com)

### Passo 1: Clonar o repositório

```bash
git clone https://github.com/vinicius13guerra-wq/pacoti.git
cd pacoti_flutter_app
```

### Passo 2: Instalar dependências

```bash
flutter pub get
```

### Passo 3: Configurar Supabase

1. Crie um projeto no [Supabase](https://supabase.com)
2. Execute as migrations em `supabase/migrations/` no SQL Editor do Supabase
   ```bash
   # Execute em ordem:
   # 001_initial_schema.sql
   # 002_delivery_types.sql
   # 003_delivery_type_cor_column.sql
   ```
3. Copie suas credenciais do Supabase (URL + Anon Key)
4. Edite `lib/config/supabase_config.dart`:
   ```dart
   class SupabaseConfig {
     static const String supabaseUrl = 'SUA_URL_AQUI';
     static const String supabaseAnonKey = 'SUA_ANON_KEY_AQUI';
   }
   ```

### Passo 4: Configurar Firebase

1. Crie um projeto no [Firebase Console](https://console.firebase.google.com)
2. Adicione o app Android com o package `com.pacoti.pacoti`
3. Baixe o arquivo `google-services.json` e coloque em `android/app/`
4. Habilite **Authentication > Sign-in method > Email/Password** e **Google**
5. Para Google Sign-In, configure o OAuth Client ID no Google Cloud Console

### Passo 5: Configurar Android

1. Abra o projeto no Android Studio
2. Configure `android/app/build.gradle`:
   ```gradle
   defaultConfig {
       applicationId "com.pacoti.pacoti"
   }
   ```
3. Adicione permissões em `android/app/src/main/AndroidManifest.xml`:
   ```xml
   <uses-permission android:name="android.permission.CAMERA" />
   <uses-permission android:name="android.permission.INTERNET" />
   <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" />
   ```

### Passo 6: Executar o app

```bash
# Listar emuladores
flutter emulators

# Executar emulador
flutter emulators --launch pacoti_emulator

# Aguardar boot, depois:
flutter run
```

## 📊 Schema do Banco de Dados (Supabase)

### Tabelas principais

| Tabela | Descrição | Colunas principais |
|--------|-----------|-------------------|
| `profiles` | Perfis de usuário (porteiros) | `id` (FK auth.users), `nome`, `sobrenome`, `telefone`, `avatar_url` |
| `moradores` | Moradores/condôminos | `id`, `nome`, `sobrenome`, `telefone`, `bloco`, `apartamento`, `whatsapp` |
| `tipos_entrega` | Tipos de entrega | `id` (UUID), `nome`, `cor` |
| `protocolos` | Registro de encomendas | `id`, `morador_id`, `tipo_entrega_id`, `tipo_entrega_outro`, `codigo_encomenda`, `status`, `data_recebimento`, `data_entrega` |
| `notificacoes` | Histórico de notificações | `id`, `protocolo_id`, `via` (whatsapp/manual) |

### Status de protocolo

| Status | Descrição |
|--------|-----------|
| `recebido` | Encomenda recebida pelo porteiro, aguardando retirada |
| `entregue` | Encomenda entregue ao morador |
| `cancelado` | Encomenda cancelada |

### Colunas: antes → depois

| Campo antigo | Campo novo | Tabela |
|---|---|---|
| `name` | `nome` | moradores |
| `surname` | `sobrenome` | moradores |
| `phone` | `telefone` | moradores, profiles |
| `block` | `bloco` | moradores |
| `apartment` | `apartamento` | moradores |
| `tracking_code` | `codigo_encomenda` | protocolos |
| `delivery_type_id` | `tipo_entrega_id` | protocolos |
| `delivery_type_other` | `tipo_entrega_outro` | protocolos |
| `status` = `pending` | `status` = `recebido` | protocolos |
| `status` = `notified` | *(removido)* | — |
| `status` = `delivered` | `status` = `entregue` | protocolos |
| `delivered_at` | `data_entrega` | protocolos |
| `received_at` | `data_recebimento` | protocolos |
| `created_at` | `created_at` | (todas) |
| `updated_at` | `updated_at` | (todas) |

## 🔒 Segurança & LGPD

- Autenticação via Firebase (Email + Google)
- Row Level Security (RLS) no Supabase
- Política de Privacidade LGPD incluída
- Dados sensíveis protegidos

## 📁 Estrutura

```
lib/
├── main.dart                 # Entry point
├── config/                   # Theme, routes, supabase config
├── models/                   # Data models (Package, Resident, UserProfile, DeliveryType)
├── screens/                  # App screens (8 telas)
├── widgets/                  # Reusable widgets
├── services/                 # Supabase, Firebase Auth, Barcode
└── l10n/                     # PT-BR localization
supabase/migrations/          # SQL migrations
assets/images/                # Logo assets
```
