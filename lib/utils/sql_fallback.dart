import 'package:supabase_flutter/supabase_flutter.dart';

/// Erro claro de SQL pendente: a função (ou coluna) ainda não existe
/// no Supabase porque a migration não foi rodada. O [toString] é
/// idêntico ao do `Exception('Falta rodar o SQL novo...')` que cada
/// site lançava antes — as telas exibem `e.toString()` sem o
/// prefixo `Exception: `, então a mensagem na tela não muda.
class MissingSqlException implements Exception {
  final String functionName;

  const MissingSqlException(this.functionName);

  @override
  String toString() =>
      'Exception: Falta rodar o SQL novo no Supabase (função $functionName).';
}

/// Um só lugar para o padrão "a migration pode não ter rodado ainda",
/// antes re-implementado em ~9 sites (cada um com o seu
/// `e.message.contains('<fn>')`). Cada fallback continua declarado
/// no call site — aqui só mora a detecção e a mensagem.
///
/// Quando os SQLs 012–016 estiverem todos rodados, os fallbacks
/// viram código morto em exatamente um lugar: nestes métodos.
class SqlFallback {
  SqlFallback._();

  /// A exceção de SQL pendente para [fn], com a mensagem que os
  /// sites já usavam.
  static MissingSqlException missingSql(String fn) =>
      MissingSqlException(fn);

  /// true quando [error] é o erro de "função/coluna não existe"
  /// para [token]: na [PostgrestException] olha só [message]
  /// (o padrão que o resto do app já usava); em qualquer outro
  /// erro olha o [toString] (o padrão que `allocateCodigo` já
  /// usava). Qualquer outro erro devolve false e é relançado.
  static bool isMissing(Object error, String token) {
    if (error is PostgrestException) {
      return error.message.contains(token);
    }
    return error.toString().contains(token);
  }

  /// Roda [operation]; se ela falhar com o erro de "não existe"
  /// para [missingToken], roda [fallback] no lugar. Qualquer outro
  /// erro é relançado sem tocar no fallback.
  ///
  /// [fallbackOnAnyError] reproduz os sites cujo fallback antigo
  /// era `catch (_)` sem checar o erro (ex.:
  /// `getPackageCountsByResident` conta no cliente para qualquer
  /// falha da RPC): com ele, qualquer erro cai no fallback.
  static Future<T> runOrFallback<T>({
    required Future<T> Function() operation,
    required String missingToken,
    required Future<T> Function() fallback,
    bool fallbackOnAnyError = false,
  }) async {
    try {
      return await operation();
    } catch (e) {
      if (fallbackOnAnyError || isMissing(e, missingToken)) {
        return await fallback();
      }
      rethrow;
    }
  }

  /// Chama a RPC [fn] e traduz "função não existe" para o erro
  /// claro de SQL pendente (o mesmo padrão do `DeliveryService._rpc`
  /// antigo). Qualquer outro erro é relançado como veio.
  static Future<dynamic> rpc(
    SupabaseClient client,
    String fn,
    Map<String, dynamic> params,
  ) {
    return runOrFallback<dynamic>(
      operation: () => client.rpc(fn, params: params),
      missingToken: fn,
      fallback: () async {
        throw MissingSqlException(fn);
      },
    );
  }
}
