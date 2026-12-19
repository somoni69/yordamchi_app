/// Окружение приложения. URL API задаётся через `--dart-define=API_URL=...`.
class Env {
  Env._();

  static const String _apiUrlRaw = String.fromEnvironment('API_URL', defaultValue: 'https://api-production-8e9ad4cf.up.railway.app');

  /// Хост API без завершающего слэша, напр. `https://api.example.com`.
  static String get apiUrl => _apiUrlRaw.endsWith('/') ? _apiUrlRaw.substring(0, _apiUrlRaw.length - 1) : _apiUrlRaw;

  /// База REST: `{API_URL}/api`.
  static String get apiBase => '$apiUrl/api';

  /// Socket.IO namespace покупателя.
  static String get socketUrl => '$apiUrl/client';

  /// Debug-сборка (показываем devCode OTP и т.п.).
  static const bool isDebug = bool.fromEnvironment('dart.vm.product') == false;
}

/// Константы домена.
class AppConst {
  AppConst._();

  static const int listTextMax = 5000;
  static const int listCommentMax = 500;
  static const int listPhotosMax = 10;
  static const int addressesMax = 10;
  static const int otpCodeLength = 4;

  /// Шаг/минимум количества для весового товара.
  static const double weightedStep = 0.5;
  static const double weightedMin = 0.5;
  static const double pieceStep = 1;
  static const double pieceMin = 1;

  /// Поллинг экрана заказа (сек): пока собирают / в остальное время.
  static const int pollActiveSeconds = 15;
  static const int pollIdleSeconds = 60;

  static const Duration socketReconnectDelay = Duration(seconds: 3);
}
