import 'dart:math';
import '../models/ai_analysis_result.dart';
import '../models/candle_data.dart';
import '../models/learning_models.dart';
import 'adaptive_learning_service.dart';
import 'technical_analysis_engine.dart';

class ScalpEvaluation {
  final String direction; // BUY | SELL | WAIT
  final double netScore;
  final int confidence;
  final double atr;
  final double adx;
  final double rsi;
  final double ema9;
  final double ema21;
  final double vwap;
  final double stochK;
  final double stochD;
  final bool isSqueezeActive;
  final double bbBandwidthPct;
  final double spreadPct;
  final double expectedRewardPct;
  final bool passesSpreadFilter;
  final double entryFrom;
  final double entryTo;
  final double stopLoss;
  final double tp1;
  final double tp2;
  final double tp3;
  final String waitReason;
  final List<ScalpStrategyHit> hits;
  final Map<String, double> factorScores;
  final String sniperGrade; // A+ | A | B | WAIT
  final double rvol;
  final int confluenceCount;
  final String marketRegime;
  final String marketStudy;

  const ScalpEvaluation({
    required this.direction,
    required this.netScore,
    required this.confidence,
    required this.atr,
    required this.adx,
    required this.rsi,
    required this.ema9,
    required this.ema21,
    required this.vwap,
    required this.stochK,
    required this.stochD,
    required this.isSqueezeActive,
    required this.bbBandwidthPct,
    required this.spreadPct,
    required this.expectedRewardPct,
    required this.passesSpreadFilter,
    required this.entryFrom,
    required this.entryTo,
    required this.stopLoss,
    required this.tp1,
    required this.tp2,
    required this.tp3,
    required this.waitReason,
    required this.hits,
    required this.factorScores,
    this.sniperGrade = '',
    this.rvol = 1.0,
    this.confluenceCount = 0,
    this.marketRegime = '',
    this.marketStudy = '',
  });
}

class ScalpingEngine {
  final AdaptiveLearningService _learningService = AdaptiveLearningService();

  /// Full End-to-End Adaptive Scalping Analysis (1m / 3m / 5m)
  Future<AiAnalysisResult> analyzeScalp({
    required String symbol,
    required String timeframe, // 1m | 3m | 5m
    required List<CandleData> candles,
    List<CandleData> anchor15mCandles = const [],
    List<CandleData> anchor1hCandles = const [],
    OrderFlowSnapshot orderFlow = const OrderFlowSnapshot(),
    String? dataSourceWarning,
    bool recordOutcome = true,
  }) async {
    final profileTf = 'scalp_$timeframe';
    final learningOutcome = await _learningService.autoResolvePendingTrades(
      symbol: symbol,
      timeframe: profileTf,
      liveCandles: candles,
    );
    final weights = learningOutcome.updatedWeights;

    final mtfContext = TechnicalAnalysisEngine.evaluateMtf(
      primary: candles,
      h1: anchor15mCandles.isNotEmpty ? anchor15mCandles : candles,
      h4: anchor1hCandles.isNotEmpty ? anchor1hCandles : candles,
      d1: anchor1hCandles.isNotEmpty ? anchor1hCandles : candles,
    );

    final backtest = runScalpMicroBacktest(
      symbol: symbol,
      candles: candles,
      weights: weights,
    );

    final eval = evaluateScalpSetup(
      symbol: symbol,
      candles: candles,
      weights: weights,
      mtfContext: mtfContext,
      orderFlow: orderFlow,
      backtest: backtest,
    );

    final indicators = TechnicalAnalysisEngine.calculate(
      candles,
      weights: weights,
      mtfContext: mtfContext,
      orderFlow: orderFlow,
      backtest: backtest,
    );

    final scalpDetails = ScalpAnalysisDetails(
      timeframe: timeframe,
      stochK: eval.stochK,
      stochD: eval.stochD,
      isSqueezeActive: eval.isSqueezeActive,
      bbBandwidthPct: eval.bbBandwidthPct,
      spreadPct: eval.spreadPct,
      expectedRewardPct: eval.expectedRewardPct,
      passesSpreadFilter: eval.passesSpreadFilter,
      estimatedDuration: _estimatedDurationForTf(timeframe),
      strategyHits: eval.hits,
    );

    final result = _buildAiResult(
      symbol: symbol,
      timeframe: timeframe,
      eval: eval,
      indicators: indicators,
      scalpDetails: scalpDetails,
      backtest: backtest,
      mtfContext: mtfContext,
      orderFlow: orderFlow,
      weights: weights,
      newlyResolvedCount: learningOutcome.newlyResolvedCount,
      dataSourceWarning: dataSourceWarning,
    );

    if (recordOutcome && !result.primarySignal.isWait && candles.isNotEmpty) {
      await _learningService.recordPrediction(
        symbol: symbol,
        timeframe: profileTf,
        direction: result.primarySignal.direction,
        entryPrice: result.primarySignal.entryFrom,
        stopLoss: result.primarySignal.stopLoss,
        takeProfit1: result.primarySignal.takeProfits[0],
        takeProfit2: result.primarySignal.takeProfits[1],
        factorScores: eval.factorScores,
      );
    }

    return result;
  }

