import 'package:package_info_plus/package_info_plus.dart';

/// Versão real do app, lida do pubspec em tempo de execução — fonte
/// única de verdade, usada na barra lateral e na tela de Ajustes.
/// Antes havia uma constante manual aqui, que ficou parada em 1.0.5+6
/// enquanto o pubspec já estava em 1.0.10+11 (e Ajustes tinha outra
/// versão fixa no código, v1.0.1). Por isso nenhuma das duas telas
/// acompanhava a versão do app.
Future<String>? _cachedVersion;

Future<String> getAppVersion() {
  _cachedVersion ??= PackageInfo.fromPlatform().then(
        (info) => 'v${info.version}+${info.buildNumber}',
        onError: (_) => 'v$kFallbackAppVersion',
      );
  return _cachedVersion!;
}

/// Último recurso se a leitura da plataforma falhar. Manter igual à
/// versão do pubspec.
const String kFallbackAppVersion = '1.0.12+13';
