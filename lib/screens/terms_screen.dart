import 'package:flutter/material.dart';

/// Item 18 (1.0.30+31): Termos de Uso do Pacoti — curto e claro.
/// Acesso por Ajustes e pela tela de login. NÃO há trava de aceite
/// obrigatório (não foi pedido).
class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Termos de Uso'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // O título da tela fica só no AppBar.
          Text(
            'Última atualização: ${_getCurrentDate()}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 24),
          _Section(
            title: '1. O que é o Pacoti',
            content: 'O Pacoti ("nós", "nosso" ou "aplicativo") é uma '
                'ferramenta de gestão de encomendas para condomínios: '
                'registra o recebimento, avisa o morador e controla a '
                'retirada das encomendas na portaria.',
          ),
          _Section(
            title: '2. Responsabilidade pelas encomendas',
            content: 'A empresa PACOTI NÃO se responsabiliza por '
                'encomendas roubadas, extraviadas ou danificadas. A '
                'guarda, a conservação e a responsabilidade pelas '
                'encomendas são do condomínio — síndico, administração '
                'e proprietários — conforme as regras internas de cada '
                'condomínio. O aplicativo é apenas uma ferramenta de '
                'registro e controle: não é um serviço de guarda, '
                'transporte ou seguro de encomendas.',
          ),
          _Section(
            title: '3. Quem responde pelos dados',
            content: 'Os dados de moradores, porteiros e encomendas são '
                'de responsabilidade dos proprietários dos condomínios '
                '(síndico e administração), que decidem quem tem acesso '
                'a eles dentro do aplicativo. O Pacoti trata esses dados '
                'somente para operar o serviço, seguindo a LGPD '
                '(Lei 13.709/2018).',
          ),
          _Section(
            title: '4. Uso do aplicativo',
            content: 'O aplicativo é usado por porteiros, síndicos e '
                'administradores do condomínio. Cada usuário é '
                'responsável pela sua conta e senha, e por registrar as '
                'informações com atenção — um registro errado pode '
                'atrasar ou impedir a retirada de uma encomenda.',
          ),
          _Section(
            title: '5. Disponibilidade',
            content: 'Trabalhamos para manter o aplicativo disponível, '
                'mas não garantimos funcionamento sem interrupções. '
                'Falhas de internet, do celular ou do servidor podem '
                'impedir o registro ou a consulta de encomendas por '
                'algum tempo.',
          ),
          _Section(
            title: '6. Alterações nestes Termos',
            content: 'Podemos atualizar estes Termos periodicamente. '
                'Alterações significativas serão comunicadas através do '
                'aplicativo.',
          ),
          _Section(
            title: '7. Contato',
            content: 'Para dúvidas sobre estes Termos, entre em contato '
                'com o administrador do condomínio através do suporte do '
                'aplicativo.',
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
            style: Theme.of(context).textTheme.titleSmall,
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