  /// Core Quantitative Scalping Evaluator (Pure deterministic math, easy to backtest & unit test)
  static ScalpEvaluation evaluateScalpSetup({
    required String symbol,
    required List<CandleData> candles,
    AdaptiveWeights weights = const AdaptiveWeights(),
    MultiTimeframeContext? mtfContext,
    OrderFlowSnapshot orderFlow = const OrderFlowSnapshot(),
    BacktestSummary? backtest,
  }) {
    if (candles.length < 35) {
      return ScalpEvaluation(
        direction: 'WAIT',
        netScore: 0.0,
        confidence: 0,
        atr: 0.0,
        adx: 0.0,
        rsi: 50.0,
        ema9: 0.0,
        ema21: 0.0,
        vwap: 0.0,
        stochK: 50.0,
        stochD: 50.0,
        isSqueezeActive: false,
        bbBandwidthPct: 0.0,
        spreadPct: 0.02,
        expectedRewardPct: 0.0,
        passesSpreadFilter: false,
        entryFrom: 0.0,
        entryTo: 0.0,
        stopLoss: 0.0,
        tp1: 0.0,
        tp2: 0.0,
        tp3: 0.0,
        waitReason: 'بيانات الشموع السريعة أقل من 35 شمعة، لا يمكن تشغيل فلاتر السكالبينج.',
        hits: const [],
        factorScores: const {},
      );
    }

    final price = candles.last.close;
    final last = candles.last;
    final prev = candles[candles.length - 2];
    final closes = candles.map((c) => c.close).toList();
    final volumes = candles.map((c) => c.volume).toList();

    final ema5Series = TechnicalAnalysisEngine.calculateEmaSeries(closes, 5);
    final ema9Series = TechnicalAnalysisEngine.calculateEmaSeries(closes, 9);
    final ema21Series = TechnicalAnalysisEngine.calculateEmaSeries(closes, 21);
    final double ema5 = ema5Series.last;
    final double ema9 = ema9Series.last;
    final double ema21 = ema21Series.last;

    final rsiSeries = TechnicalAnalysisEngine.calculateWilderRsiSeries(closes, 14);
    final double rsi = rsiSeries.last;
    final double atr = TechnicalAnalysisEngine.calculateWilderAtr(candles, 14);
    final double adx = TechnicalAnalysisEngine.calculateAdx(candles, 14);
    final double vwap = TechnicalAnalysisEngine.calculateVwap(
      candles.length > 60 ? candles.sublist(candles.length - 60) : candles,
    );
    final double avgVol20 = TechnicalAnalysisEngine.calculateSma(volumes, 20);

    // StochRSI (14, 3, 3)
    final stoch = _calculateStochRsi(rsiSeries);
    final double stochK = stoch['k']!;
    final double stochD = stoch['d']!;
    final double prevK = stoch['prevK']!;
    final double prevD = stoch['prevD']!;

    // Bollinger Bands & Bandwidth Squeeze
    final bbInfo = _calculateBollingerSqueeze(closes);
    final double bbUpper = bbInfo['upper']!;
    final double bbLower = bbInfo['lower']!;
    final double bbBwPct = bbInfo['bwPct']!;
    final bool isSqueeze = bbInfo['isSqueeze'] == 1.0;

    final List<ScalpStrategyHit> hits = [];

    // ------------------------------------------------------------------
    // Strategy 1: VWAP + EMA 9/21 Momentum Pullback
    // ------------------------------------------------------------------
    double vwapEmaScore = 0.0;
    String vwapBias = 'NEUTRAL';
    String vwapDesc = 'لا يوجد ارتداد واضح على VWAP/EMA9 الآن.';

    final bool bullishStack = ema5 > ema9 && ema9 > ema21 && price > vwap;
    final bool bearishStack = ema5 < ema9 && ema9 < ema21 && price < vwap;
    final bool dippedToEma = prev.low <= ema9 * 1.0015 || last.low <= ema9 * 1.0015 || last.low <= vwap * 1.0015;
    final bool bouncedToEma = prev.high >= ema9 * 0.9985 || last.high >= ema9 * 0.9985 || last.high >= vwap * 0.9985;

    if (bullishStack && last.isBullish && dippedToEma) {
      vwapEmaScore = 0.85;
      vwapBias = 'BUY';
      vwapDesc = 'ارتداد صاعد مثالي من EMA9/VWAP مع تكدس صاعد للمتوسطات.';
    } else if (bearishStack && !last.isBullish && bouncedToEma) {
      vwapEmaScore = -0.85;
      vwapBias = 'SELL';
      vwapDesc = 'ارتداد هابط من EMA9/VWAP تحت الضغط البيعي.';
    } else if (ema9 > ema21 && price > vwap) {
      vwapEmaScore = 0.35;
      vwapBias = 'BUY';
      vwapDesc = 'زخم صاعد فوق VWAP و EMA21.';
    } else if (ema9 < ema21 && price < vwap) {
      vwapEmaScore = -0.35;
      vwapBias = 'SELL';
      vwapDesc = 'زخم هابط تحت VWAP و EMA21.';
    }

    hits.add(ScalpStrategyHit(
      id: 'vwap_ema',
      name: 'ارتداد VWAP + EMA9/21',
      bias: vwapBias,
      strength: vwapEmaScore.abs(),
      description: vwapDesc,
    ));

    // ------------------------------------------------------------------
    // Strategy 2: Bollinger Bands Squeeze Breakout
    // ------------------------------------------------------------------
    double squeezeScore = 0.0;
    String squeezeBias = 'NEUTRAL';
    String squeezeDesc = isSqueeze
        ? 'انكماش بولنجر نشط (Bandwidth ${bbBwPct.toStringAsFixed(2)}%) — ترقّب الانفجار.'
        : 'النطاق السعري طبيعي بدون انكماش.';

    final bool volConfirm = avgVol20 > 0 && last.volume >= avgVol20 * 1.15;
    if (isSqueeze && last.close > bbUpper && adx >= 18.0) {
      squeezeScore = volConfirm ? 0.95 : 0.70;
      squeezeBias = 'BUY';
      squeezeDesc = 'انفجار سعري صاعد بعد انكماش بولنجر مع تأكيد ADX=${adx.toStringAsFixed(1)}.';
    } else if (isSqueeze && last.close < bbLower && adx >= 18.0) {
      squeezeScore = volConfirm ? -0.95 : -0.70;
      squeezeBias = 'SELL';
      squeezeDesc = 'انفجار سعري هابط بعد انكماش بولنجر مع تأكيد ADX=${adx.toStringAsFixed(1)}.';
    }

    hits.add(ScalpStrategyHit(
      id: 'bb_squeeze',
      name: 'انفجار بولنجر (BB Squeeze)',
      bias: squeezeBias,
      strength: squeezeScore.abs(),
      description: squeezeDesc,
    ));

    // ------------------------------------------------------------------
    // Strategy 3: Micro Liquidity Sweep (Stop-Hunt Reversal)
    // ------------------------------------------------------------------
    double sweepScore = 0.0;
    String sweepBias = 'NEUTRAL';
    String sweepDesc = 'لا توجد مصيدة سيولة سريعة في آخر شمعتين.';

    final priorWindow = candles.sublist(max(0, candles.length - 22), candles.length - 2);
    final priorLow = priorWindow.map((c) => c.low).reduce(min);
    final priorHigh = priorWindow.map((c) => c.high).reduce(max);
    final body = (last.close - last.open).abs();
    final lowerWick = min(last.close, last.open) - last.low;
    final upperWick = last.high - max(last.close, last.open);

    if (last.low < priorLow && last.close > priorLow && lowerWick > body * 1.1) {
      sweepScore = 0.90;
      sweepBias = 'BUY';
      sweepDesc = 'قنص سيولة تحت القاع (${priorLow.toStringAsFixed(2)}) وإغلاق ارتدادي سريع.';
    } else if (last.high > priorHigh && last.close < priorHigh && upperWick > body * 1.1) {
      sweepScore = -0.90;
      sweepBias = 'SELL';
      sweepDesc = 'قنص سيولة فوق القمة (${priorHigh.toStringAsFixed(2)}) وإغلاق تصريفي سريع.';
    }

    hits.add(ScalpStrategyHit(
      id: 'liquidity_sweep',
      name: 'مصيدة السيولة السريعة',
      bias: sweepBias,
      strength: sweepScore.abs(),
      description: sweepDesc,
    ));

    // ------------------------------------------------------------------
    // Strategy 4: StochRSI Cross + Order Flow Imbalance
    // ------------------------------------------------------------------
    double stochFlowScore = 0.0;
    String stochBias = 'NEUTRAL';
    String stochDesc = 'StochRSI متوازن (K=${stochK.toStringAsFixed(0)} / D=${stochD.toStringAsFixed(0)}).';

    final bool crossUp = stochK > stochD && prevK <= prevD && stochK < 40.0;
    final bool crossDown = stochK < stochD && prevK >= prevD && stochK > 60.0;

    if (crossUp) {
      stochFlowScore += 0.55;
      stochBias = 'BUY';
      stochDesc = 'تقاطع StochRSI صاعد من تشبع بيعي (K=${stochK.toStringAsFixed(0)}).';
    } else if (crossDown) {
      stochFlowScore -= 0.55;
      stochBias = 'SELL';
      stochDesc = 'تقاطع StochRSI هابط من تشبع شرائي (K=${stochK.toStringAsFixed(0)}).';
    }

    if (orderFlow.hasCryptoOrderFlow) {
      stochFlowScore += (orderFlow.bidAskImbalance * 0.55);
      if (orderFlow.bidAskImbalance.abs() > 0.18) {
        stochBias = orderFlow.bidAskImbalance > 0 ? 'BUY' : 'SELL';
        stochDesc += ' | سيولة دفتر الأوامر: ${(orderFlow.bidAskImbalance * 100).toStringAsFixed(0)}%';
      }
    }
    stochFlowScore = stochFlowScore.clamp(-1.0, 1.0);

    hits.add(ScalpStrategyHit(
      id: 'stoch_orderflow',
      name: 'StochRSI + تدفق الأوامر',
      bias: stochBias,
      strength: stochFlowScore.abs(),
      description: stochDesc,
    ));

    // ------------------------------------------------------------------
    // Combine into Adaptive Factors & Compute Net Score
    // ------------------------------------------------------------------
    final double htfScore = mtfContext?.alignmentScore ?? 0.0;
    final factorScores = <String, double>{
      'trendMtf': htfScore,
      'smcStructure': squeezeScore.abs() >= sweepScore.abs() ? squeezeScore : sweepScore,
      'momentum': vwapEmaScore,
      'volumeFlow': stochFlowScore,
      'liquiditySweep': sweepScore,
      'macro': orderFlow.hasDxyContext
          ? (orderFlow.dxyTrend == 'BULLISH' ? -0.6 : (orderFlow.dxyTrend == 'BEARISH' ? 0.6 : 0.0))
          : 0.0,
    };

    final wSum = max(0.01, weights.weightSum);
    final double netScore = (
      (factorScores['trendMtf']! * weights.trendMtfWeight) +
      (factorScores['smcStructure']! * weights.smcStructureWeight) +
      (factorScores['momentum']! * weights.momentumWeight) +
      (factorScores['volumeFlow']! * weights.volumeFlowWeight) +
      (factorScores['liquiditySweep']! * weights.liquiditySweepWeight) +
      (factorScores['macro']! * weights.macroWeight)
    ) / wSum;

    String decision = netScore >= 0 ? 'BUY' : 'SELL';
    final bool isBuy = decision == 'BUY';

    // Ultra-tight scalping entry, SL, TP levels
    final double entryFrom = isBuy ? price - (atr * 0.15) : price;
    final double entryTo = isBuy ? price : price + (atr * 0.15);

    final double slDist = max(atr * 1.05, price * 0.0012);
    final double stopLoss = isBuy ? (price - slDist) : (price + slDist);
    final double tp1 = isBuy ? (price + slDist * 1.35) : (price - slDist * 1.35);
    final double tp2 = isBuy ? (price + slDist * 2.15) : (price - slDist * 2.15);
    final double tp3 = isBuy ? (price + slDist * 3.00) : (price - slDist * 3.00);

    // ------------------------------------------------------------------
    // Mandatory Spread & Fee Viability Filter + Chop Filter
    // ------------------------------------------------------------------
    final double spreadPct = orderFlow.liveSpreadPercent > 0
        ? orderFlow.liveSpreadPercent
        : (symbol.contains('XAU') || symbol.contains('EUR') ? 0.025 : 0.020);
    final double expectedRewardPct = price > 0 ? ((tp1 - price).abs() / price) * 100.0 : 0.0;
    final bool passesSpread = expectedRewardPct >= max(spreadPct * 2.5, 0.08);

    String waitReason = '';
    if (!passesSpread) {
      decision = 'WAIT';
      waitReason =
          'فلتر السبريد والعمولات: الهدف السريع المتوقع (${expectedRewardPct.toStringAsFixed(2)}%) ضيق مقارنة بتكلفة السبريد والرسوم (${spreadPct.toStringAsFixed(3)}%).';
    } else if (adx < 15.5 && squeezeScore == 0.0 && sweepScore == 0.0) {
      decision = 'WAIT';
      waitReason =
          'السوق ميت تذبذبياً على الفريم السريع (ADX=${adx.toStringAsFixed(1)} < 15.5) دون انفجار بولنجر أو كنس سيولة.';
    } else if (netScore.abs() < 0.18) {
      decision = 'WAIT';
      waitReason =
          'تعارض بين استراتيجيات السكالبينج الأربع (صافي التصويت ${(netScore * 100).toStringAsFixed(0)}%)؛ يُفضل انتظار إشارة متوافقة.';
    } else if (mtfContext != null &&
        ((isBuy && mtfContext.alignmentScore < -0.55) ||
         (!isBuy && mtfContext.alignmentScore > 0.55)) &&
        sweepScore == 0.0) {
      decision = 'WAIT';
      waitReason =
          'الدخول السريع يعاكس موجة قوية في الفريم الأعلى (${mtfContext.summary}) بدون مصيدة سيولة مؤكدة.';
    } else if (backtest != null && backtest.totalSignals >= 5 && backtest.winRate < 42.0) {
      decision = 'WAIT';
      waitReason =
          'الاختبار التاريخي السريع حقق نسبة نجاح منخفضة (${backtest.winRate.toStringAsFixed(0)}%) على آخر ${backtest.sampleCandles} شمعة.';
    }

    int confidence = (52 + (netScore.abs() * 52)).round().clamp(45, 95);
    if (squeezeScore.abs() > 0.8 || sweepScore.abs() > 0.8) {
      confidence = min(96, confidence + 5);
    }
    if (decision == 'WAIT') {
      confidence = min(58, confidence);
    }

    return ScalpEvaluation(
      direction: decision,
      netScore: netScore,
      confidence: confidence,
      atr: atr,
      adx: adx,
      rsi: rsi,
      ema9: ema9,
      ema21: ema21,
      vwap: vwap,
      stochK: stochK,
      stochD: stochD,
      isSqueezeActive: isSqueeze,
      bbBandwidthPct: bbBwPct,
      spreadPct: spreadPct,
      expectedRewardPct: expectedRewardPct,
      passesSpreadFilter: passesSpread,
      entryFrom: entryFrom,
      entryTo: entryTo,
      stopLoss: stopLoss,
      tp1: tp1,
      tp2: tp2,
      tp3: tp3,
      waitReason: waitReason,
      hits: hits,
      factorScores: factorScores,
    );
  }

