class AppConfig {
  /// Laptop ki IP: backend terminal mein "Use on your phone: http://..." wali line.
  /// Router restart ke baad IP badal sakti hai, tab yahan update karein.
  static const String baseUrl = 'http://192.168.143.31:5000/api';
  static const String appName = 'HayatIQ';

  /// Server address without the /api suffix (used for file URLs).
  static String get origin => baseUrl.endsWith('/api')
      ? baseUrl.substring(0, baseUrl.length - 4)
      : baseUrl;
}
