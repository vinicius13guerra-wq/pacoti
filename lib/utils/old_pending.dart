import '../models/package.dart';
import 'app_datetime.dart';

/// Pendência antiga (Zeigarnik, item 16): encomenda com status
/// 'recebido' cuja data de recebimento é de 7+ dias atrás.
///
/// A regra vive aqui, uma só vez, e os dois consumidores usam a
/// mesma: a Home conta no servidor (`PackageFilters(dateTo:
/// cutoff())` + status recebido) e o Rastreio filtra no cliente
/// ([isOld]) quando o card Pendências pede o filtro "7+ dias".
/// Os dois concordam porque o corte do cliente usa o mesmo
/// instante exclusivo que o `getPackages` usa com `lt` para o
/// `dateTo`: o fim do dia do corte ([AppDateTime.dayAfterUtc]).
class OldPending {
  OldPending._();

  /// Dias de parada para contar como antiga.
  static const int days = 7;

  /// Corte para o filtro de servidor: recebidas até o fim do dia
  /// do corte (inclusive) — a mesma conta que a Home fazia inline
  /// com `_oldPendingDays`.
  static DateTime cutoff([DateTime? now]) =>
      (now ?? DateTime.now()).subtract(const Duration(days: days));

  /// Predicado no cliente: pendente E recebida até o fim do dia
  /// do corte. `receivedAt` é UTC (timestamptz) e o fim exclusivo
  /// é a meia-noite local do dia seguinte em UTC — comparação por
  /// instante, sem depender do fuso do aparelho.
  static bool isOld(Package pkg, [DateTime? now]) {
    if (!pkg.status.isPending) return false;
    return pkg.receivedAt.isBefore(AppDateTime.dayAfterUtc(cutoff(now)));
  }
}