  /// Fast Historical Micro-Backtest specifically for Scalping Timeframes
  static BacktestSummary runScalpMicroBacktest({
    required String symbol,
    required List<CandleData> candles,
    AdaptiveWeights weights = const AdaptiveWeights(),
  }) {
    if (candles.length < 70) {
      return BacktestSummary(
        sampleCandles: candles.length,
        totalSignals: 0,
        wins: 0,
        losses: 0,
        winRate: 0.0,
        profitFactor: 1.0,
      );
    }

    int wins = 0;
    int losses = 0;
    double grossProfit = 0.0;
    double grossLoss = 0.0;

    int i = 45;
    final int endIdx = candles.length - 12;

    while (i < endIdx) {
      final slice = candles.sublist(max(0, i - 60), i + 1);
      final eval = evaluateScalpSetup(symbol: symbol, candles: slice, weights: weights);

      if (eval.direction == 'BUY' || eval.direction == 'SELL') {
        final isBuy = eval.direction == 'BUY';
        final entry = candles[i].close;
        final slDist = (entry - eval.stopLoss).abs();
        final tpDist = (eval.tp1 - entry).abs();

        bool resolved = false;
        for (int k = i + 1; k < min(candles.length, i + 15); k++) {
          final future = candles[k];
          if (isBuy) {
            if (future.low <= eval.stopLoss) {
              losses++;
              grossLoss += slDist;
              resolved = true;
              break;
            } else if (future.high >= eval.tp1) {
              wins++;
              grossProfit += tpDist;
              resolved = true;
              break;
            }
          } else {
            if (future.high >= eval.stopLoss) {
              losses++;
              grossLoss += slDist;
              resolved = true;
              break;
            } else if (future.low <= eval.tp1) {
              wins++;
              grossProfit += tpDist;
              resolved = true;
              break;
            }
          }
        }
        i += resolved ? 5 : 3;
      } else {
        i += 2;
      }
    }

    final total = wins + losses;
    final winRate = total == 0 ? 0.0 : (wins / total) * 100.0;
    final pf = grossLoss == 0 ? (grossProfit > 0 ? 2.5 : 1.0) : (grossProfit / grossLoss);

    return BacktestSummary(
      sampleCandles: candles.length,
      totalSignals: total,
      wins: wins,
      losses: losses,
      winRate: winRate,
      profitFactor: pf,
    );
  }

