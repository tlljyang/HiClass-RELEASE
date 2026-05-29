class AiConfig {
  final String apiUrl;
  final String apiKey;
  final String model;
  final String searXngUrl;
  final int maxResults;

  const AiConfig({
    this.apiUrl = '',
    this.apiKey = '',
    this.model = '',
    this.searXngUrl = '',
    this.maxResults = 10,
  });

  static const AiConfig instance = AiConfig(
    apiUrl: 'https://ark.cn-beijing.volces.com/api/v3/responses',
    apiKey: '',
    model: '',
    searXngUrl: 'http://alist.tlljyang.pp.ua:4561/search',
    maxResults: 10,
  );

  static AiConfig load() => instance;
}
