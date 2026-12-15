# Pacoti - Gerenciamento de Encomendas para Condomínio

App mobile para gerenciamento de encomendas em condomínios, facilitando o trabalho dos porteiros no registro e notificação de entregas aos moradores.

## 🚀 Tecnologias

- **Flutter 3.27.1** - Framework mobile cross-platform
- **Dart 3.6.0**
- **Supabase** - Backend (banco de dados + auth + storage)
- **OAuth 2.0 + PKCE** - Autenticação segura
- **ML Kit** - Leitura de QR Code / Código de Barras

## 📱 Funcionalidades

### ✅ Implementado
- [x] Splash screen com animação da logo
- [x] Login via OAuth 2.0 + PKCE (flutter_appauth)
- [x] Navegação por menu inferior (5 abas)
- [x] **Protocolo de Encomendas** - Registro com:
  - Leitura de QR Code / Código de Barras (câmera)
  - Entrada manual do código
  - Seleção do tipo de entrega (Correios, Mercado Livre, Shopee, Amazon, Shein, Outro)
  - Busca de morador com autocomplete
  - Cadastro rápido de morador (popup)
  - Agrupamento por morador
- [x] **Acompanhamento** - Lista de encomendas com filtros:
  - Por morador, bloco, apartamento
  - Por tipo de entrega
  - Por período (data inicial e final)
- [x] **Moradores** - CRUD completo:
  - Cadastro, edição, exclusão
  - Busca e filtros
- [x] **Configurações**:
  - Tema claro/escuro
  - Perfil do usuário
  - Edição de perfil
  - Logout
- [x] Política de Privacidade (LGPD)
- [x] Internacionalização em Português-BR

## 🛠️ Setup do Projeto

### Pré-requisitos

1. **Flutter SDK** (3.27.1+) - [Download](https://docs.flutter.dev/get-started/install)
2. **Android Studio** com SDK Android API 34+ - [Download](https://developer.android.com/studio)
3. **Conta no Supabase** - [Supabase](https://supabase.com)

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
2. Execute o arquivo `supabase/migrations/001_initial_schema.sql` no SQL Editor do Supabase
3. Copie suas credenciais do Supabase (URL + Anon Key)
4. Edite `lib/config/supabase_config.dart`:

```dart
class SupabaseConfig {
  static const String supabaseUrl = 'SUA_URL_AQUI';
  static const String supabaseAnonKey = 'SUA_ANON_KEY_AQUI';
  static const String oauthIssuer = 'SUA_URL_AQUI';
  static const String oauthClientId = 'SEU_CLIENT_ID';
  static const String oauthRedirectUrl = 'com.pacoti.app://login-callback';
  static const List<String> oauthScopes = ['openid', 'profile', 'email'];
}
```

### Passo 4: Configurar OAuth no Supabase

1. No dashboard do Supabase, vá em **Authentication > Providers**
2. Habilite o provedor desejado (Google, Email, etc.)
3. Para Google OAuth, configure Client ID e Client Secret no Google Cloud Console

### Passo 5: Configurar Android

1. Abra o projeto no Android Studio
2. Configure `android/app/build.gradle`:
   ```gradle
   defaultConfig {
       applicationId "com.pacoti.app"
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

## 📊 Schema do Banco de Dados

| Tabela | Descrição |
|--------|-----------|
| `profiles` | Perfis de usuário |
| `moradores` | Moradores/condôminos |
| `tipos_entrega` | Tipos de entrega pré-cadastrados |
| `protocolos` | Registro de encomendas |
| `notificacoes` | Histórico de notificações |

## 🔒 Segurança & LGPD

- Autenticação via OAuth 2.0 + PKCE
- Row Level Security (RLS) no Supabase
- Política de Privacidade LGPD incluída
- Dados sensíveis protegidos

## 📁 Estrutura

```
lib/
├── main.dart                 # Entry point
├── config/                   # Theme, routes, supabase
├── models/                   # Data models
├── screens/                  # App screens
├── widgets/                  # Reusable widgets
├── services/                 # Auth, Supabase, Barcode
└── l10n/                     # PT-BR localization
supabase/migrations/          # SQL migrations
assets/images/                # Logo assets
```