  AiAnalysisResult _buildAiResult({
    required String symbol,
    required String timeframe,
    required ScalpEvaluation eval,
    required TechnicalIndicators indicators,
    required ScalpAnalysisDetails scalpDetails,
    required BacktestSummary backtest,
    required MultiTimeframeContext mtfContext,
    required OrderFlowSnapshot orderFlow,
    required AdaptiveWeights weights,
    required int newlyResolvedCount,
    String? dataSourceWarning,
  }) {
    final price = indicators.currentPrice;
    final isWait = eval.direction == 'WAIT';
    final isBuy = eval.direction == 'BUY';

    if (isWait) {
      final slPct = price > 0 ? ((price - eval.stopLoss).abs() / price) * 100.0 : 0.0;
      final tp1Pct = price > 0 ? ((eval.tp1 - price).abs() / price) * 100.0 : 0.0;
      return AiAnalysisResult(
        symbol: symbol,
        indicators: indicators,
        currentPrice: price,
        backtest: backtest,
        mtfContext: mtfContext,
        orderFlow: orderFlow,
        adaptiveWeights: weights,
        newlyResolvedCount: newlyResolvedCount,
        dataSourceWarning: dataSourceWarning,
        scalpDetails: scalpDetails,
        primarySignal: PrimarySignal(
          direction: 'WAIT',
          orderType: 'WAIT_SCALP_TRIGGER',
          entryFrom: eval.entryFrom,
          entryTo: eval.entryTo,
          stopLoss: eval.stopLoss,
          takeProfits: [eval.tp1, eval.tp2, eval.tp3],
          setupDescription: 'وضع حماية السكالبينج (WAIT — $timeframe)',
          favourability: eval.confidence,
          reasoning:
              '${eval.waitReason}\n\n• عرض النطاق BB Bandwidth: ${eval.bbBandwidthPct.toStringAsFixed(2)}% ${eval.isSqueezeActive ? "(انكماش جاهز للانفجار)" : ""}\n• مسافة وقف الخسارة المتوقع (SL): ${slPct.toStringAsFixed(2)}% | هدف TP1 المتوقع: +${tp1Pct.toStringAsFixed(2)}% مقابل سبريد: ${eval.spreadPct.toStringAsFixed(3)}%',
          generalAnalysis:
              'محرك السكالبينج يرفض الدخول قبل التأكيد؛ مستويات الخطة المرجعية محسوبة بدقة لوضعها عند كسر المقاومة/الدعم فقط.',
        ),
        counterTrade: CounterTrade(
          direction: 'WAIT',
          orderType: 'NONE',
          entryFrom: indicators.resistance1,
          entryTo: indicators.support1,
          stopLoss: eval.vwap,
          takeProfit: eval.tp1,
          riskLevel: 'LOW',
          description: 'انتظر إغلاق شمعة سريعة مع انفجار حجم فوق المتوسط 20.',
        ),
        aiRecommendation:
            'مستويات المراقبة عند الكسر: دخول حول ${eval.entryFrom.toStringAsFixed(price < 10 ? 5 : 2)}، وقف خسارة ${eval.stopLoss.toStringAsFixed(price < 10 ? 5 : 2)}، أهداف TP1/TP2/TP3 محسوبة بنسبة عائد 1:1.35 ثم 1:2.15 ثم 1:3.0.',
      );
    }

    final activeHits = eval.hits.where((h) => h.bias == eval.direction && h.strength > 0.3).toList();
    final setupTitle = activeHits.isNotEmpty
        ? 'سكالب $timeframe: ${activeHits.map((h) => h.name).join(' + ')}'
        : 'سكالب زخم سريع ($timeframe)';

    final detailsSummary = eval.hits.map((h) => '• ${h.name}: ${h.description}').join('\n');
    final slPct = price > 0 ? ((price - eval.stopLoss).abs() / price) * 100.0 : 0.0;
    final tp1Pct = price > 0 ? ((eval.tp1 - price).abs() / price) * 100.0 : 0.0;
    final tp2Pct = price > 0 ? ((eval.tp2 - price).abs() / price) * 100.0 : 0.0;

    return AiAnalysisResult(
      symbol: symbol,
      indicators: indicators,
      currentPrice: price,
      backtest: backtest,
      mtfContext: mtfContext,
      orderFlow: orderFlow,
      adaptiveWeights: weights,
      newlyResolvedCount: newlyResolvedCount,
      dataSourceWarning: dataSourceWarning,
      scalpDetails: scalpDetails,
      primarySignal: PrimarySignal(
        direction: eval.direction,
        orderType: isBuy ? 'MARKET_BUY' : 'MARKET_SELL',
        entryFrom: eval.entryFrom,
        entryTo: eval.entryTo,
        stopLoss: eval.stopLoss,
        takeProfits: [eval.tp1, eval.tp2, eval.tp3],
        setupDescription: setupTitle,
        favourability: eval.confidence,
        reasoning:
            'التصويت المرجح للسكالب: ${(eval.netScore * 100).toStringAsFixed(0)}% | المدة المتوقعة: ${scalpDetails.estimatedDuration}\n• مخاطرة الوقف SL: -${slPct.toStringAsFixed(2)}% | TP1 (1:1.35): +${tp1Pct.toStringAsFixed(2)}% | TP2 (1:2.15): +${tp2Pct.toStringAsFixed(2)}%\n$detailsSummary',
        generalAnalysis:
            'فلتر السبريد ناجح: الهدف السريع ${eval.expectedRewardPct.toStringAsFixed(2)}% > 2.5x سبريد (${eval.spreadPct.toStringAsFixed(3)}%). StochRSI: K=${eval.stochK.toStringAsFixed(0)}, D=${eval.stochD.toStringAsFixed(0)}.',
      ),
      counterTrade: CounterTrade(
        direction: isBuy ? 'SELL' : 'BUY',
        orderType: isBuy ? 'SELL_STOP' : 'BUY_STOP',
        entryFrom: eval.stopLoss,
        entryTo: eval.stopLoss,
        stopLoss: isBuy ? eval.stopLoss + eval.atr : eval.stopLoss - eval.atr,
        takeProfit: isBuy ? eval.stopLoss - (eval.atr * 1.6) : eval.stopLoss + (eval.atr * 1.6),
        riskLevel: 'HIGH',
        description: 'خطة عكس سريع فقط إذا تم كسر وقف الخسارة بزخم مضاد قوي.',
      ),
      aiRecommendation:
          'خطة التنفيذ والخروج الدقيقة: ادخل عند ${eval.entryFrom.toStringAsFixed(price < 10 ? 5 : 2)}، ضع وقف الخسارة عند ${eval.stopLoss.toStringAsFixed(price < 10 ? 5 : 2)} (-${slPct.toStringAsFixed(2)}%)، أغلق 50% عند TP1 (${eval.tp1.toStringAsFixed(price < 10 ? 5 : 2)}) وانقل الوقف لنقطة الدخول، واترك الباقي لـ TP2 (${eval.tp2.toStringAsFixed(price < 10 ? 5 : 2)}) ثم TP3 (${eval.tp3.toStringAsFixed(price < 10 ? 5 : 2)}).',
    );
  }

