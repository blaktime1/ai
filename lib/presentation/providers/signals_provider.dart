import 'package:flutter/foundation.dart';
import '../../data/models/trade_signal.dart';
import '../../data/services/market_data_service.dart';
import '../../data/services/ai_trading_service.dart';

class SignalsProvider extends ChangeNotifier {
  final MarketDataService _marketService = MarketDataService();
  final AiTradingService _aiService = AiTradingService();

  final List<TradeSignal> _signals = [];
  bool _isLoading = false;
  String _selectedInterval = '15m';

  List<TradeSignal> get signals => _signals;
  bool get isLoading => _isLoading;
  String get selectedInterval => _selectedInterval;

  static const List<String> signalPairs = [
    'BTCUSDT',
    'ETHUSDT',
    'SOLUSDT',
    'BNBUSDT',
    'XRPUSDT',
    'DOGEUSDT',
  ];

  void setInterval(String interval, String apiKey) {
    _selectedInterval = interval;
    generateSignals(apiKey);
  }

  Future<void> generateSignals(String apiKey) async {
    _isLoading = true;
    _signals.clear();
    notifyListeners();

    for (final sym in signalPairs) {
      // Fetch 240 candles so Wilder RSI, MACD, ADX, VPOC, and Micro-Backtest run accurately
      final candles = await _marketService.fetchBinanceKlines(sym, interval: _selectedInterval, limit: 240);
      final currentPrice = candles.isNotEmpty ? candles.last.close : 0.0;
      final signal = await _aiService.generateSignalFromCandles(
        symbol: sym.replaceAll('USDT', '/USDT'),
        timeframe: _selectedInterval,
        candles: candles,
        apiKey: apiKey,
        currentPrice: currentPrice,
      );
      _signals.add(signal);
      notifyListeners();
    }

    _isLoading = false;
    notifyListeners();
  }
}
