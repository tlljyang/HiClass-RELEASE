class AppConfig {
  static const String passphrase = 'DCN2026SECURE';
  static const String salt = 'DCN2026SALT';
  static const int pbkdf2Iterations = 310000;
  static const int keyLengthBits = 256;

  static const String defaultIp = '192.168.1.100';
  static const int defaultPort = 50000;
  static const int connectTimeoutMs = 5000;
  static const int requestTimeoutMs = 10000;

  static const int cacheTtlMs = 5 * 60 * 1000;

  static const int timetableStartHour = 8;
  static const int timetableEndHour = 22;
  static const List<String> days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'];
}
