import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/candle_data.dart';
import '../models/learning_models.dart';

class AggTradeSample {
  final double qty;
  final bool isMarketBuy;
  const AggTradeSample(this.qty, this.isMarketBuy);
}

class LiveTickSnapshot {
  final String symbol;
  final double lastPrice;
  final double bestBid;
  final double bestAsk;
  final double buyVolume;
  final double sellVolume;
  final CandleData? liveCandle;
  final bool candleJustClosed;
  final bool isConnected;
  final int updatedAtMs;
  final int tradesSampled;

  const LiveTickSnapshot({
    required this.symbol,
    this.lastPrice = 0.0,
    this.bestBid = 0.0,
    this.bestAsk = 0.0,
    this.buyVolume = 0.0,
    this.sellVolume = 0.0,
    this.liveCandle,
    this.candleJustClosed = false,
    this.isConnected = false,
    this.updatedAtMs = 0,
    this.tradesSampled = 0,
  });

  double get cvdDelta => buyVolume - sellVolume;

  double get cvdImbalance {
    final total = buyVolume + sellVolume;
    if (total <= 0) return 0.0;
    return ((buyVolume - sellVolume) / total).clamp(-1.0, 1.0);
  }

  double get spreadPercent {
    if (bestBid <= 0 || bestAsk <= 0 || bestAsk < bestBid) return 0.0;
    return ((bestAsk - bestBid) / bestAsk) * 100.0;
  }

  LiveTickSnapshot copyWith({
    String? symbol,
    double? lastPrice,
    double? bestBid,
    double? bestAsk,
    double? buyVolume,
    double? sellVolume,
    CandleData? liveCandle,
    bool? candleJustClosed,
    bool? isConnected,
    int? updatedAtMs,
    int? tradesSampled,
  }) {
    return LiveTickSnapshot(
      symbol: symbol ?? this.symbol,
      lastPrice: lastPrice ?? this.lastPrice,
      bestBid: bestBid ?? this.bestBid,
      bestAsk: bestAsk ?? this.bestAsk,
      buyVolume: buyVolume ?? this.buyVolume,
      sellVolume: sellVolume ?? this.sellVolume,
      liveCandle: liveCandle ?? this.liveCandle,
      candleJustClosed: candleJustClosed ?? this.candleJustClosed,
      isConnected: isConnected ?? this.isConnected,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      tradesSampled: tradesSampled ?? this.tradesSampled,
    );
  }

  OrderFlowSnapshot toOrderFlowSnapshot({OrderFlowSnapshot? base}) {
    final hasCvd = (buyVolume + sellVolume) > 0;
    return OrderFlowSnapshot(
      bidAskImbalance: hasCvd ? cvdImbalance : (base?.bidAskImbalance ?? 0.0),
      topBidWall: base?.topBidWall ?? bestBid,
      topAskWall: base?.topAskWall ?? bestAsk,
      bestBid: bestBid > 0 ? bestBid : (base?.bestBid ?? 0.0),
      bestAsk: bestAsk > 0 ? bestAsk : (base?.bestAsk ?? 0.0),
      fundingRate: base?.fundingRate,
      openInterest: base?.openInterest,
      dxyTrend: base?.dxyTrend ?? 'NEUTRAL',
      dxyChangePct: base?.dxyChangePct ?? 0.0,
      hasCryptoOrderFlow: hasCvd || (base?.hasCryptoOrderFlow ?? false),
      hasDxyContext: base?.hasDxyContext ?? false,
    );
  }
}

class BinanceSocketService {
  static const int _maxCvdSamples = 250;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _reconnectTimer;
  final StreamController<LiveTickSnapshot> _controller =
      StreamController<LiveTickSnapshot>.broadcast();
  final Queue<AggTradeSample> _cvdWindow = Queue<AggTradeSample>();

  String _activeSymbol = '';
  String _activeInterval = '5m';
  bool _manualDisconnect = false;
  int _reconnectAttempt = 0;
  LiveTickSnapshot? _snapshot;

