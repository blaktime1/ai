import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../core/constants/api_constants.dart';
import '../models/market_item.dart';
import '../models/candle_data.dart';

class MarketDataService {
  final http.Client _client = http.Client();

  // Popular crypto symbols tracked on Binance
  static const List<String> popularCryptos = [
    'BTCUSDT',
    'ETHUSDT',
    'SOLUSDT',
    'BNBUSDT',
    'XRPUSDT',
    'ADAUSDT',
    'DOGEUSDT',
    'AVAXUSDT',
    'DOTUSDT',
    'LINKUSDT',
    'MATICUSDT',
    'SUIUSDT',
  ];

  /// Fetch 24hr ticker prices from Binance for a specific symbol
  Future<MarketItem?> fetchBinance24hr(String symbol) async {
    try {
      final uri = Uri.parse('${ApiConstants.binance24hr}?symbol=$symbol');
      final response = await _client.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return MarketItem.fromBinance24hr(data);
      }
    } catch (e) {
      // Fallback or error
    }
    return null;
  }

  /// Fetch batch 24hr tickers for popular cryptos
  Future<List<MarketItem>> fetchPopularCryptos() async {
    final List<MarketItem> items = [];
    try {
      final uri = Uri.parse(ApiConstants.binance24hr);
      final response = await _client.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final List<dynamic> allTickers = json.decode(response.body);
        final tickerMap = {for (var t in allTickers) t['symbol']: t};

        for (final sym in popularCryptos) {
          if (tickerMap.containsKey(sym)) {
            items.add(MarketItem.fromBinance24hr(tickerMap[sym]!));
          }
        }
      }
    } catch (e) {
      // On error, return whatever items or empty
    }
    return items;
  }

  /// Fetch top coins from CoinGecko
  Future<List<MarketItem>> fetchCoinGeckoMarkets() async {
    try {
      final uri = Uri.parse(ApiConstants.coinGeckoMarkets);
      final response = await _client.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data.map((json) => MarketItem.fromCoinGecko(json)).toList();
      }
    } catch (_) {}
    return [];
  }

  /// Fetch Commodities & Forex from Yahoo Finance
  Future<List<MarketItem>> fetchTraditionalAssets() async {
    final List<MarketItem> results = [];
    for (final asset in ApiConstants.traditionalAssets) {
      try {
        final symbol = asset['symbol']!;
        final name = asset['name']!;
        final category = asset['category']!;
        final uri = Uri.parse('${ApiConstants.yahooChartBase}/$symbol?interval=15m&range=1d');
        final response = await _client.get(uri).timeout(const Duration(seconds: 6));
        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          final result = data['chart']?['result']?[0];
          if (result != null && result['meta'] != null) {
            results.add(MarketItem.fromYahoo(symbol, name, category, result['meta']));
          }
        }
      } catch (_) {}
    }
    return results;
  }

  /// Fetch OHLC Candlestick data from Binance for Technical Analysis
  Future<List<CandleData>> fetchBinanceKlines(String symbol, {String interval = '15m', int limit = 30}) async {
    try {
      final uri = Uri.parse('${ApiConstants.binanceKlines}?symbol=$symbol&interval=$interval&limit=$limit');
      final response = await _client.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final List<dynamic> rawKlines = json.decode(response.body);
        return rawKlines.map((item) => CandleData.fromBinanceList(item)).toList();
      }
    } catch (_) {}
    return [];
  }

  /// Fetch OHLC Candlestick data from Yahoo Finance (Gold, Silver, Forex, Indices)
  Future<List<CandleData>> fetchYahooKlines(String yahooSymbol, {String interval = '15m', String range = '5d'}) async {
    try {
      final uri = Uri.parse('${ApiConstants.yahooChartBase}/$yahooSymbol?interval=$interval&range=$range');
      final response = await _client.get(uri, headers: {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
      }).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final result = data['chart']?['result']?[0];
        if (result != null) {
          final timestamps = (result['timestamp'] as List<dynamic>?) ?? [];
          final quotes = result['indicators']?['quote']?[0];
          if (quotes != null && timestamps.isNotEmpty) {
            final opens = quotes['open'] as List<dynamic>? ?? [];
            final highs = quotes['high'] as List<dynamic>? ?? [];
            final lows = quotes['low'] as List<dynamic>? ?? [];
            final closes = quotes['close'] as List<dynamic>? ?? [];
            final volumes = quotes['volume'] as List<dynamic>? ?? [];

            final List<CandleData> candles = [];
            for (int i = 0; i < timestamps.length; i++) {
              if (i < opens.length && i < highs.length && i < lows.length && i < closes.length) {
                final o = opens[i];
                final h = highs[i];
                final l = lows[i];
                final c = closes[i];
                if (o != null && h != null && l != null && c != null) {
                  candles.add(CandleData(
                    openTime: (timestamps[i] is int) ? (timestamps[i] * 1000) : 0,
                    open: (o as num).toDouble(),
                    high: (h as num).toDouble(),
                    low: (l as num).toDouble(),
                    close: (c as num).toDouble(),
                    volume: (i < volumes.length && volumes[i] != null) ? (volumes[i] as num).toDouble() : 0.0,
                  ));
                }
              }
            }
            if (candles.isNotEmpty) {
              return candles.length > 40 ? candles.sublist(candles.length - 40) : candles;
            }
          }
        }
      }
    } catch (_) {}
    return [];
  }

  /// Unified fetcher: intelligently determines data source (Binance vs Yahoo)
  Future<List<CandleData>> fetchCandlesForSymbol(String symbol, {String interval = '15m'}) async {
    final clean = symbol.toUpperCase().replaceAll('/', '');
    if (clean.endsWith('USDT') || clean == 'BTC' || clean == 'ETH' || clean == 'SOL') {
      final binanceSymbol = clean.endsWith('USDT') ? clean : '${clean}USDT';
      final candles = await fetchBinanceKlines(binanceSymbol, interval: interval, limit: 35);
      if (candles.isNotEmpty) return candles;
    }

    // Traditional & Commodities
    String yahooTicker = 'GC=F';
    if (clean.contains('XAU') || clean.contains('GOLD')) {
      yahooTicker = 'GC=F';
    } else if (clean.contains('XAG') || clean.contains('SILVER')) {
      yahooTicker = 'SI=F';
    } else if (clean.contains('EURUSD')) {
      yahooTicker = 'EURUSD=X';
    } else if (clean.contains('GBPUSD')) {
      yahooTicker = 'GBPUSD=X';
    } else if (clean.contains('OIL') || clean.contains('CRUDE')) {
      yahooTicker = 'CL=F';
    }

    final yahooCandles = await fetchYahooKlines(yahooTicker, interval: interval);
    if (yahooCandles.isNotEmpty) return yahooCandles;

    // Fallback to crypto if Yahoo fails
    return await fetchBinanceKlines('BTCUSDT', interval: interval, limit: 35);
  }

  /// Fetch currency exchange rates for Converter
  Future<Map<String, double>> fetchExchangeRates(String baseCurrency) async {
    try {
      final uri = Uri.parse('${ApiConstants.openExchangeRates}/$baseCurrency');
      final response = await _client.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final rates = data['rates'] as Map<String, dynamic>? ?? {};
        return rates.map((key, value) => MapEntry(key, (value is num) ? value.toDouble() : 0.0));
      }
    } catch (_) {}
    return {};
  }
}
