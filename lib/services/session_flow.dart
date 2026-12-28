import 'package:flutter/material.dart';

import 'auth_service.dart';
import 'role_service.dart';
import 'session_service.dart';
import 'supabase_service.dart';

/// Um só fluxo de saída / fim de turno (F12): a confirmação, a
/// limpeza de cache, o signOut e a volta para o login viviam em
/// três cópias (drawer do MainScreen, "Encerrar turno" da Home e
/// "Sair da Conta" dos Ajustes), e a expiração de turno em outras
/// duas (MainScreen ao voltar do fundo e Splash na entrada).
///
/// As três saídas fazem os MESMOS passos, nesta ordem: limpar o
/// cache do condomínio, limpar o papel em cache, deslogar e ir
/// para '/auth'. O `AuthService.signOut()` já limpa o papel e a
/// sessão por turno por conta própria — o `RoleService().clear()`
/// explícito aqui é uma duplicata inofensiva, mantida para que o
/// fluxo não dependa desse detalhe interno do signOut.
///
/// O texto do diálogo continua sendo de cada tela: título,
/// conteúdo e rótulo do botão de confirmação chegam por parâmetro.
/// O estilo dos botões também (o "Sair" do drawer e dos Ajustes é
/// destrutivo; o "Encerrar turno" da Home usa o estilo padrão).
class SessionFlow {
  SessionFlow._();

  /// Diálogo de confirmação de saída. Devolve true só quando o
  /// usuário confirma.
  static Future<bool> _confirm({
    required BuildContext context,
    required String title,
    required String content,
    required String confirmLabel,
    ButtonStyle? confirmStyle,
    ButtonStyle? cancelStyle,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            style: cancelStyle,
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: confirmStyle,
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  /// Passos comuns às três saídas, depois da confirmação:
  /// limpar o cache do condomínio, limpar o papel em cache,
  /// deslogar e ir para '/auth'. Devolve true se a saída
  /// aconteceu.
  static Future<bool> _signOutAfterConfirm({
    required BuildContext context,
    required String title,
    required String content,
    required String confirmLabel,
    ButtonStyle? confirmStyle,
    ButtonStyle? cancelStyle,
  }) async {
    if (!await _confirm(
      context: context,
      title: title,
      content: content,
      confirmLabel: confirmLabel,
      confirmStyle: confirmStyle,
      cancelStyle: cancelStyle,
    )) {
      return false;
    }
    if (!context.mounted) return false;
    SupabaseService().clearCondominiumCache();
    RoleService().clear();
    await AuthService().signOut();
    if (!context.mounted) return false;
    Navigator.of(context).pushNamedAndRemoveUntil('/auth', (route) => false);
    return true;
  }

  /// "Sair da conta" (drawer do MainScreen e Ajustes): confirma,
  /// limpa os caches, desloga e volta para o login.
  static Future<bool> logout(
    BuildContext context, {
    required String title,
    required String content,
    String confirmLabel = 'Sair',
    ButtonStyle? confirmStyle,
    ButtonStyle? cancelStyle,
  }) {
    return _signOutAfterConfirm(
      context: context,
      title: title,
      content: content,
      confirmLabel: confirmLabel,
      confirmStyle: confirmStyle,
      cancelStyle: cancelStyle,
    );
  }

  /// "Encerrar turno" (Home): os mesmos passos do logout, com o
  /// texto do turno. Mesma ação do "Sair da conta" do drawer.
  static Future<bool> endShift(
    BuildContext context, {
    required String title,
    required String content,
    String confirmLabel = 'Encerrar turno',
    ButtonStyle? confirmStyle,
    ButtonStyle? cancelStyle,
  }) {
    return _signOutAfterConfirm(
      context: context,
      title: title,
      content: content,
      confirmLabel: confirmLabel,
      confirmStyle: confirmStyle,
      cancelStyle: cancelStyle,
    );
  }

  /// Turno expirado: desloga e volta para o login com o motivo.
  /// Sem diálogo — a expiração não pede confirmação.
  ///
  /// [clearStack] true empilha '/auth' limpando a pilha (volta do
  /// fundo no MainScreen); false só substitui a rota atual
  /// (Splash na entrada). Quem chama segura a trava contra
  /// verificações concorrentes (o `_checkingShift` do MainScreen):
  /// este método não trava nada sozinho, para não haver
  /// double-logout.
  static Future<void> handleShiftExpired(
    BuildContext context, {
    bool clearStack = false,
  }) async {
    await AuthService().signOut();
    if (!context.mounted) return;
    final message = await SessionService().shiftEndedMessageText();
    if (!context.mounted) return;
    if (clearStack) {
      Navigator.of(context).pushNamedAndRemoveUntil(
        '/auth',
        (route) => false,
        arguments: message,
      );
    } else {
      Navigator.of(context).pushReplacementNamed(
        '/auth',
        arguments: message,
      );
    }
  }
}
