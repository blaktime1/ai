import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trading_chart_ai/data/models/candle_data.dart';
import 'package:trading_chart_ai/data/models/ai_analysis_result.dart';
import 'package:trading_chart_ai/data/models/execution_models.dart';
import 'package:trading_chart_ai/data/models/learning_models.dart';
import 'package:trading_chart_ai/data/services/technical_analysis_engine.dart';
import 'package:trading_chart_ai/data/services/adaptive_learning_service.dart';
import 'package:trading_chart_ai/data/services/ai_trading_service.dart';
import 'package:trading_chart_ai/data/services/binance_socket_service.dart';
import 'package:trading_chart_ai/data/services/mt5_execution_service.dart';
import 'package:trading_chart_ai/data/services/news_session_service.dart';
import 'package:trading_chart_ai/data/services/scalping_engine.dart';
import 'package:trading_chart_ai/data/services/sniper_journal_service.dart';
import 'package:trading_chart_ai/data/services/telegram_service.dart';
import 'package:trading_chart_ai/presentation/providers/execution_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AdaptiveLearningService.resetInMemoryForTest();
    SniperJournalService.resetInMemoryForTest();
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

  group('Specialized Scalping Engine Tests', () {
    test('Evaluates all 4 scalping strategies and produces tight SL/TP on 1m trend', () async {
      final service = AiTradingService();
      final candles = List.generate(120, (i) {
        final base = 95000.0 + (i * 55.0);
        // Simulate a small pullback on bar 118 and strong resume on bar 119
        final close = i == 118 ? base - 45.0 : base + 30.0;
        return CandleData(
          openTime: 1700000000000 + (i * 60000),
          open: base - 20.0,
          high: close + 65.0,
          low: base - 85.0,
          close: close,
          volume: i == 119 ? 5500.0 : 2000.0,
        );
      });

      final result = await service.performDeepChartAnalysis(
        symbol: 'BTCUSDT',
        timeframe: '1m',
        liveCandles: candles,
        htf1hCandles: candles,
        htf4hCandles: candles,
        orderFlow: const OrderFlowSnapshot(
          bidAskImbalance: 0.35,
          bestBid: 101500.0,
          bestAsk: 101510.0,
          hasCryptoOrderFlow: true,
        ),
        apiKey: '',
      );

      expect(result.scalpDetails, isNotNull);
      expect(result.scalpDetails!.strategyHits.length, equals(4));
      expect(result.scalpDetails!.passesSpreadFilter, isTrue);
      expect(result.primarySignal.direction, equals('BUY'));
      expect(result.primarySignal.takeProfits.first, greaterThan(result.currentPrice));
    });

    test('Spread & Fee Filter rejects trade with WAIT when spread is too wide', () {
      final candles = List.generate(90, (i) {
        final price = 100.0 + (i * 0.05);
        return CandleData(
          openTime: 1700000000000 + (i * 60000),
          open: price - 0.02,
          high: price + 0.04,
          low: price - 0.03,
          close: price,
          volume: 1000.0,
        );
      });

      final eval = ScalpingEngine.evaluateScalpSetup(
        symbol: 'TESTUSDT',
        candles: candles,
        orderFlow: const OrderFlowSnapshot(
          bestBid: 104.0,
          bestAsk: 105.0, // ~0.95% huge spread
          hasCryptoOrderFlow: true,
        ),
      );

      expect(eval.passesSpreadFilter, isFalse);
      expect(eval.direction, equals('WAIT'));
      expect(eval.waitReason, contains('السبريد'));
    });

    test('Scalping Micro-Backtest runs cleanly on 150 micro candles', () {
      final candles = List.generate(150, (i) {
        final wave = sin(i * 0.25) * 40.0;
        final price = 95000.0 + (i * 30.0) + wave;
        return CandleData(
          openTime: 1700000000000 + (i * 300000),
          open: price - 15.0,
          high: price + 55.0,
          low: price - 45.0,
          close: price,
          volume: 2500.0 + (i % 4) * 500.0,
        );
      });

      final bt = ScalpingEngine.runScalpMicroBacktest(
        symbol: 'BTCUSDT',
        candles: candles,
      );

      expect(bt.sampleCandles, equals(150));
      expect(bt.winRate, inInclusiveRange(0.0, 100.0));
      expect(bt.profitFactor, greaterThanOrEqualTo(0.0));
    });
  });

  group('Local Auto-Trading & MT5 Execution Hub Tests', () {
    test('Calculates MT5 symbols and floating PnL with proper contract sizes', () {
      expect(Mt5ExecutionService.toMt5Symbol('BTCUSDT'), equals('BTCUSD'));
      expect(Mt5ExecutionService.toMt5Symbol('XAU/USD'), equals('XAUUSD'));

      // Gold: 0.01 lot * 100 oz/lot * +$10 move = +$10.00
      final goldPnl = Mt5ExecutionService.calculateFloatingPnl(
        symbol: 'XAUUSD',
        direction: 'BUY',
        entryPrice: 2650.0,
        livePrice: 2660.0,
        lotSize: 0.01,
      );
      expect(goldPnl, closeTo(10.0, 0.001));

      // Crypto partial-closed SELL: 1.0 lot * 1 coin * +$200 drop * 0.5 = +$100
      final btcPartial = Mt5ExecutionService.calculateFloatingPnl(
        symbol: 'BTCUSDT',
        direction: 'SELL',
        entryPrice: 95000.0,
        livePrice: 94800.0,
        lotSize: 1.0,
        isPartialClosed: true,
      );
      expect(btcPartial, closeTo(100.0, 0.001));
    });

    test('Executes Paper BUY signal, blocks WAIT, moves to Breakeven at TP1, and Kill Switch clears all', () async {
      final exec = ExecutionProvider();

      final waitAnalysis = AiAnalysisResult(
        symbol: 'XAUUSD',
        currentPrice: 2650.0,
        primarySignal: PrimarySignal(
          direction: 'WAIT',
          orderType: 'WAIT_CONFIRMATION',
          entryFrom: 2650.0,
          entryTo: 2652.0,
          stopLoss: 2640.0,
          takeProfits: const [2660.0, 2670.0],
          setupDescription: 'Range',
          favourability: 45,
          reasoning: 'Chop',
          generalAnalysis: 'Wait',
        ),
        counterTrade: CounterTrade(
          direction: 'WAIT',
          orderType: 'NONE',
          entryFrom: 2650.0,
          entryTo: 2650.0,
          stopLoss: 2640.0,
          takeProfit: 2660.0,
          riskLevel: 'LOW',
          description: 'None',
        ),
        aiRecommendation: 'Hold',
      );

      expect(await exec.executeSignal(waitAnalysis), isFalse);
      expect(exec.activePositions, isEmpty);

      final buyAnalysis = AiAnalysisResult(
        symbol: 'XAUUSD',
        currentPrice: 2650.0,
        primarySignal: PrimarySignal(
          direction: 'BUY',
          orderType: 'MARKET_BUY',
          entryFrom: 2650.0,
          entryTo: 2651.0,
          stopLoss: 2640.0,
          takeProfits: const [2660.0, 2675.0],
          setupDescription: 'Breakout BUY',
          favourability: 84,
          reasoning: 'Strong momentum',
          generalAnalysis: 'Go long',
        ),
        counterTrade: CounterTrade(
          direction: 'SELL',
          orderType: 'SELL_LIMIT',
          entryFrom: 2675.0,
          entryTo: 2678.0,
          stopLoss: 2685.0,
          takeProfit: 2655.0,
          riskLevel: 'MEDIUM',
          description: 'Hedge',
        ),
        aiRecommendation: 'Buy breakout',
      );

      expect(await exec.executeSignal(buyAnalysis), isTrue);
      expect(exec.activePositions.length, equals(1));

      // Hit TP1 -> partial close 50% (+5.00 USD on 0.01 lot) + move SL to Breakeven (2650.0)
      await exec.evaluatePositionsAtPrice('XAUUSD', 2660.0);
      expect(exec.activePositions.length, equals(1));
      expect(exec.activePositions.first.partialClosed, isTrue);
      expect(exec.activePositions.first.movedToBreakeven, isTrue);
      expect(exec.activePositions.first.stopLoss, equals(2650.0));
      expect(exec.paperBalance, closeTo(10005.0, 0.01));

      // Emergency Kill Switch disables bot and closes all remaining positions
      await exec.killSwitchAll();
      expect(exec.activePositions, isEmpty);
      expect(exec.closedPositions.length, equals(1));
      expect(exec.config.isAutoEnabled, isFalse);
      exec.dispose();
    });

    test('Calculates Dynamic Risk % Lot Size accurately and executes Auto-Lot in ExecutionProvider', () async {
      // Gold: $10,000 equity, 1% risk ($100), $10 SL distance * 100 oz = $1000/lot => 0.10 lot
      final goldLot = Mt5ExecutionService.calculateDynamicLotSize(
        equity: 10000.0,
        riskPercent: 1.0,
        symbol: 'XAUUSD',
        entryPrice: 2650.0,
        stopLoss: 2640.0,
      );
      expect(goldLot, equals(0.10));

      final exec = ExecutionProvider();
      await exec.updateConfig(
        const BotConfig(useDynamicRiskSizing: true, riskPerTradePercent: 1.0),
      );

      final buySignal = AiAnalysisResult(
        symbol: 'XAUUSD',
        currentPrice: 2650.0,
        primarySignal: PrimarySignal(
          direction: 'BUY',
          orderType: 'MARKET_BUY',
          entryFrom: 2650.0,
          entryTo: 2651.0,
          stopLoss: 2640.0,
          takeProfits: const [2665.0, 2675.0, 2690.0],
          setupDescription: 'Auto-Lot Test',
          favourability: 88,
          reasoning: 'Strong setup',
          generalAnalysis: 'Trend up',
        ),
        counterTrade: CounterTrade(
          direction: 'WAIT',
          orderType: 'NONE',
          entryFrom: 2650.0,
          entryTo: 2650.0,
          stopLoss: 2640.0,
          takeProfit: 2665.0,
          riskLevel: 'LOW',
          description: 'None',
        ),
        aiRecommendation: 'Execute 1% risk',
      );

      expect(await exec.executeSignal(buySignal), isTrue);
      expect(exec.activePositions.first.lotSize, equals(0.10));
      exec.dispose();
    });

    test('Session Killzones and Economic News Shield block entries inside high-impact news window', () {
      // 14:00 UTC is NY Overlap Peak (allowed under NY_OVERLAP)
      final peak = NewsSessionService.evaluateSession(
        DateTime.utc(2026, 12, 6, 14, 0),
        symbol: 'XAUUSD',
        sessionMode: 'NY_OVERLAP',
        enabled: true,
      );
      expect(peak.isKillzoneActive, isTrue);
      expect(peak.isAllowed, isTrue);

      // 03:00 UTC is Asia session (blocked under LONDON_NY)
      final asia = NewsSessionService.evaluateSession(
        DateTime.utc(2026, 12, 6, 3, 0),
        symbol: 'XAUUSD',
        sessionMode: 'LONDON_NY',
        enabled: true,
      );
      expect(asia.isAllowed, isFalse);

      final events = [
        EconomicNewsEvent(
          title: 'US Non-Farm Payrolls',
          country: 'USD',
          impact: 'High',
          dateUtc: DateTime.utc(2026, 12, 6, 13, 30),
        ),
      ];

      // 15 minutes before High-Impact USD news -> blocked
      final duringNews = NewsSessionService.evaluateEvents(
        events: events,
        nowUtc: DateTime.utc(2026, 12, 6, 13, 15),
        enabled: true,
      );
      expect(duringNews.isBlocked, isTrue);

      // 2 hours before High-Impact USD news -> allowed with warning
      final safeBefore = NewsSessionService.evaluateEvents(
        events: events,
        nowUtc: DateTime.utc(2026, 12, 6, 11, 30),
        enabled: true,
      );
      expect(safeBefore.isBlocked, isFalse);
      expect(safeBefore.minutesAway, equals(120));
    });

    test('TelegramService.parseUpdate enforces Chat ID authorization and extracts commands/args', () {
      final unauthorized = TelegramService.parseUpdate({
        'update_id': 101,
        'message': {
          'date': 1796550000,
          'chat': {'id': 999999},
          'text': '/kill',
        },
      }, expectedChatId: '123456');
      expect(unauthorized, isNull);

      final authorized = TelegramService.parseUpdate({
        'update_id': 102,
        'message': {
          'date': 1796550001,
          'chat': {'id': 123456},
          'text': '/scan@TradexBot XAUUSD 5m',
        },
      }, expectedChatId: '123456');
      expect(authorized, isNotNull);
      expect(authorized!.command, equals('/scan'));
      expect(authorized.args, equals(['XAUUSD', '5m']));
    });

    test('ExecutionProvider.handleTelegramCommand replies to /start with all commands and handles /status and /kill', () async {
      final exec = ExecutionProvider();

      final startReply = await exec.handleTelegramCommand(
        const TelegramIncomingCommand(
          updateId: 1,
          chatId: '123456',
          rawText: '/start',
          command: '/start',
          args: [],
          dateSeconds: 1796550000,
        ),
      );
      expect(startReply, contains('/status'));
      expect(startReply, contains('/positions'));
      expect(startReply, contains('/scan'));
      expect(startReply, contains('/scalp'));
      expect(startReply, contains('/execute'));
      expect(startReply, contains('/kill'));

      final statusReply = await exec.handleTelegramCommand(
        const TelegramIncomingCommand(
          updateId: 2,
          chatId: '123456',
          rawText: '/status',
          command: '/status',
          args: [],
          dateSeconds: 1796550001,
        ),
      );
      expect(statusReply, contains('10000.00'));
      expect(statusReply, contains('XAUUSD'));

      final killReply = await exec.handleTelegramCommand(
        const TelegramIncomingCommand(
          updateId: 3,
          chatId: '123456',
          rawText: '/kill',
          command: '/kill',
          args: [],
          dateSeconds: 1796550002,
        ),
      );
      expect(killReply, contains('Kill Switch'));

      final backupReply = await exec.handleTelegramCommand(
        const TelegramIncomingCommand(
          updateId: 4,
          chatId: '123456',
          rawText: '/backup_brain',
          command: '/backup_brain',
          args: [],
          dateSeconds: 1796550003,
        ),
      );
      expect(backupReply, contains('ai_tradex_brain.json'));
      exec.dispose();
    });

    test('Built-in seed priors calibrate new installs and Brain JSON exports/imports/merges cleanly', () async {
      final learner = AdaptiveLearningService();

      // Fresh install already has calibrated prior weights for XAUUSD scalp_5m
      final seedW = await learner.getWeights('XAUUSD', 'scalp_5m');
      expect(seedW.trendMtfWeight, greaterThan(1.25));
      expect(seedW.learnedNotes, isNotEmpty);

      // Train custom profile and export brain JSON
      await learner.saveWeights(
        'XAUUSD',
        'scalp_5m',
        seedW.copyWith(
          trendMtfWeight: 1.85,
          totalTrades: 6,
          wins: 5,
          losses: 1,
          learnedNotes: const ['✅ درس مخصص: تعزيز وزن السيولة في جلسة نيويورك'],
        ),
      );
      await learner.recordPrediction(
        symbol: 'XAUUSD',
        timeframe: 'scalp_5m',
        direction: 'BUY',
        entryPrice: 2655.0,
        stopLoss: 2648.0,
        takeProfit1: 2665.0,
        takeProfit2: 2675.0,
        factorScores: const {'trendMtf': 0.8},
      );

      final exported = await learner.exportBrainJson();
      expect(exported, contains('ai_tradex_brain_v1'));
      expect(exported, contains('1.85'));

      // Wipe in-memory & prefs (simulate fresh device install)
      AdaptiveLearningService.resetInMemoryForTest();
      SharedPreferences.setMockInitialValues({});

      final importRes = await learner.importBrainJson(exported, merge: false);
      expect(importRes.ok, isTrue);
      expect(importRes.importedProfiles, greaterThanOrEqualTo(1));
      expect(importRes.importedTrades, equals(1));

      final restored = await learner.getWeights('XAUUSD', 'scalp_5m');
      expect(restored.trendMtfWeight, closeTo(1.85, 0.001));
      expect(restored.wins, equals(5));
      expect(restored.losses, equals(1));

      // Smart merge combines another device's brain cleanly
      final secondImport = await learner.importBrainJson(exported, merge: true);
      expect(secondImport.ok, isTrue);
      final merged = await learner.getWeights('XAUUSD', 'scalp_5m');
      expect(merged.wins, equals(10));
      expect(merged.losses, equals(2));
    });

    test('Dedicated 6-Strategy Sniper Engine detects A+ setup, computes Structural SL/TP, and logs to independent SniperJournalService', () async {
      final engine = ScalpingEngine();
      final sniperJournal = SniperJournalService();

      // Strong bullish trend with RVOL surge + BOS above prior high
      final candles = List.generate(120, (i) {
        final base = 2600.0 + (i * 0.85);
        final close = i == 119 ? base + 3.2 : (i == 118 ? base - 0.8 : base + 0.5);
        return CandleData(
          openTime: 1700000000000 + (i * 300000),
          open: base - 0.3,
          high: close + 0.6,
          low: base - 1.2,
          close: close,
          volume: i == 119 ? 8500.0 : 2000.0,
        );
      });

      final sniperRes = await engine.analyzeSniper(
        symbol: 'XAUUSD',
        timeframe: '5m',
        candles: candles,
        anchor15mCandles: candles,
        anchor1hCandles: candles,
        orderFlow: const OrderFlowSnapshot(
          bidAskImbalance: 0.42,
          bestBid: 2704.0,
          bestAsk: 2704.4,
          hasCryptoOrderFlow: true,
        ),
        strictAPlusOnly: false,
      );

      expect(sniperRes.scalpDetails, isNotNull);
      expect(sniperRes.scalpDetails!.isSniperMode, isTrue);
      expect(sniperRes.scalpDetails!.strategyHits.length, equals(6));
      expect(sniperRes.scalpDetails!.rvol, greaterThan(2.0));
      expect(sniperRes.scalpDetails!.confluenceCount, greaterThanOrEqualTo(2));
      expect(sniperRes.primarySignal.direction, equals('BUY'));
      expect(sniperRes.primarySignal.stopLoss, lessThan(sniperRes.currentPrice));
      expect(sniperRes.primarySignal.takeProfits.length, equals(3));

      await sniperJournal.recordAnalysis(sniperRes, customTimestampMs: 1700000000000 + 119 * 300000);
      var recs = await sniperJournal.getRecords();
      expect(recs.length, equals(1));
      expect(recs.first.isOpen, isTrue);

      // Next candle hits TP2 cleanly -> evaluates as WIN_TP2
      final followCandles = [
        CandleData(
          openTime: 1700000000000 + 120 * 300000,
          open: sniperRes.currentPrice,
          high: sniperRes.primarySignal.takeProfits[1] + 2.0,
          low: sniperRes.currentPrice - 0.5,
          close: sniperRes.primarySignal.takeProfits[1] + 1.0,
          volume: 3000.0,
        ),
      ];
      final resolved = await sniperJournal.autoEvaluateOpenRecords('XAUUSD', followCandles);
      expect(resolved, equals(1));

      final stats = await sniperJournal.getStats();
      expect(stats['wins'], equals(1));
      expect(stats['winRate'], equals(100.0));
    });

    test('BinanceSocketService parses kline, aggTrade CVD, bookTicker spread, and triggers ExecutionProvider TP1', () async {
      expect(BinanceSocketService.streamSymbolFor('BTC/USDT'), equals('btcusdt'));
      expect(BinanceSocketService.streamSymbolFor('XAUUSD'), isNull);

      var snap = const LiveTickSnapshot(symbol: 'BTCUSDT');

      // 1. Combined @kline_5m closed candle
      snap = BinanceSocketService.applyStreamPayload({
        'stream': 'btcusdt@kline_5m',
        'data': {
          'e': 'kline',
          'k': {
            't': 1700000000000,
            'o': '95000.00',
            'h': '95200.00',
            'l': '94950.00',
            'c': '95150.00',
            'v': '420.5',
            'x': true,
          },
        },
      }, snap)!;
      expect(snap.lastPrice, equals(95150.0));
      expect(snap.candleJustClosed, isTrue);
      expect(snap.liveCandle?.volume, equals(420.5));

      // 2. @aggTrade: 3.0 BTC aggressive buy (m: false) & 1.0 BTC sell (m: true) -> CVD imbalance = +0.5
      snap = BinanceSocketService.applyStreamPayload({
        'e': 'aggTrade',
        'p': '95180.0',
        'q': '3.0',
        'm': false,
      }, snap)!;
      snap = BinanceSocketService.applyStreamPayload({
        'e': 'aggTrade',
        'p': '95175.0',
        'q': '1.0',
        'm': true,
      }, snap)!;
      expect(snap.cvdDelta, closeTo(2.0, 0.001));
      expect(snap.cvdImbalance, closeTo(0.5, 0.001));

      // 3. @bookTicker -> live spread
      snap = BinanceSocketService.applyStreamPayload({
        'u': 12345,
        's': 'BTCUSDT',
        'b': '95190.0',
        'a': '95200.0',
      }, snap)!;
      expect(snap.spreadPercent, greaterThan(0.0));
      expect(snap.toOrderFlowSnapshot().hasCryptoOrderFlow, isTrue);
      expect(snap.toOrderFlowSnapshot().bidAskImbalance, closeTo(0.5, 0.001));

      // 4. ExecutionProvider.onLiveTick instantly triggers TP1 + Breakeven
      final exec = ExecutionProvider();
      final btcBuy = AiAnalysisResult(
        symbol: 'BTCUSDT',
        currentPrice: 95000.0,
        primarySignal: PrimarySignal(
          direction: 'BUY',
          orderType: 'MARKET_BUY',
          entryFrom: 95000.0,
          entryTo: 95050.0,
          stopLoss: 94700.0,
          takeProfits: const [95200.0, 95500.0, 95800.0],
          setupDescription: 'WS Live Test',
          favourability: 90,
          reasoning: 'CVD surge',
          generalAnalysis: 'Up',
        ),
        counterTrade: CounterTrade(
          direction: 'WAIT',
          orderType: 'NONE',
          entryFrom: 0,
          entryTo: 0,
          stopLoss: 0,
          takeProfit: 0,
          riskLevel: 'LOW',
          description: 'None',
        ),
        aiRecommendation: 'Hold',
      );
      expect(await exec.executeSignal(btcBuy), isTrue);

      await exec.onLiveTick(snap.copyWith(lastPrice: 95220.0));
      expect(exec.activePositions.first.partialClosed, isTrue);
      expect(exec.activePositions.first.movedToBreakeven, isTrue);
      expect(exec.activePositions.first.stopLoss, equals(95000.0));
      exec.dispose();
    });
  });
}
