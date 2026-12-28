import 'package:intl/intl.dart';

/// Vocabulário único de data/hora do app (F3).
///
/// Regras:
/// - Toda escrita em coluna timestamptz usa [nowUtcIso] (ou [nowUtc]):
///   o instante guardado é UTC com 'Z', o mesmo que
///   `DateTime.now().toUtc().toIso8601String()` produzia antes.
/// - Todo limite de dia de filtro/relatório usa [dayStartUtc] /
///   [dayAfterUtc]: meia-noite LOCAL do dia, convertida para UTC —
///   o mesmo instante que `DateTime(y, m, d).toUtc()` /
///   `DateTime(y, m, d + 1).toUtc()` produziam antes.
/// - Toda exibição passa por [formatDateTime] (ou [formatDate] /
///   [formatTime], que são as suas peças): este é o ÚNICO lugar do
///   app que chama `.toLocal()` para exibir.
class AppDateTime {
  AppDateTime._();

  /// O instante atual em UTC, como string ISO (com 'Z'), pronto
  /// para escrever numa coluna timestamptz.
  static String nowUtcIso() => DateTime.now().toUtc().toIso8601String();

  /// O instante atual em UTC.
  static DateTime nowUtc() => DateTime.now().toUtc();

  /// Um instante qualquer em UTC, como string ISO (com 'Z') —
  /// o mesmo que `dt.toUtc().toIso8601String()` produzia antes.
  static String? toUtcIso(DateTime? dt) => dt?.toUtc().toIso8601String();

  /// Meia-noite LOCAL do dia, em UTC — início do dia para filtros
  /// e relatórios.
  static DateTime dayStartUtc(DateTime day) =>
      DateTime(day.year, day.month, day.day).toUtc();

  /// Meia-noite LOCAL do dia seguinte, em UTC — fim exclusivo do
  /// dia para filtros e relatórios (usa-se com `lt`).
  static DateTime dayAfterUtc(DateTime day) =>
      DateTime(day.year, day.month, day.day + 1).toUtc();

  /// Exibição local `dd/MM/yyyy HH:mm`.
  static String formatDateTime(DateTime dt) =>
      DateFormat('dd/MM/yyyy HH:mm').format(dt.toLocal());

  /// Exibição local `dd/MM/yyyy`.
  static String formatDate(DateTime dt) =>
      DateFormat('dd/MM/yyyy').format(dt.toLocal());

  /// Exibição local `HH:mm`.
  static String formatTime(DateTime dt) =>
      DateFormat('HH:mm').format(dt.toLocal());
}
