class Config {
  static const delay = int.fromEnvironment('MOCK_MS', defaultValue: 1200);
  static const failure = bool.fromEnvironment('SERVER_DOWN');
  static const timeout = bool.fromEnvironment('TIMEOUT');
  static const urgent = bool.fromEnvironment('URGENT');
  static const slow = bool.fromEnvironment('DELAY_ADVICE');
  static const requirePhoto = bool.fromEnvironment('PHOTO_REQUIRED');
  static const mock = bool.fromEnvironment('USE_MOCK');
  static const configured = String.fromEnvironment('FARM_API');
  static String get endpoint =>
      configured.isEmpty ? 'http://10.0.2.2:8765' : configured;
  static String get webEndpoint =>
      configured.isEmpty ? Uri.base.origin : configured;
}
