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
  Future<List<CandleData>> fetchBinanceKlines(String symbol, {String interval = '15m', int limit = 12}) async {
    try {
      final uri = Uri.parse('${ApiConstants.binanceKlines}?symbol=$symbol&interval=$interval&limit=$limit');
      final response = await _client.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final List<dynamic> rawKlines = json.decode(response.body);
        return rawKlines.map((item) => CandleData.fromBinanceList(item)).toList();
      }
    } catch (e) {
      // Return empty list
    }
    return [];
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
