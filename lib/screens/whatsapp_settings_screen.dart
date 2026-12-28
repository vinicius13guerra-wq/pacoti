import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../services/role_service.dart';
import '../services/supabase_service.dart';
import '../utils/text_normalize.dart';

class WhatsAppSettingsScreen extends StatefulWidget {
  const WhatsAppSettingsScreen({super.key});

  @override
  State<WhatsAppSettingsScreen> createState() => _WhatsAppSettingsScreenState();
}

class _WhatsAppSettingsScreenState extends State<WhatsAppSettingsScreen> {
  final _phoneController = TextEditingController();
  final _messageController = TextEditingController();
  bool _isLoading = true;
  bool _isSaving = false;

  /// Item 16 (1.0.30+31): a tela não tem gate de papel — o porteiro
  /// abria o formulário, mas o salvar falhava por RLS sem explicar.
  /// A entrada em Ajustes agora fica em GESTÃO (só admin/síndico);
  /// a tela também bloqueia aqui, caso seja aberta por rota direta.
  bool _isRestricted = false;

  static const _defaultMessage =
      'Olá {nome}, sua encomenda chegou na portaria! Veja sua encomenda e o código de retirada aqui: {link}';

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    if (!RoleService().isLoaded) await RoleService().load();
    if (!mounted) return;
    if (!RoleService().isAdmin) {
      setState(() {
        _isRestricted = true;
        _isLoading = false;
      });
      return;
    }
    final settings = await SupabaseService().getWhatsAppSettings();
    if (mounted) {
      setState(() {
        _phoneController.text = settings['whatsapp_portaria'] ?? '';
        _messageController.text =
            settings['whatsapp_mensagem'] ?? _defaultMessage;
        _isLoading = false;
      });
    }
  }

  Future<void> _saveSettings() async {
    setState(() => _isSaving = true);
    try {
      // Item 3: o telefone da portaria usa a mesma forma canônica
      // do morador (só dígitos, com 55) — colagem "+55 (11)
      // 99999-9999" vira 5511999999999 em vez de ficar como digitado.
      await SupabaseService().saveWhatsAppSettings(
        phone: TextNormalize.normalizeWhatsapp(_phoneController.text),
        message: _messageController.text.trim().isEmpty
            ? _defaultMessage
            : _messageController.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Configurações salvas!'),
            backgroundColor: AppColors.marrom,
          ),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao salvar: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('WhatsApp da Portaria'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _isRestricted
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Acesso restrito — só o síndico ou o master do '
                      'condomínio podem alterar a mensagem do WhatsApp.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Configure o número da portaria e a mensagem que será enviada aos moradores quando uma encomenda chegar.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 24),

                // Phone number
                TextField(
                  controller: _phoneController,
                  decoration: const InputDecoration(
                    labelText: 'Número da Portaria (WhatsApp)',
                    hintText: 'Ex: 5511999999999',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 16),

                // Message template
                TextField(
                  controller: _messageController,
                  decoration: const InputDecoration(
                    labelText: 'Mensagem de Notificação',
                    hintText: 'Use {nome} e {link}',
                    prefixIcon: Icon(Icons.message_outlined),
                  ),
                  maxLines: 3,
                ),
                const SizedBox(height: 8),
                Text(
                  'Variáveis disponíveis: {nome} (nome do morador), {link} (link da página do morador, com as encomendas e o código de retirada). Variáveis antigas, só usadas quando o morador ainda não tem link: {codigo} (código da encomenda — ou os códigos separados por vírgula, quando o morador tiver mais de uma), {codigos} (mesmo que {codigo}), {quantidade} (quantidade de encomendas pendentes), {tipo} (tipo de entrega), {codigo_retirada} (código de retirada de uso único para terceiros). Quando o morador tiver mais de uma encomenda pendente, a mensagem vai no plural automaticamente.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 24),

                // Preview
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.preview,
                            size: 18,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Pré-visualização',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _buildPreviewMessage(),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                FilledButton.icon(
                  onPressed: _isSaving ? null : _saveSettings,
                  icon: _isSaving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(_isSaving ? 'Salvando...' : 'Salvar'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                  ),
                ),
              ],
            ),
    );
  }

  String _buildPreviewMessage() {
    final msg = _messageController.text.trim().isEmpty
        ? _defaultMessage
        : _messageController.text.trim();
    return msg
        .replaceAll('{nome}', 'lucas guerra')
        .replaceAll('{codigo}', 'BR12345')
        .replaceAll('{codigos}', 'BR12345')
        .replaceAll('{quantidade}', '1')
        .replaceAll('{tipo}', 'Correios')
        .replaceAll('{codigo_retirada}', '482913')
        .replaceAll('{link}',
            'https://pacoti.app/m/exemplo-de-token');
  }
}


