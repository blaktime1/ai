class ApiConstants {
  // Binance Spot & Futures Endpoints
  static const String binanceBase = 'https://api.binance.com/api/v3';
  static const String binanceKlines = '$binanceBase/klines';
  static const String binance24hr = '$binanceBase/ticker/24hr';
  static const String binancePrice = '$binanceBase/ticker/price';
  static const String binanceDepth = '$binanceBase/depth';

  static const String binanceFuturesBase = 'https://fapi.binance.com/fapi/v1';
  static const String binanceFundingRate = '$binanceFuturesBase/fundingRate';
  static const String binanceOpenInterest = '$binanceFuturesBase/openInterest';

  // CoinGecko Markets
  static const String coinGeckoMarkets = 
      'https://api.coingecko.com/api/v3/coins/markets?vs_currency=usd&order=market_cap_desc&per_page=100&page=1&sparkline=false';

  // Yahoo Finance Chart Endpoint
  static const String yahooChartBase = 'https://query1.finance.yahoo.com/v8/finance/chart';
  static const String dxySymbol = 'DX-Y.NYB';

  // Currency Exchange Rates
  static const String openExchangeRates = 'https://open.er-api.com/v6/latest';

  // OpenAI Endpoint
  static const String openAiCompletions = 'https://api.openai.com/v1/chat/completions';

  // Reverse-Engineered System Prompts
  static const String chartVisionSystemPrompt = 
      'Technical chart pattern recognition engine. Educational/research use only. Output must match the schema exactly.';

  static const String signalEngineSystemPrompt = 
      'Chart pattern engine. Base every value strictly on the OHLC data given — never invent a price outside its range. Output only JSON per schema.';

  static const String tradingChatSystemPrompt = 
      'Expert trading assistant: technical analysis, chart patterns, risk management, strategy. Be concise and practical. Educational purposes only.';

  // Default Tracked Commodities and Forex
  static const List<Map<String, String>> traditionalAssets = [
    {'symbol': 'GC=F', 'name': 'Gold (XAU/USD)', 'category': 'Commodity', 'displaySymbol': 'XAU/USD'},
    {'symbol': 'SI=F', 'name': 'Silver (XAG/USD)', 'category': 'Commodity', 'displaySymbol': 'XAG/USD'},
    {'symbol': 'EURUSD=X', 'name': 'EUR / USD', 'category': 'Forex', 'displaySymbol': 'EUR/USD'},
    {'symbol': 'GBPUSD=X', 'name': 'GBP / USD', 'category': 'Forex', 'displaySymbol': 'GBP/USD'},
    {'symbol': 'USDJPY=X', 'name': 'USD / JPY', 'category': 'Forex', 'displaySymbol': 'USD/JPY'},
  ];
}
