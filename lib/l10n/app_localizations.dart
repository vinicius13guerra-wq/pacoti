import 'package:flutter/material.dart';

class PacotiLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const PacotiLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'pt';

  @override
  Future<AppLocalizations> load(Locale locale) async {
    return AppLocalizations(locale);
  }

  @override
  bool shouldReload(PacotiLocalizationsDelegate old) => false;
}

class AppLocalizations {
  final Locale locale;

  AppLocalizations(this.locale);

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        AppLocalizations(const Locale('pt', 'BR'));
  }

  static final Map<String, Map<String, String>> _localizedValues = {
    'pt': {
      'appName': 'Pacoti',
      'splashSubtitle': 'Gerenciamento de Encomendas',
      'signIn': 'Entrar',
      'signingIn': 'Entrando...',
      'privacyPolicy': 'Política de Privacidade',
      'home': 'Início',
      'protocol': 'Protocolo',
      'tracking': 'Rastreio',
      'residents': 'Moradores',
      'settings': 'Ajustes',
      'welcome': 'Olá, Porteiro!',
      'welcomeSubtitle': 'Gerencie as encomendas do condomínio',
      'pending': 'Pendentes',
      'delivered': 'Entregues',
      'residentsCount': 'Moradores',
      'quickActions': 'Ações Rápidas',
      'scan': 'Escanear',
      'notify': 'Notificar',
      'recent': 'Recentes',
      'viewAll': 'Ver todos',
      'noPackages': 'Nenhuma encomenda registrada',
      'noPackagesSubtitle': 'Registre uma nova encomenda na aba Protocolo',
      'registerProtocol': 'Registrar Protocolo',
      'packageCode': 'Código da Encomenda',
      'packageCodeHint': 'Ex: ABC123456BR',
      'scanBarcode': 'Escanear código',
      'deliveryType': 'Tipo de Entrega',
      'trackingCode': 'Código de rastreamento (opcional)',
      'resident': 'Morador',
      'searchResident': 'Buscar morador...',
      'notFound': 'Nenhum morador encontrado',
      'registerNewResident': 'Cadastrar novo morador',
      'registerResident': 'Cadastrar Morador',
      'name': 'Nome',
      'surname': 'Sobrenome',
      'phone': 'Telefone',
      'block': 'Bloco',
      'apartment': 'Apartamento',
      'whatsapp': 'WhatsApp (opcional)',
      'required': 'Campo obrigatório',
      'register': 'Cadastrar',
      'registering': 'Cadastrando...',
      'registerPackage': 'Registrar Encomenda',
      'registeringPackage': 'Registrando...',
      'selectResident': 'Selecione um morador',
      'selectDeliveryType': 'Selecione o tipo de entrega',
      'packageRegistered': 'Encomenda registrada com sucesso!',
      'residentRegistered': 'Morador cadastrado com sucesso!',
      'trackPackages': 'Rastreio de Encomendas',
      'filter': 'Filtros',
      'clearFilters': 'Limpar',
      'applyFilters': 'Aplicar Filtros',
      'residentName': 'Nome do Morador',
      'dateFrom': 'Data Início',
      'dateTo': 'Data Fim',
      'selectDate': 'Selecionar',
      'noResults': 'Nenhuma encomenda encontrada',
      'tryAdjustFilters': 'Tente ajustar os filtros',
      'notified': 'Notificado',
      'pendingStatus': 'Aguardando',
      'deliveredStatus': 'Entregue',
      'receivedAt': 'Recebido em',
      'notifyWhatsApp': 'Notificar WhatsApp',
      'markDelivered': 'Entregar',
      'confirmDelivery': 'Confirmar Entrega',
      'confirmDeliveryMsg': 'Confirmar entrega para',
      'cancel': 'Cancelar',
      'confirm': 'Confirmar',
      'deliveryConfirmed': 'Encomenda marcada como entregue',
      'noWhatsApp': 'Morador não possui WhatsApp cadastrado',
      'notificationRecorded': 'Notificação registrada',
      'residentsTitle': 'Moradores',
      'registerResidentBtn': 'Cadastrar Primeiro Morador',
      'edit': 'Editar',
      'delete': 'Excluir',
      'deleteResident': 'Excluir Morador',
      'deleteResidentMsg': 'Deseja excluir',
      'deleteResidentWarning': 'Esta ação não pode ser desfeita.',
      'residentDeleted': 'Morador excluído',
      'editResident': 'Editar Morador',
      'save': 'Salvar',
      'saveChanges': 'Salvar Alterações',
      'profileUpdated': 'Perfil atualizado!',
      'appearance': 'Aparência',
      'darkTheme': 'Tema Escuro',
      'account': 'Conta',
      'myProfile': 'Meu Perfil',
      'editProfile': 'Editar Perfil',
      'logout': 'Sair da Conta',
      'logoutConfirm': 'Deseja realmente sair?',
      'app': 'Aplicativo',
      'about': 'Sobre',
      'profileNotFound': 'Perfil não encontrado',
      'phoneLabel': 'Telefone',
      'emailLabel': 'Email',
      'roleLabel': 'Função',
      'doorman': 'Porteiro',
      'notRegistered': 'Não cadastrado',
      'privacyTitle': 'Política de Privacidade',
      'introduction': 'Introdução',
      'dataCollected': 'Dados Coletados',
      'dataUsage': 'Uso dos Dados',
      'dataSharing': 'Compartilhamento de Dados',
      'storageSecurity': 'Armazenamento e Segurança',
      'yourRights': 'Seus Direitos (LGPD)',
      'dataRetention': 'Retenção de Dados',
      'children': 'Crianças',
      'changes': 'Alterações nesta Política',
      'contact': 'Contato',
      'search': 'Buscar',
      'searchHint': 'Buscar...',
      'noResidentFound': 'Nenhum resultado para',
      'searchResidentAction': 'Buscar',
      'typeDelivery': 'Nome da transportadora',
      'all': 'Todos',
      'filterByBlock': 'Bloco',
      'filterByApartment': 'Apto',
      'filterByDelivery': 'Tipo de Entrega',
      'scanWithCamera': 'Escanear com Câmera',
      'notifiedStatus': 'Notificado',
      'error': 'Erro',
      'retry': 'Tentar novamente',
      'loading': 'Carregando...',
      'selectFromList': 'Selecione o Morador',
      'confirmDelete': 'Confirmar exclusão',
      'errorLoading': 'Erro ao carregar',
      'invalidPhone': 'Telefone inválido',
    },
  };

  String get(String key) {
    return _localizedValues[locale.languageCode]?[key] ??
        _localizedValues['pt']?[key] ??
        key;
  }
}