  static String _estimatedDurationForTf(String tf) {
    switch (tf) {
      case '1m':
        return '3 - 15 دقيقة';
      case '3m':
        return '8 - 25 دقيقة';
      case '5m':
      default:
        return '12 - 45 دقيقة';
    }
  }

  static Map<String, double> _calculateStochRsi(List<double> rsis) {
    if (rsis.length < 20) {
      return {'k': 50.0, 'd': 50.0, 'prevK': 50.0, 'prevD': 50.0};
    }
    const int stochLen = 14;
    final List<double> rawK = [];
    for (int i = stochLen - 1; i < rsis.length; i++) {
      final slice = rsis.sublist(i - stochLen + 1, i + 1);
      final minR = slice.reduce(min);
      final maxR = slice.reduce(max);
      final val = maxR == minR ? 50.0 : ((rsis[i] - minR) / (maxR - minR)) * 100.0;
      rawK.add(val.clamp(0.0, 100.0));
    }

    final List<double> kSeries = [];
    for (int i = 2; i < rawK.length; i++) {
      kSeries.add((rawK[i] + rawK[i - 1] + rawK[i - 2]) / 3.0);
    }
    final List<double> dSeries = [];
    for (int i = 2; i < kSeries.length; i++) {
      dSeries.add((kSeries[i] + kSeries[i - 1] + kSeries[i - 2]) / 3.0);
    }

    if (kSeries.length < 2 || dSeries.length < 2) {
      return {'k': 50.0, 'd': 50.0, 'prevK': 50.0, 'prevD': 50.0};
    }

    return {
      'k': kSeries.last,
      'd': dSeries.last,
      'prevK': kSeries[kSeries.length - 2],
      'prevD': dSeries[dSeries.length - 2],
    };
  }

  static Map<String, double> _calculateBollingerSqueeze(List<double> closes) {
    const int period = 20;
    if (closes.length < period + 10) {
      return {'upper': closes.last, 'lower': closes.last, 'bwPct': 0.0, 'isSqueeze': 0.0};
    }

    final List<double> bwHistory = [];
    double lastUpper = closes.last;
    double lastLower = closes.last;

    for (int end = max(period, closes.length - 30); end <= closes.length; end++) {
      final slice = closes.sublist(end - period, end);
      final mid = slice.reduce((a, b) => a + b) / period;
      double variance = 0.0;
      for (final v in slice) {
        variance += pow(v - mid, 2);
      }
      final sd = sqrt(variance / period);
      final up = mid + (2.0 * sd);
      final lo = mid - (2.0 * sd);
      final bw = mid > 0 ? ((up - lo) / mid) * 100.0 : 0.0;
      bwHistory.add(bw);
      if (end == closes.length) {
        lastUpper = up;
        lastLower = lo;
      }
    }

    final double currentBw = bwHistory.last;
    final double minBw = bwHistory.reduce(min);
    final recent3Min = bwHistory.sublist(max(0, bwHistory.length - 4)).reduce(min);
    final bool isSqueeze = minBw > 0 && recent3Min <= minBw * 1.30;

    return {
      'upper': lastUpper,
      'lower': lastLower,
      'bwPct': currentBw,
      'isSqueeze': isSqueeze ? 1.0 : 0.0,
    };
  }

  // ====================================================================
  // DEDICATED 6-STRATEGY SNIPER ENGINE (A+ Confluence + Structural SL + Market Study)
  // ====================================================================

