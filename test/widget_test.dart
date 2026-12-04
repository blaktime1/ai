import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:trading_chart_ai/data/models/candle_data.dart';
import 'package:trading_chart_ai/data/models/ai_analysis_result.dart';
import 'package:trading_chart_ai/data/models/learning_models.dart';
import 'package:trading_chart_ai/data/services/technical_analysis_engine.dart';
import 'package:trading_chart_ai/data/services/adaptive_learning_service.dart';
import 'package:trading_chart_ai/data/services/ai_trading_service.dart';

void main() {
  setUp(() {
    AdaptiveLearningService.resetInMemoryForTest();
  });

  group('Institutional Quant & Self-Learning Engine Tests', () {
    test('Calculates Wilder RSI, Real MACD, ADX, VPOC, VWAP from 150 trending candles', () {
      final candles = List.generate(150, (i) {
        final price = 3500.0 + (i * 1.4) + sin(i * 0.3) * 3.0;
        return CandleData(
          openTime: 1700000000000 + (i * 900000),
          open: price - 1.2,
          high: price + 3.5,
          low: price - 2.5,
          close: price,
          volume: 1000.0 + (i * 20),
        );
      });

      final mtf = TechnicalAnalysisEngine.evaluateMtf(
        primary: candles,
        h1: candles,
        h4: candles,
        d1: candles,
      );
      final ind = TechnicalAnalysisEngine.calculate(candles, mtfContext: mtf);

      expect(ind.currentPrice, greaterThan(3650.0));
      expect(ind.rsi, inInclusiveRange(0.0, 100.0));
      expect(ind.adx, greaterThan(18.0));
      expect(ind.vwap, greaterThan(3500.0));
      expect(ind.vpoc, greaterThan(3500.0));
      expect(ind.ema9, greaterThan(ind.ema21));
      expect(ind.recommendedDecision, equals('BUY'));
      expect(ind.factorScores.containsKey('trendMtf'), isTrue);
    });

    test('Outputs WAIT in flat choppy market instead of guessing random trades', () {
      final choppyCandles = List.generate(100, (i) {
        // Oscillating tightly in a flat range so ADX stays low
        final price = 3600.0 + (i.isEven ? 0.5 : -0.5);
        return CandleData(
          openTime: 1700000000000 + (i * 900000),
          open: price - 0.3,
          high: price + 0.6,
          low: price - 0.6,
          close: price,
          volume: 500.0,
        );
      });

      final ind = TechnicalAnalysisEngine.calculate(choppyCandles);
      expect(ind.adx, lessThan(17.5));
      expect(ind.recommendedDecision, equals('WAIT'));
      expect(ind.waitReason.isNotEmpty, isTrue);
    });

    test('Micro-Backtest evaluates historical win rate and profit factor', () {
      final candles = List.generate(220, (i) {
        final wave = sin(i * 0.15) * 25.0;
        final price = 90000.0 + (i * 18.0) + wave;
        return CandleData(
          openTime: 1700000000000 + (i * 900000),
          open: price - 8.0,
          high: price + 22.0,
          low: price - 18.0,
          close: price,
          volume: 2000.0 + (i % 5) * 400.0,
        );
      });

      final bt = TechnicalAnalysisEngine.runMicroBacktest(candles);
      expect(bt.sampleCandles, equals(220));
      expect(bt.totalSignals, greaterThan(0));
      expect(bt.winRate, inInclusiveRange(0.0, 100.0));
      expect(bt.profitFactor, greaterThanOrEqualTo(0.0));
    });

    test('Self-Learning updates adaptive weights automatically from LOSS and WIN', () async {
      final learner = AdaptiveLearningService();
      const baseTime = 1700000000000;

      // 1. Record a BUY trade driven strongly by momentum
      await learner.recordPrediction(
        symbol: 'XAUUSD',
        timeframe: '15m',
        direction: 'BUY',
        entryPrice: 3650.0,
        stopLoss: 3635.0,
        takeProfit1: 3675.0,
        takeProfit2: 3690.0,
        customTimestampMs: baseTime,
        factorScores: {
          'trendMtf': 0.1,
          'smcStructure': 0.0,
          'momentum': 0.85,
          'volumeFlow': 0.0,
          'liquiditySweep': 0.0,
          'macro': 0.0,
        },
      );

      final initialWeights = await learner.getWeights('XAUUSD', '15m');

      // 2. Subsequent market candles drop and hit Stop Loss (3635.0) -> LOSS
      final lossCandles = [
        CandleData(openTime: baseTime + 900000, open: 3648, high: 3652, low: 3630, close: 3633, volume: 1200),
      ];
      final resAfterLoss = await learner.autoResolvePendingTrades(
        symbol: 'XAUUSD',
        timeframe: '15m',
        liveCandles: lossCandles,
      );

      expect(resAfterLoss.newlyResolvedCount, equals(1));
      expect(resAfterLoss.newlyLost, equals(1));
      expect(resAfterLoss.updatedWeights.losses, equals(1));
      expect(resAfterLoss.updatedWeights.momentumWeight, lessThan(initialWeights.momentumWeight));
      expect(resAfterLoss.updatedWeights.learnedNotes.isNotEmpty, isTrue);

      // 3. Record a second BUY trade driven by trendMtf and simulate hitting TP1 -> WIN
      const secondTime = baseTime + 3600000;
      await learner.recordPrediction(
        symbol: 'XAUUSD',
        timeframe: '15m',
        direction: 'BUY',
        entryPrice: 3640.0,
        stopLoss: 3625.0,
        takeProfit1: 3665.0,
        takeProfit2: 3680.0,
        customTimestampMs: secondTime,
        factorScores: {
          'trendMtf': 0.90,
          'smcStructure': 0.4,
          'momentum': 0.0,
          'volumeFlow': 0.0,
          'liquiditySweep': 0.0,
          'macro': 0.0,
        },
      );

      final winCandles = [
        CandleData(openTime: secondTime + 900000, open: 3642, high: 3670, low: 3639, close: 3668, volume: 1900),
      ];
      final resAfterWin = await learner.autoResolvePendingTrades(
        symbol: 'XAUUSD',
        timeframe: '15m',
        liveCandles: winCandles,
      );

      expect(resAfterWin.newlyWon, equals(1));
      expect(resAfterWin.updatedWeights.totalTrades, equals(2));
      expect(resAfterWin.updatedWeights.winRate, equals(50.0));
      expect(resAfterWin.updatedWeights.trendMtfWeight, greaterThan(resAfterLoss.updatedWeights.trendMtfWeight));
    });

    test('AiTradingService end-to-end analysis generates complete structured result', () async {
      final service = AiTradingService();
      final candles = List.generate(120, (i) {
        final price = 3600.0 + (i * 1.1);
        return CandleData(
          openTime: 1700000000000 + (i * 900000),
          open: price - 1.0,
          high: price + 2.5,
          low: price - 1.5,
          close: price,
          volume: 1800.0 + (i * 10),
        );
      });

      final result = await service.performDeepChartAnalysis(
        symbol: 'XAUUSD',
        timeframe: '15m',
        liveCandles: candles,
        htf1hCandles: candles,
        htf4hCandles: candles,
        htf1dCandles: candles,
        orderFlow: const OrderFlowSnapshot(dxyTrend: 'BEARISH', dxyChangePct: -0.35, hasDxyContext: true),
        apiKey: '',
      );

      expect(result.symbol, equals('XAUUSD'));
      expect(result.primarySignal.direction, equals('BUY'));
      expect(result.mtfContext, isNotNull);
      expect(result.backtest, isNotNull);
      expect(result.adaptiveWeights, isNotNull);
    });

    test('Parses structured JSON with WAIT support into AiAnalysisResult', () {
      final json = {
        "symbol": "BTCUSDT",
        "primarySignal": {
          "direction": "WAIT",
          "orderType": "WAIT_CONFIRMATION",
          "entryZone": {"from": 94500.0, "to": 95500.0},
          "stopLoss": 93800.0,
          "takeProfits": [96500.0, 98000.0, 100000.0],
          "setupDescription": "Market Ranging",
          "favourability": 52,
          "reasoning": "Low ADX",
          "generalAnalysis": "Wait for breakout"
        },
        "counterTrade": {
          "direction": "WAIT",
          "orderType": "NONE",
          "entryZone": {"from": 94500.0, "to": 95500.0},
          "stopLoss": 94000.0,
          "takeProfit": 97000.0,
          "riskLevel": "LOW",
          "description": "Wait"
        },
        "aiRecommendation": {
          "text": "Cash is a position"
        }
      };

      final parsed = AiAnalysisResult.fromJson(json);
      expect(parsed.primarySignal.isWait, isTrue);
      expect(parsed.primarySignal.isBuy, isFalse);
    });
  });
}
