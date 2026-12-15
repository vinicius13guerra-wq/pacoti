import 'package:flutter/material.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Política de Privacidade'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Política de Privacidade',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          Text(
            'Última atualização: ${_getCurrentDate()}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.grey.shade600,
                ),
          ),
          const SizedBox(height: 24),

          _Section(
            title: '1. Introdução',
            content: 'O Pacoti ("nós", "nosso" ou "aplicativo") é comprometido '
                'com a proteção da sua privacidade e dos dados pessoais dos '
                'moradores do condomínio. Esta Política de Privacidade explica '
                'como coletamos, usamos e protegemos suas informações.',
          ),
          _Section(
            title: '2. Dados Coletados',
            content: 'Coletamos os seguintes tipos de dados:\n\n'
                '• Dados de identificação: nome, sobrenome, telefone\n'
                '• Dados de localização: bloco e apartamento do morador\n'
                '• Dados de contato: número de WhatsApp (opcional)\n'
                '• Dados de autenticação: email e senha (via OAuth 2.0)\n'
                '• Dados de operação: códigos de encomendas, tipos de entrega, '
                'datas de recebimento e entrega\n'
                '• Dados de dispositivo: modelo, sistema operacional e versão '
                'do aplicativo\n'
                '• Fotos: imagens de encomendas e avatares (opcional)',
          ),
          _Section(
            title: '3. Uso dos Dados',
            content: 'Seus dados são utilizados para:\n\n'
                '• Gerenciar o registro de encomendas recebidas\n'
                '• Identificar moradores para entrega de encomendas\n'
                '• Enviar notificações sobre encomendas via WhatsApp\n'
                '• Autenticar usuários do aplicativo\n'
                '• Melhorar a experiência do usuário\n'
                '• Gerar estatísticas de uso (anonimizadas)',
          ),
          _Section(
            title: '4. Compartilhamento de Dados',
            content: 'Seus dados NÃO são vendidos ou compartilhados com '
                'terceiros para fins comerciais. Podemos compartilhar dados '
                'apenas com:\n\n'
                '• Provedores de serviço (Supabase para hospedagem e banco de '
                'dados, Google para autenticação)\n'
                '• Autoridades legais, quando exigido por lei\n'
                '• WhatsApp, quando o usuário opta por notificar moradores '
                'via WhatsApp',
          ),
          _Section(
            title: '5. Armazenamento e Segurança',
            content: 'Todos os dados são armazenados no Supabase, com:\n\n'
                '• Criptografia em trânsito (HTTPS/TLS 1.3)\n'
                '• Criptografia em repouso (AES-256)\n'
                '• Row Level Security (RLS) para isolamento de dados\n'
                '• Autenticação via OAuth 2.0 com PKCE\n'
                '• Sem armazenamento de senhas no aplicativo',
          ),
          _Section(
            title: '6. Seus Direitos (LGPD)',
            content: 'Você tem direito a:\n\n'
                '• Acessar seus dados pessoais\n'
                '• Corrigir dados incompletos ou incorretos\n'
                '• Solicitar a exclusão de seus dados\n'
                '• Revogar consentimento a qualquer momento\n'
                '• Solicitar portabilidade de dados\n\n'
                'Para exercer esses direitos, entre em contato através do '
                'administrador do condomínio.',
          ),
          _Section(
            title: '7. Retenção de Dados',
            content: 'Os dados de encomendas são mantidos pelo período '
                'necessário para fins de registro e consulta. Dados de '
                'moradores são mantidos enquanto o cadastro estiver ativo. '
                'Você pode solicitar a exclusão de seus dados a qualquer momento.',
          ),
          _Section(
            title: '8. Crianças',
            content: 'O aplicativo não é destinado a menores de 18 anos. '
                'Não coletamos intencionalmente dados de menores de idade.',
          ),
          _Section(
            title: '9. Alterações nesta Política',
            content: 'Podemos atualizar esta política periodicamente. '
                'Alterações significativas serão comunicadas através do aplicativo.',
          ),
          _Section(
            title: '10. Contato',
            content: 'Para dúvidas sobre esta Política de Privacidade, '
                'entre em contato com o administrador do condomínio '
                'através do suporte do aplicativo.',
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  String _getCurrentDate() {
    final now = DateTime.now();
    return '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';
  }
}

class _Section extends StatelessWidget {
  final String title;
  final String content;

  const _Section({
    required this.title,
    required this.content,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            content,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}