  Future<AiAnalysisResult> analyzeSniper({
    required String symbol,
    required String timeframe, // 1m | 3m | 5m | 15m
    required List<CandleData> candles,
    List<CandleData> anchor15mCandles = const [],
    List<CandleData> anchor1hCandles = const [],
    OrderFlowSnapshot orderFlow = const OrderFlowSnapshot(),
    String? dataSourceWarning,
    bool strictAPlusOnly = true,
  }) async {
    final profileTf = 'sniper_$timeframe';
    final learningOutcome = await _learningService.autoResolvePendingTrades(
      symbol: symbol,
      timeframe: profileTf,
      liveCandles: candles,
    );
    final weights = learningOutcome.updatedWeights;

    final mtfContext = TechnicalAnalysisEngine.evaluateMtf(
      primary: candles,
      h1: anchor15mCandles.isNotEmpty ? anchor15mCandles : candles,
      h4: anchor1hCandles.isNotEmpty ? anchor1hCandles : candles,
      d1: anchor1hCandles.isNotEmpty ? anchor1hCandles : candles,
    );

    final backtest = runScalpMicroBacktest(
      symbol: symbol,
      candles: candles,
      weights: weights,
    );

    final eval = evaluateSniperSetup(
      symbol: symbol,
      timeframe: timeframe,
      candles: candles,
      weights: weights,
      mtfContext: mtfContext,
      orderFlow: orderFlow,
      backtest: backtest,
      strictAPlusOnly: strictAPlusOnly,
    );

    final indicators = TechnicalAnalysisEngine.calculate(
      candles,
      weights: weights,
      mtfContext: mtfContext,
      orderFlow: orderFlow,
      backtest: backtest,
    );

    final scalpDetails = ScalpAnalysisDetails(
      timeframe: timeframe,
      stochK: eval.stochK,
      stochD: eval.stochD,
      isSqueezeActive: eval.isSqueezeActive,
      bbBandwidthPct: eval.bbBandwidthPct,
      spreadPct: eval.spreadPct,
      expectedRewardPct: eval.expectedRewardPct,
      passesSpreadFilter: eval.passesSpreadFilter,
      estimatedDuration: _estimatedDurationForTf(timeframe),
      strategyHits: eval.hits,
      sniperGrade: eval.sniperGrade,
      rvol: eval.rvol,
      confluenceCount: eval.confluenceCount,
      marketRegime: eval.marketRegime,
      marketStudy: eval.marketStudy,
      isSniperMode: true,
    );

    final price = indicators.currentPrice;
    final isWait = eval.direction == 'WAIT';
    final isBuy = eval.direction == 'BUY';
    final dec = price < 10 ? 5 : 2;

    if (isWait) {
      return AiAnalysisResult(
        symbol: symbol,
        indicators: indicators,
        currentPrice: price,
        backtest: backtest,
        mtfContext: mtfContext,
        orderFlow: orderFlow,
        adaptiveWeights: weights,
        newlyResolvedCount: learningOutcome.newlyResolvedCount,
        dataSourceWarning: dataSourceWarning,
        scalpDetails: scalpDetails,
        primarySignal: PrimarySignal(
          direction: 'WAIT',
          orderType: 'WAIT_SNIPER_CONFLUENCE',
          entryFrom: eval.entryFrom,
          entryTo: eval.entryTo,
          stopLoss: eval.stopLoss,
          takeProfits: [eval.tp1, eval.tp2, eval.tp3],
          setupDescription: 'قناص السوق ($timeframe — ${eval.sniperGrade}) | توافق ${eval.confluenceCount}/6',
          favourability: eval.confidence,
          reasoning: '${eval.waitReason}\n\n${eval.marketStudy}',
          generalAnalysis: eval.marketStudy,
        ),
        counterTrade: CounterTrade(
          direction: 'WAIT',
          orderType: 'NONE',
          entryFrom: eval.entryFrom,
          entryTo: eval.entryTo,
          stopLoss: eval.stopLoss,
          takeProfit: eval.tp1,
          riskLevel: 'LOW',
          description: 'في انتظار تحقق توافق القناص المطلوب.',
        ),
        aiRecommendation: 'خطة القناص المرجعية عند الانفجار: دخول ${eval.entryFrom.toStringAsFixed(dec)} | SL ${eval.stopLoss.toStringAsFixed(dec)} | TP1 ${eval.tp1.toStringAsFixed(dec)}.',
      );
    }

    final activeNames = eval.hits
        .where((h) => h.bias == eval.direction && h.strength > 0.25)
        .map((h) => h.name)
        .take(3)
        .join(' + ');

    return AiAnalysisResult(
      symbol: symbol,
      indicators: indicators,
      currentPrice: price,
      backtest: backtest,
      mtfContext: mtfContext,
      orderFlow: orderFlow,
      adaptiveWeights: weights,
      newlyResolvedCount: learningOutcome.newlyResolvedCount,
      dataSourceWarning: dataSourceWarning,
      scalpDetails: scalpDetails,
      primarySignal: PrimarySignal(
        direction: eval.direction,
        orderType: isBuy ? 'MARKET_BUY' : 'MARKET_SELL',
        entryFrom: eval.entryFrom,
        entryTo: eval.entryTo,
        stopLoss: eval.stopLoss,
        takeProfits: [eval.tp1, eval.tp2, eval.tp3],
        setupDescription: 'صفقة قناص ${eval.sniperGrade} ($timeframe | ${eval.confluenceCount}/6): $activeNames',
        favourability: eval.confidence,
        reasoning: 'قوة التوافق: ${eval.confluenceCount}/6 | سيولة RVOL: ${eval.rvol.toStringAsFixed(2)}x | النظام: ${eval.marketRegime}\n${eval.marketStudy}',
        generalAnalysis: eval.marketStudy,
      ),
      counterTrade: CounterTrade(
        direction: isBuy ? 'SELL' : 'BUY',
        orderType: isBuy ? 'SELL_STOP' : 'BUY_STOP',
        entryFrom: eval.stopLoss,
        entryTo: eval.stopLoss,
        stopLoss: isBuy ? eval.stopLoss + eval.atr : eval.stopLoss - eval.atr,
        takeProfit: isBuy ? eval.stopLoss - (eval.atr * 1.8) : eval.stopLoss + (eval.atr * 1.8),
        riskLevel: 'HIGH',
        description: 'إشارة تحوط فقط إذا انكسر الوقف الهيكلي بسيولة RVOL مرتفعة.',
      ),
      aiRecommendation: 'توجيه القناص (${eval.sniperGrade}): أغلق 50% عند TP1 (${eval.tp1.toStringAsFixed(dec)}) وانقل الوقف الهيكلي لنقطة الدخول، وتابع لـ TP2 (${eval.tp2.toStringAsFixed(dec)}) ثم TP3 (${eval.tp3.toStringAsFixed(dec)}).',
    );
  }

