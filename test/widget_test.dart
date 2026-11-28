import 'package:flutter_test/flutter_test.dart';
import 'package:trading_chart_ai/data/models/candle_data.dart';
import 'package:trading_chart_ai/data/models/ai_analysis_result.dart';
import 'package:trading_chart_ai/data/services/technical_analysis_engine.dart';
import 'package:trading_chart_ai/data/services/ai_trading_service.dart';

void main() {
  group('AI Technical Analysis Engine Tests', () {
    test('Calculates valid indicators from OHLC candles', () {
      final candles = List.generate(30, (i) {
        final price = 3600.0 + (i * 2.5);
        return CandleData(
          openTime: 1700000000 + (i * 900),
          open: price - 1.0,
          high: price + 3.0,
          low: price - 2.0,
          close: price,
          volume: 1200.0 + (i * 50),
        );
      });

      final ind = TechnicalAnalysisEngine.calculate(candles);

      expect(ind.currentPrice, greaterThan(3600.0));
      expect(ind.rsi, inInclusiveRange(0.0, 100.0));
      expect(ind.ema9, greaterThan(0.0));
      expect(ind.ema21, greaterThan(0.0));
      expect(ind.atr, greaterThan(0.0));
      expect(ind.support1, lessThanOrEqualTo(ind.currentPrice));
      expect(ind.resistance1, greaterThanOrEqualTo(ind.currentPrice));
      expect(ind.fib618, greaterThan(0.0));
      expect(ind.confidenceScore, inInclusiveRange(50, 100));
    });

    test('Generates institutional deterministic trade analysis', () async {
      final service = AiTradingService();
      final candles = List.generate(20, (i) {
        return CandleData(
          openTime: 1700000000 + (i * 900),
          open: 3650.0 + i,
          high: 3655.0 + i,
          low: 3648.0 + i,
          close: 3654.0 + i,
          volume: 2500.0,
        );
      });

      final result = await service.performDeepChartAnalysis(
        symbol: 'XAUUSD',
        timeframe: 'مضاربة سريعة',
        liveCandles: candles,
        apiKey: '',
      );

      expect(result.symbol, equals('XAUUSD'));
      expect(result.primarySignal.direction, isIn(['BUY', 'SELL']));
      expect(result.primarySignal.takeProfits.length, equals(3));
      expect(result.primarySignal.stopLoss, greaterThan(0.0));
      expect(result.counterTrade.stopLoss, greaterThan(0.0));
      expect(result.aiRecommendation.isNotEmpty, isTrue);
    });

    test('Parses structured JSON into AiAnalysisResult', () {
      final json = {
        "symbol": "BTCUSDT",
        "primarySignal": {
          "direction": "BUY",
          "orderType": "BUY_LIMIT",
          "entryZone": {"from": 95000.0, "to": 95500.0},
          "stopLoss": 94000.0,
          "takeProfits": [97000.0, 99000.0, 102000.0],
          "setupDescription": "Bullish Order Block",
          "favourability": 92,
          "reasoning": "Strong liquidity sweep",
          "generalAnalysis": "Uptrend confirmed"
        },
        "counterTrade": {
          "direction": "SELL",
          "orderType": "SELL_STOP",
          "entryZone": {"from": 93800.0, "to": 93800.0},
          "stopLoss": 94500.0,
          "takeProfit": 91000.0,
          "riskLevel": "MODERATE",
          "description": "Hedging stop"
        },
        "aiRecommendation": {
          "text": "Risk 2% max"
        }
      };

      final parsed = AiAnalysisResult.fromJson(json);
      expect(parsed.symbol, equals("BTCUSDT"));
      expect(parsed.primarySignal.isBuy, isTrue);
      expect(parsed.primarySignal.entryFrom, equals(95000.0));
      expect(parsed.primarySignal.favourability, equals(92));
      expect(parsed.counterTrade.takeProfit, equals(91000.0));
    });
  });
}
