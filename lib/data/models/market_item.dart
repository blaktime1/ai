class MarketItem {
  final String symbol;
  final String name;
  final double currentPrice;
  final double priceChangePercent24h;
  final double high24h;
  final double low24h;
  final double volume;
  final String? iconUrl;
  final String category; // Crypto, Commodity, Forex

  MarketItem({
    required this.symbol,
    required this.name,
    required this.currentPrice,
    required this.priceChangePercent24h,
    this.high24h = 0.0,
    this.low24h = 0.0,
    this.volume = 0.0,
    this.iconUrl,
    required this.category,
  });

  bool get isPositive => priceChangePercent24h >= 0;

  factory MarketItem.fromBinance24hr(Map<String, dynamic> json, {String? customName, String category = 'Crypto'}) {
    final rawSymbol = json['symbol'] ?? '';
    final name = customName ?? rawSymbol.replaceAll('USDT', '');
    return MarketItem(
      symbol: rawSymbol,
      name: name,
      currentPrice: double.tryParse(json['lastPrice']?.toString() ?? '0') ?? 0.0,
      priceChangePercent24h: double.tryParse(json['priceChangePercent']?.toString() ?? '0') ?? 0.0,
      high24h: double.tryParse(json['highPrice']?.toString() ?? '0') ?? 0.0,
      low24h: double.tryParse(json['lowPrice']?.toString() ?? '0') ?? 0.0,
      volume: double.tryParse(json['volume']?.toString() ?? '0') ?? 0.0,
      category: category,
    );
  }

  factory MarketItem.fromCoinGecko(Map<String, dynamic> json) {
    return MarketItem(
      symbol: (json['symbol'] ?? '').toString().toUpperCase() + 'USDT',
      name: json['name'] ?? '',
      currentPrice: (json['current_price'] is num) ? (json['current_price'] as num).toDouble() : 0.0,
      priceChangePercent24h: (json['price_change_percentage_24h'] is num) ? (json['price_change_percentage_24h'] as num).toDouble() : 0.0,
      high24h: (json['high_24h'] is num) ? (json['high_24h'] as num).toDouble() : 0.0,
      low24h: (json['low_24h'] is num) ? (json['low_24h'] as num).toDouble() : 0.0,
      volume: (json['total_volume'] is num) ? (json['total_volume'] as num).toDouble() : 0.0,
      iconUrl: json['image'],
      category: 'Crypto',
    );
  }

  factory MarketItem.fromYahoo(String symbol, String displayName, String category, Map<String, dynamic> meta) {
    final regularMarketPrice = meta['regularMarketPrice'] ?? 0.0;
    final chartPreviousClose = meta['chartPreviousClose'] ?? regularMarketPrice;
    double changePct = 0.0;
    if (chartPreviousClose != 0) {
      changePct = ((regularMarketPrice - chartPreviousClose) / chartPreviousClose) * 100;
    }

    return MarketItem(
      symbol: symbol,
      name: displayName,
      currentPrice: (regularMarketPrice is num) ? regularMarketPrice.toDouble() : 0.0,
      priceChangePercent24h: changePct,
      high24h: (meta['regularMarketDayHigh'] is num) ? (meta['regularMarketDayHigh'] as num).toDouble() : 0.0,
      low24h: (meta['regularMarketDayLow'] is num) ? (meta['regularMarketDayLow'] as num).toDouble() : 0.0,
      volume: 0.0,
      category: category,
    );
  }
}