  /// Evaluates 6 institutional Sniper strategies with 2-bar Liquidity Sweep, FVG Imbalance,
  /// RVOL Surge BOS, Structural Smart Stop Loss, and Grade A+/A/B Confluence Scoring.
  static ScalpEvaluation evaluateSniperSetup({
    required String symbol,
    String timeframe = '5m',
    required List<CandleData> candles,
    AdaptiveWeights weights = const AdaptiveWeights(),
    MultiTimeframeContext? mtfContext,
    OrderFlowSnapshot orderFlow = const OrderFlowSnapshot(),
    BacktestSummary? backtest,
    bool strictAPlusOnly = false,
  }) {
    final base = evaluateScalpSetup(
      symbol: symbol,
      candles: candles,
      weights: weights,
      mtfContext: mtfContext,
      orderFlow: orderFlow,
      backtest: backtest,
    );

    if (candles.length < 35) {
      return ScalpEvaluation(
        direction: 'WAIT',
        netScore: 0.0,
        confidence: 0,
        atr: 0.0,
        adx: 0.0,
        rsi: 50.0,
        ema9: 0.0,
        ema21: 0.0,
        vwap: 0.0,
        stochK: 50.0,
        stochD: 50.0,
        isSqueezeActive: false,
        bbBandwidthPct: 0.0,
        spreadPct: base.spreadPct,
        expectedRewardPct: 0.0,
        passesSpreadFilter: false,
        entryFrom: 0.0,
        entryTo: 0.0,
        stopLoss: 0.0,
        tp1: 0.0,
        tp2: 0.0,
        tp3: 0.0,
        waitReason: base.waitReason,
        hits: base.hits,
        factorScores: base.factorScores,
        sniperGrade: 'WAIT',
        rvol: 1.0,
        confluenceCount: 0,
        marketRegime: 'بيانات غير كافية',
        marketStudy: 'بيانات الشموع أقل من 35 شمعة لإجراء دراسة القناص.',
      );
    }

    final price = candles.last.close;
    final last = candles.last;
    final prev = candles[candles.length - 2];
    final prev2 = candles[candles.length - 3];
    final volumes = candles.map((c) => c.volume).toList();
    final avgVol20 = TechnicalAnalysisEngine.calculateSma(volumes, 20);
    final double rvol = avgVol20 > 0 ? (last.volume / avgVol20) : 1.0;

    // Clone base hits and upgrade Strategy 3 to 2-Bar Liquidity Sweep + Confirmation
    final List<ScalpStrategyHit> hits = List<ScalpStrategyHit>.from(base.hits);
    final priorWindow = candles.sublist(max(0, candles.length - 24), candles.length - 2);
    final priorLow = priorWindow.map((c) => c.low).reduce(min);
    final priorHigh = priorWindow.map((c) => c.high).reduce(max);
    final bool twoBarBullSweep =
        prev.low < priorLow && prev.close >= priorLow && last.isBullish && last.close > prev.high;
    final bool twoBarBearSweep =
        prev.high > priorHigh && prev.close <= priorHigh && !last.isBullish && last.close < prev.low;

    double upgradedSweepScore = 0.0;
    final sweepIdx = hits.indexWhere((h) => h.id == 'liquidity_sweep');
    if (sweepIdx != -1) {
      if (hits[sweepIdx].bias == 'BUY') upgradedSweepScore = hits[sweepIdx].strength;
      if (hits[sweepIdx].bias == 'SELL') upgradedSweepScore = -hits[sweepIdx].strength;
      if (twoBarBullSweep) {
        upgradedSweepScore = 0.95;
        hits[sweepIdx] = const ScalpStrategyHit(
          id: 'liquidity_sweep',
          name: 'مصيدة السيولة (شمعتان + MSS)',
          bias: 'BUY',
          strength: 0.95,
          description: 'كسر وهمي لقاع السيولة تبعته شمعة ابتلاعية صاعدة تؤكد تغيير الهيكل.',
        );
      } else if (twoBarBearSweep) {
        upgradedSweepScore = -0.95;
        hits[sweepIdx] = const ScalpStrategyHit(
          id: 'liquidity_sweep',
          name: 'مصيدة السيولة (شمعتان + MSS)',
          bias: 'SELL',
          strength: 0.95,
          description: 'كسر وهمي لقمة السيولة تبعته شمعة تصريف هابطة تؤكد تغيير الهيكل.',
        );
      }
    }

    // Strategy 5: 3-Candle FVG Imbalance Sniper + Rejection
    double fvgScore = 0.0;
    String fvgBias = 'NEUTRAL';
    String fvgDesc = 'لا توجد فجوة قيمة عادلة (FVG) نشطة قيد الاختبار.';
    for (int j = candles.length - 8; j <= candles.length - 2; j++) {
      if (j < 2) continue;
      final c1 = candles[j - 2];
      final c2 = candles[j - 1];
      final c3 = candles[j];
      final bullImpulse = (c2.close - c2.open) > (base.atr * 0.65);
      final bearImpulse = (c2.open - c2.close) > (base.atr * 0.65);
      if (bullImpulse && c1.high < c3.low && last.low <= c3.low && last.close >= c1.high && last.isBullish) {
        fvgScore = 0.88;
        fvgBias = 'BUY';
        fvgDesc = 'ارتداد من فجوة قيمة عادلة صاعدة FVG [${c1.high.toStringAsFixed(2)} - ${c3.low.toStringAsFixed(2)}].';
        break;
      } else if (bearImpulse && c1.low > c3.high && last.high >= c3.high && last.close <= c1.low && !last.isBullish) {
        fvgScore = -0.88;
        fvgBias = 'SELL';
        fvgDesc = 'رفض سعري من فجوة قيمة عادلة هابطة FVG [${c3.high.toStringAsFixed(2)} - ${c1.low.toStringAsFixed(2)}].';
        break;
      }
    }
    hits.add(ScalpStrategyHit(
      id: 'fvg_sniper',
      name: 'قناص فجوات القيمة (FVG)',
      bias: fvgBias,
      strength: fvgScore.abs(),
      description: fvgDesc,
    ));

    // Strategy 6: RVOL Volume Surge + 12-Bar Micro-Structure Breakout (BOS)
    double bosScore = 0.0;
    String bosBias = 'NEUTRAL';
    String bosDesc = 'السيولة النسبية RVOL=${rvol.toStringAsFixed(2)}x بدون كسر هيكلي اندفاعي.';
    final recent12 = candles.sublist(max(0, candles.length - 13), candles.length - 1);
    final high12 = recent12.map((c) => c.high).reduce(max);
    final low12 = recent12.map((c) => c.low).reduce(min);

    if (rvol >= 1.30 && last.close > high12 && last.isBullish) {
      bosScore = rvol >= 1.60 ? 0.95 : 0.80;
      bosBias = 'BUY';
      bosDesc = 'كسر هيكل صاعد BOS فوق ${high12.toStringAsFixed(2)} بسيولة RVOL=${rvol.toStringAsFixed(2)}x 🔥.';
    } else if (rvol >= 1.30 && last.close < low12 && !last.isBullish) {
      bosScore = rvol >= 1.60 ? -0.95 : -0.80;
      bosBias = 'SELL';
      bosDesc = 'كسر هيكل هابط BOS تحت ${low12.toStringAsFixed(2)} بسيولة RVOL=${rvol.toStringAsFixed(2)}x 🔥.';
    } else if (rvol >= 1.45 && last.close > prev2.high && last.isBullish) {
      bosScore = 0.50;
      bosBias = 'BUY';
      bosDesc = 'طفرة حجم شرائي RVOL=${rvol.toStringAsFixed(2)}x مع زخم إغلاق إيجابي.';
    } else if (rvol >= 1.45 && last.close < prev2.low && !last.isBullish) {
      bosScore = -0.50;
      bosBias = 'SELL';
      bosDesc = 'طفرة حجم بيعي RVOL=${rvol.toStringAsFixed(2)}x مع زخم إغلاق سلبي.';
    }
    hits.add(ScalpStrategyHit(
      id: 'rvol_bos',
      name: 'انفجار السيولة RVOL + BOS',
      bias: bosBias,
      strength: bosScore.abs(),
      description: bosDesc,
    ));

    // Recompute Weighted Sniper Score across 6 factors
    final double sniperNetScore = ((base.netScore * 0.65) +
            ((fvgScore + bosScore + upgradedSweepScore) / 3.0) * 0.35)
        .clamp(-1.0, 1.0);

    String biasDir = sniperNetScore >= 0 ? 'BUY' : 'SELL';
    final bool isBuy = biasDir == 'BUY';
    final int confluence = hits.where((h) => h.bias == biasDir && h.strength >= 0.30).length;

    // Structural Smart Stop Loss behind recent 6-candle swing extreme
    final swing6 = candles.sublist(max(0, candles.length - 6));
    final double swingLow = swing6.map((c) => c.low).reduce(min);
    final double swingHigh = swing6.map((c) => c.high).reduce(max);
    final double minSl = max(base.atr * 1.05, price * 0.0012);
    final double maxSl = max(base.atr * 2.15, minSl * 1.5);
    final double rawStructDist = isBuy
        ? ((price - swingLow) + base.atr * 0.30)
        : ((swingHigh - price) + base.atr * 0.30);
    final double slDist = rawStructDist.clamp(minSl, maxSl).toDouble();

    final double entryFrom = isBuy ? price - (base.atr * 0.12) : price;
    final double entryTo = isBuy ? price : price + (base.atr * 0.12);
    final double sl = isBuy ? (price - slDist) : (price + slDist);
    final double tp1 = isBuy ? (price + slDist * 1.45) : (price - slDist * 1.45);
    final double tp2 = isBuy ? (price + slDist * 2.35) : (price - slDist * 2.35);
    final double tp3 = isBuy ? (price + slDist * 3.40) : (price - slDist * 3.40);
    final double rewardPct = price > 0 ? ((tp1 - price).abs() / price) * 100.0 : 0.0;
    final bool passesSpread = rewardPct >= max(base.spreadPct * 2.5, 0.08);

    // Determine Sniper Grade (A+ / A / B / WAIT)
    String grade;
    if (!passesSpread || base.adx < 15.0 && !base.isSqueezeActive && upgradedSweepScore == 0.0) {
      grade = 'WAIT';
    } else if (confluence >= 3 && sniperNetScore.abs() >= 0.38 && rvol >= 1.15 && base.adx >= 18.0) {
      grade = 'A+';
    } else if (confluence >= 2 && sniperNetScore.abs() >= 0.24) {
      grade = 'A';
    } else if (sniperNetScore.abs() >= 0.16) {
      grade = 'B';
    } else {
      grade = 'WAIT';
    }

    String finalDir = biasDir;
    String waitReason = '';
    if (grade == 'WAIT') {
      finalDir = 'WAIT';
      waitReason = base.waitReason.isNotEmpty
          ? base.waitReason
          : 'التوافق الحالي ($confluence/6) لا يكفي لصفقة قناص منضبطة.';
    } else if (strictAPlusOnly && grade != 'A+') {
      finalDir = 'WAIT';
      waitReason = 'وضع القناص الصارم (A+ Only) مفعّل — التصنيف الحالي ($grade) بتوافق $confluence/6 وسيولة RVOL=${rvol.toStringAsFixed(2)}x لم يصل بعد لرتبة A+ النارية.';
    } else if (mtfContext != null &&
        ((isBuy && mtfContext.alignmentScore < -0.55) || (!isBuy && mtfContext.alignmentScore > 0.55)) &&
        upgradedSweepScore == 0.0) {
      finalDir = 'WAIT';
      grade = 'WAIT';
      waitReason = 'الإشارة تعاكس الأطر الزمنية الكبرى (${mtfContext.summary}) بدون مصيدة سيولة مؤكدة.';
    }

    // Market Regime + Study Summary
    String regime;
    if (base.isSqueezeActive) {
      regime = 'تجميع انكماشي جاهز للانفجار (Squeeze)';
    } else if (rvol >= 1.45 && base.adx >= 22.0) {
      regime = 'انفجار سيولة وزخم مؤسسي 🔥';
    } else if (base.adx >= 20.0) {
      regime = 'اتجاه نشط (Trending)';
    } else {
      regime = 'تذبذب عرضي ضعيف (Range)';
    }

    final study =
        '• حالة السوق ($timeframe): $regime | قوة الاتجاه ADX=${base.adx.toStringAsFixed(1)} | ATR=${base.atr.toStringAsFixed(price < 10 ? 5 : 2)}\n'
        '• السيولة النسبية (RVOL): ${rvol.toStringAsFixed(2)}x مقارنة بمتوسط 20 شمعة ${rvol >= 1.3 ? "(دخول مؤسسي قوي ✅)" : "(سيولة متوسطة)"}\n'
        '• توافق الاستراتيجيات الست: $confluence من أصل 6 باتجاه $biasDir (الرتبة: $grade)\n'
        '• الأطر الداعمة (MTF): ${mtfContext?.summary ?? "غير متاح"} | فلتر السبريد: ${passesSpread ? "ناجح (${rewardPct.toStringAsFixed(2)}%)" : "ضيق"}';

    int confidence = (54 + (sniperNetScore.abs() * 48) + (confluence * 4)).round().clamp(45, 97);
    if (grade == 'A+') confidence = max(confidence, 85);
    if (finalDir == 'WAIT') confidence = min(62, confidence);

    return ScalpEvaluation(
      direction: finalDir,
      netScore: sniperNetScore,
      confidence: confidence,
      atr: base.atr,
      adx: base.adx,
      rsi: base.rsi,
      ema9: base.ema9,
      ema21: base.ema21,
      vwap: base.vwap,
      stochK: base.stochK,
      stochD: base.stochD,
      isSqueezeActive: base.isSqueezeActive,
      bbBandwidthPct: base.bbBandwidthPct,
      spreadPct: base.spreadPct,
      expectedRewardPct: rewardPct,
      passesSpreadFilter: passesSpread,
      entryFrom: entryFrom,
      entryTo: entryTo,
      stopLoss: sl,
      tp1: tp1,
      tp2: tp2,
      tp3: tp3,
      waitReason: waitReason,
      hits: hits,
      factorScores: base.factorScores,
      sniperGrade: grade,
      rvol: rvol,
      confluenceCount: confluence,
      marketRegime: regime,
      marketStudy: study,
    );
  }
}