  Stream<LiveTickSnapshot> get stream => _controller.stream;
  LiveTickSnapshot? get currentSnapshot => _snapshot;
  bool get isConnected => _snapshot?.isConnected ?? false;
  String get activeSymbol => _activeSymbol;

  /// Map supported Binance crypto pairs to lowercase WebSocket stream symbols.
  /// Returns null for traditional assets (XAUUSD, EURUSD) which do not stream on Binance.
  static String? streamSymbolFor(String symbol) {
    final clean = symbol.toUpperCase().replaceAll('/', '').trim();
    if (clean.endsWith('USDT') && !clean.contains('=')) {
      return clean.toLowerCase();
    }
    return null;
  }

  static bool supportsLiveSocket(String symbol) => streamSymbolFor(symbol) != null;

  /// Pure parser for combined or direct Binance WebSocket JSON frames
  static LiveTickSnapshot? applyStreamPayload(
    Map<String, dynamic> raw,
    LiveTickSnapshot current, {
    Queue<AggTradeSample>? cvdWindow,
  }) {
    final payload = (raw['data'] is Map<String, dynamic>)
        ? (raw['data'] as Map<String, dynamic>)
        : raw;

    final String? eventType = payload['e']?.toString();
    final int nowMs = DateTime.now().millisecondsSinceEpoch;

    // 1. @kline_<tf>
    if (eventType == 'kline' && payload['k'] is Map<String, dynamic>) {
      final k = payload['k'] as Map<String, dynamic>;
      final openTime = (k['t'] as num?)?.toInt() ?? nowMs;
      final o = double.tryParse(k['o']?.toString() ?? '') ?? 0.0;
      final h = double.tryParse(k['h']?.toString() ?? '') ?? 0.0;
      final l = double.tryParse(k['l']?.toString() ?? '') ?? 0.0;
      final c = double.tryParse(k['c']?.toString() ?? '') ?? 0.0;
      final v = double.tryParse(k['v']?.toString() ?? '') ?? 0.0;
      final isClosed = k['x'] == true;

      if (c <= 0) return null;
      return current.copyWith(
        lastPrice: c,
        liveCandle: CandleData(
          openTime: openTime,
          open: o,
          high: h,
          low: l,
          close: c,
          volume: v,
        ),
        candleJustClosed: isClosed,
        isConnected: true,
        updatedAtMs: nowMs,
      );
    }

    // 2. @aggTrade (real-time aggressor market buy vs market sell CVD)
    if (eventType == 'aggTrade') {
      final p = double.tryParse(payload['p']?.toString() ?? '') ?? 0.0;
      final q = double.tryParse(payload['q']?.toString() ?? '') ?? 0.0;
      final isBuyerMaker = payload['m'] == true;
      final isMarketBuy = !isBuyerMaker;

      if (p <= 0 || q <= 0) return null;

      double buyVol = current.buyVolume;
      double sellVol = current.sellVolume;
      int sampleCount = current.tradesSampled + 1;

      if (cvdWindow != null) {
        cvdWindow.add(AggTradeSample(q, isMarketBuy));
        if (cvdWindow.length > _maxCvdSamples) {
          cvdWindow.removeFirst();
        }
        buyVol = 0.0;
        sellVol = 0.0;
        for (final s in cvdWindow) {
          if (s.isMarketBuy) {
            buyVol += s.qty;
          } else {
            sellVol += s.qty;
          }
        }
        sampleCount = cvdWindow.length;
      } else {
        if (isMarketBuy) {
          buyVol += q;
        } else {
          sellVol += q;
        }
      }

      return current.copyWith(
        lastPrice: p,
        buyVolume: buyVol,
        sellVolume: sellVol,
        candleJustClosed: false,
        isConnected: true,
        updatedAtMs: nowMs,
        tradesSampled: sampleCount,
      );
    }

    // 3. @bookTicker (live Best Bid / Best Ask for zero-lag spread monitoring)
    if (payload.containsKey('b') && payload.containsKey('a')) {
      final bid = double.tryParse(payload['b']?.toString() ?? '') ?? 0.0;
      final ask = double.tryParse(payload['a']?.toString() ?? '') ?? 0.0;
      if (bid <= 0 || ask <= 0) return null;
      final mid = (bid + ask) / 2.0;

      return current.copyWith(
        bestBid: bid,
        bestAsk: ask,
        lastPrice: current.lastPrice > 0 ? current.lastPrice : mid,
        candleJustClosed: false,
        isConnected: true,
        updatedAtMs: nowMs,
      );
    }

    return null;
  }

