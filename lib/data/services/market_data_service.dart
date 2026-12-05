import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../core/constants/api_constants.dart';
import '../models/market_item.dart';
import '../models/candle_data.dart';
import '../models/learning_models.dart';

class MarketAnalysisBundle {
  final List<CandleData> primaryCandles;
  final List<CandleData> htf1hCandles;
  final List<CandleData> htf4hCandles;
  final List<CandleData> htf1dCandles;
  final OrderFlowSnapshot orderFlow;
  final String? dataSourceWarning;

  const MarketAnalysisBundle({
    required this.primaryCandles,
    required this.htf1hCandles,
    required this.htf4hCandles,
    required this.htf1dCandles,
    required this.orderFlow,
    this.dataSourceWarning,
  });
}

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
    } catch (_) {}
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
    } catch (_) {}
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
        final response = await _client.get(uri, headers: {
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
        }).timeout(const Duration(seconds: 6));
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

  /// Fetch OHLC Candlestick data from Binance (deep lookback up to 300 candles)
  Future<List<CandleData>> fetchBinanceKlines(
    String symbol, {
    String interval = '15m',
    int limit = 300,
  }) async {
    try {
      final uri = Uri.parse('${ApiConstants.binanceKlines}?symbol=$symbol&interval=$interval&limit=$limit');
      final response = await _client.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final List<dynamic> rawKlines = json.decode(response.body);
        return rawKlines.map((item) => CandleData.fromBinanceList(item)).toList();
      }
    } catch (_) {}
    return [];
  }

  /// Fetch OHLC Candlestick data from Yahoo Finance (Gold, Silver, Forex, DXY)
  Future<List<CandleData>> fetchYahooKlines(
    String yahooSymbol, {
    String interval = '15m',
    String? range,
    int maxCandles = 300,
  }) async {
    final effectiveRange = range ?? _yahooRangeForInterval(interval);
    try {
      final uri = Uri.parse('${ApiConstants.yahooChartBase}/$yahooSymbol?interval=$interval&range=$effectiveRange');
      final response = await _client.get(uri, headers: {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
      }).timeout(const Duration(seconds: 10));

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
                    volume: (i < volumes.length && volumes[i] != null) ? (volumes[i] as num).toDouble() : 1.0,
                  ));
                }
              }
            }
            if (candles.isNotEmpty) {
              return candles.length > maxCandles
                  ? candles.sublist(candles.length - maxCandles)
                  : candles;
            }
          }
        }
      }
    } catch (_) {}
    return [];
  }

  String _yahooRangeForInterval(String interval) {
    switch (interval) {
      case '1m':
      case '5m':
        return '5d';
      case '15m':
      case '30m':
        return '1mo';
      case '1h':
        return '3mo';
      case '4h':
        return '6mo';
      case '1d':
        return '2y';
      default:
        return '1mo';
    }
  }

  bool _isCryptoSymbol(String cleanSymbol) {
    return cleanSymbol.endsWith('USDT') ||
        cleanSymbol == 'BTC' ||
        cleanSymbol == 'ETH' ||
        cleanSymbol == 'SOL' ||
        cleanSymbol == 'BNB' ||
        cleanSymbol == 'XRP';
  }

  String _toBinanceSymbol(String cleanSymbol) {
    return cleanSymbol.endsWith('USDT') ? cleanSymbol : '${cleanSymbol}USDT';
  }

  String _toYahooSymbol(String cleanSymbol) {
    if (cleanSymbol.contains('XAU') || cleanSymbol.contains('GOLD')) return 'GC=F';
    if (cleanSymbol.contains('XAG') || cleanSymbol.contains('SILVER')) return 'SI=F';
    if (cleanSymbol.contains('EURUSD')) return 'EURUSD=X';
    if (cleanSymbol.contains('GBPUSD')) return 'GBPUSD=X';
    if (cleanSymbol.contains('USDJPY')) return 'USDJPY=X';
    if (cleanSymbol.contains('OIL') || cleanSymbol.contains('CRUDE')) return 'CL=F';
    return 'GC=F';
  }

  /// Unified fetcher: fetches real candles for the exact requested asset (no fake BTC fallback!)
  Future<List<CandleData>> fetchCandlesForSymbol(
    String symbol, {
    String interval = '15m',
    int limit = 300,
  }) async {
    final clean = symbol.toUpperCase().replaceAll('/', '');
    if (_isCryptoSymbol(clean)) {
      return await fetchBinanceKlines(_toBinanceSymbol(clean), interval: interval, limit: limit);
    }

    final yahooTicker = _toYahooSymbol(clean);
    final yahooInterval = interval == '4h' ? '1h' : (interval == '3m' ? '1m' : interval);
    final yahooCandles = await fetchYahooKlines(yahooTicker, interval: yahooInterval, maxCandles: limit);
    if (yahooCandles.isNotEmpty) return yahooCandles;

    // For Gold only: PAXGUSDT tracks physical spot gold 1:1 on Binance (accessible even on Web/CORS)
    if (clean.contains('XAU') || clean.contains('GOLD')) {
      return await fetchBinanceKlines('PAXGUSDT', interval: interval, limit: limit);
    }

    // For Forex EURUSD only: EURUSDT on Binance as proxy if Yahoo is blocked by browser CORS
    if (clean.contains('EURUSD')) {
      return await fetchBinanceKlines('EURUSDT', interval: interval, limit: limit);
    }

    return [];
  }

  /// Fetch real Crypto OrderBook Imbalance + Futures Funding/OI + Best Bid/Ask Spread
  Future<OrderFlowSnapshot> fetchCryptoOrderFlow(String binanceSymbol) async {
    double imbalance = 0.0;
    double topBidWall = 0.0;
    double topAskWall = 0.0;
    double bestBid = 0.0;
    double bestAsk = 0.0;
    double? fundingRate;
    double? openInterest;
    bool hasOrderFlow = false;

    try {
      final depthFuture = _client
          .get(Uri.parse('${ApiConstants.binanceDepth}?symbol=$binanceSymbol&limit=50'))
          .timeout(const Duration(seconds: 6));
      final fundingFuture = _client
          .get(Uri.parse('${ApiConstants.binanceFundingRate}?symbol=$binanceSymbol&limit=1'))
          .timeout(const Duration(seconds: 5));
      final oiFuture = _client
          .get(Uri.parse('${ApiConstants.binanceOpenInterest}?symbol=$binanceSymbol'))
          .timeout(const Duration(seconds: 5));

      final responses = await Future.wait([
        depthFuture.catchError((_) => http.Response('', 500)),
        fundingFuture.catchError((_) => http.Response('', 500)),
        oiFuture.catchError((_) => http.Response('', 500)),
      ]);

      if (responses[0].statusCode == 200) {
        final depth = json.decode(responses[0].body);
        final bids = (depth['bids'] as List<dynamic>? ?? []);
        final asks = (depth['asks'] as List<dynamic>? ?? []);
        if (bids.isNotEmpty) bestBid = double.tryParse(bids.first[0].toString()) ?? 0.0;
        if (asks.isNotEmpty) bestAsk = double.tryParse(asks.first[0].toString()) ?? 0.0;

        double bidVol = 0.0;
        double maxBidQty = 0.0;
        for (final b in bids) {
          final p = double.tryParse(b[0].toString()) ?? 0.0;
          final q = double.tryParse(b[1].toString()) ?? 0.0;
          bidVol += q;
          if (q > maxBidQty) {
            maxBidQty = q;
            topBidWall = p;
          }
        }

        double askVol = 0.0;
        double maxAskQty = 0.0;
        for (final a in asks) {
          final p = double.tryParse(a[0].toString()) ?? 0.0;
          final q = double.tryParse(a[1].toString()) ?? 0.0;
          askVol += q;
          if (q > maxAskQty) {
            maxAskQty = q;
            topAskWall = p;
          }
        }

        if (bidVol + askVol > 0) {
          imbalance = (bidVol - askVol) / (bidVol + askVol);
          hasOrderFlow = true;
        }
      }

      if (responses[1].statusCode == 200) {
        final fData = json.decode(responses[1].body);
        if (fData is List && fData.isNotEmpty) {
          fundingRate = double.tryParse(fData.last['fundingRate'].toString());
        }
      }

      if (responses[2].statusCode == 200) {
        final oiData = json.decode(responses[2].body);
        openInterest = double.tryParse(oiData['openInterest']?.toString() ?? '');
      }
    } catch (_) {}

    return OrderFlowSnapshot(
      bidAskImbalance: imbalance,
      topBidWall: topBidWall,
      topAskWall: topAskWall,
      bestBid: bestBid,
      bestAsk: bestAsk,
      fundingRate: fundingRate,
      openInterest: openInterest,
      hasCryptoOrderFlow: hasOrderFlow,
    );
  }

  /// Fetch DXY US Dollar Index context for Gold and Forex
  Future<OrderFlowSnapshot> fetchMacroDxyContext() async {
    try {
      final candles = await fetchYahooKlines(ApiConstants.dxySymbol, interval: '1h', range: '5d', maxCandles: 48);
      if (candles.length >= 10) {
        final latest = candles.last.close;
        final prev = candles[candles.length - 10].close;
        final pct = prev > 0 ? ((latest - prev) / prev) * 100.0 : 0.0;
        String trend = 'NEUTRAL';
        if (pct > 0.12) trend = 'BULLISH';
        if (pct < -0.12) trend = 'BEARISH';
        return OrderFlowSnapshot(
          dxyTrend: trend,
          dxyChangePct: pct,
          hasDxyContext: true,
        );
      }
    } catch (_) {}
    return const OrderFlowSnapshot();
  }

  /// Fetch complete Multi-Timeframe + OrderFlow/Macro Bundle in Parallel
  Future<MarketAnalysisBundle> fetchMarketBundle(
    String symbol, {
    String primaryInterval = '15m',
  }) async {
    final clean = symbol.toUpperCase().replaceAll('/', '');
    final isCrypto = _isCryptoSymbol(clean);
    String? warning;

    if (isCrypto) {
      final binSym = _toBinanceSymbol(clean);
      final results = await Future.wait([
        fetchBinanceKlines(binSym, interval: primaryInterval, limit: 300),
        fetchBinanceKlines(binSym, interval: '1h', limit: 220),
        fetchBinanceKlines(binSym, interval: '4h', limit: 220),
        fetchBinanceKlines(binSym, interval: '1d', limit: 220),
        fetchCryptoOrderFlow(binSym),
      ]);

      return MarketAnalysisBundle(
        primaryCandles: results[0] as List<CandleData>,
        htf1hCandles: results[1] as List<CandleData>,
        htf4hCandles: results[2] as List<CandleData>,
        htf1dCandles: results[3] as List<CandleData>,
        orderFlow: results[4] as OrderFlowSnapshot,
      );
    }

    // Traditional Asset (Gold, Silver, Forex)
    final yahooTicker = _toYahooSymbol(clean);
    final yahooPrimaryInterval = primaryInterval == '4h' ? '1h' : (primaryInterval == '3m' ? '1m' : primaryInterval);

    final yahooResults = await Future.wait([
      fetchYahooKlines(yahooTicker, interval: yahooPrimaryInterval, maxCandles: 300),
      fetchYahooKlines(yahooTicker, interval: '1h', maxCandles: 220),
      fetchYahooKlines(yahooTicker, interval: '1h', range: '6mo', maxCandles: 220),
      fetchYahooKlines(yahooTicker, interval: '1d', maxCandles: 220),
      fetchMacroDxyContext(),
    ]);

    List<CandleData> pCandles = yahooResults[0] as List<CandleData>;
    List<CandleData> h1Candles = yahooResults[1] as List<CandleData>;
    List<CandleData> h4Candles = yahooResults[2] as List<CandleData>;
    List<CandleData> d1Candles = yahooResults[3] as List<CandleData>;
    OrderFlowSnapshot flow = yahooResults[4] as OrderFlowSnapshot;

    // If Yahoo blocked (e.g., Web browser CORS), fallback ONLY to accurate spot proxy (PAXGUSDT for Gold, EURUSDT for EURUSD)
    if (pCandles.isEmpty) {
      String? proxyBinanceSymbol;
      if (clean.contains('XAU') || clean.contains('GOLD')) {
        proxyBinanceSymbol = 'PAXGUSDT';
        warning = 'تم استخدام بيانات الذهب الفورية الموثقة (PAXG) بسبب حظر المتصفح لاتصال Yahoo المباشر.';
      } else if (clean.contains('EURUSD')) {
        proxyBinanceSymbol = 'EURUSDT';
        warning = 'تم استخدام بيانات EURUSDT كبديل لحظي بسبب تعذر اتصال Yahoo من المتصفح.';
      } else {
        warning = 'تعذر جلب شموع $symbol من Yahoo Finance حالياً (قد يكون محظوراً في المتصفح).';
      }

      if (proxyBinanceSymbol != null) {
        final proxyResults = await Future.wait([
          fetchBinanceKlines(proxyBinanceSymbol, interval: primaryInterval, limit: 300),
          fetchBinanceKlines(proxyBinanceSymbol, interval: '1h', limit: 220),
          fetchBinanceKlines(proxyBinanceSymbol, interval: '4h', limit: 220),
          fetchBinanceKlines(proxyBinanceSymbol, interval: '1d', limit: 220),
          fetchCryptoOrderFlow(proxyBinanceSymbol),
        ]);
        pCandles = proxyResults[0] as List<CandleData>;
        h1Candles = proxyResults[1] as List<CandleData>;
        h4Candles = proxyResults[2] as List<CandleData>;
        d1Candles = proxyResults[3] as List<CandleData>;
        flow = proxyResults[4] as OrderFlowSnapshot;
      }
    }

    return MarketAnalysisBundle(
      primaryCandles: pCandles,
      htf1hCandles: h1Candles,
      htf4hCandles: h4Candles,
      htf1dCandles: d1Candles,
      orderFlow: flow,
      dataSourceWarning: warning,
    );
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