  /// Open a multiplexed Binance WebSocket stream (@kline + @aggTrade + @bookTicker)
  Future<bool> connect(
    String symbol, {
    String interval = '5m',
  }) async {
    final streamSym = streamSymbolFor(symbol);
    final cleanTf = interval.toLowerCase().trim();
    if (streamSym == null) {
      await disconnect();
      return false;
    }

    // Skip reconnect if already listening to identical symbol + interval
    if (_channel != null &&
        _activeSymbol == symbol.toUpperCase() &&
        _activeInterval == cleanTf &&
        !_manualDisconnect) {
      return true;
    }

    await disconnect();
    _manualDisconnect = false;
    _activeSymbol = symbol.toUpperCase().replaceAll('/', '').trim();
    _activeInterval = cleanTf;
    _cvdWindow.clear();
    _snapshot = LiveTickSnapshot(
      symbol: _activeSymbol,
      isConnected: false,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );

    return _openSocket();
  }

  Future<bool> _openSocket() async {
    final streamSym = streamSymbolFor(_activeSymbol);
    if (streamSym == null || _manualDisconnect) return false;

    final tf = _normalizeInterval(_activeInterval);
    final streams = '$streamSym@kline_$tf/$streamSym@aggTrade/$streamSym@bookTicker';
    final uri = Uri.parse('wss://stream.binance.com:9443/stream?streams=$streams');

    try {
      _channel = WebSocketChannel.connect(uri);
      await _channel!.ready.timeout(const Duration(seconds: 6));
      _reconnectAttempt = 0;

      if (_snapshot != null) {
        _snapshot = _snapshot!.copyWith(isConnected: true);
        _controller.add(_snapshot!);
      }

      _sub = _channel!.stream.listen(
        (dynamic rawMsg) {
          if (rawMsg is! String) return;
          try {
            final decoded = jsonDecode(rawMsg);
            if (decoded is! Map<String, dynamic> || _snapshot == null) return;
            final updated = applyStreamPayload(
              decoded,
              _snapshot!,
              cvdWindow: _cvdWindow,
            );
            if (updated != null) {
              _snapshot = updated;
              _controller.add(updated);
            }
          } catch (_) {}
        },
        onError: (_) => _scheduleReconnect(),
        onDone: () => _scheduleReconnect(),
        cancelOnError: false,
      );
      return true;
    } catch (_) {
      _scheduleReconnect();
      return false;
    }
  }

  void _scheduleReconnect() {
    if (_manualDisconnect || _activeSymbol.isEmpty) return;
    if (_snapshot != null && _snapshot!.isConnected) {
      _snapshot = _snapshot!.copyWith(isConnected: false);
      _controller.add(_snapshot!);
    }
    _sub?.cancel();
    _sub = null;
    _channel = null;

    _reconnectTimer?.cancel();
    final delaySec = min(20, 3 * pow(2, min(3, _reconnectAttempt)).toInt());
    _reconnectAttempt++;
    _reconnectTimer = Timer(Duration(seconds: delaySec), () {
      _openSocket();
    });
  }

  String _normalizeInterval(String tf) {
    const allowed = {'1m', '3m', '5m', '15m', '1h', '4h', '1d'};
    return allowed.contains(tf) ? tf : '5m';
  }

  Future<void> disconnect() async {
    _manualDisconnect = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _sub?.cancel();
    _sub = null;
    try {
      await _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    _cvdWindow.clear();
    if (_snapshot != null && _snapshot!.isConnected) {
      _snapshot = _snapshot!.copyWith(isConnected: false);
      if (!_controller.isClosed) _controller.add(_snapshot!);
    }
  }

  void dispose() {
    disconnect();
    _controller.close();
  }
}
