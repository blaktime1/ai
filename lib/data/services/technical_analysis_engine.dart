import 'dart:math';
import '../models/candle_data.dart';
import '../models/learning_models.dart';

class TechnicalIndicators {
  final double currentPrice;
  final double rsi;
  final double adx;
  final double ema9;
  final double ema21;
  final double sma50;
  final double sma200;
  final double atr;
  final double vwap;
  final double vpoc; // Volume Profile Point of Control
  final double macdLine;
  final double macdSignal;
  final double macdHist;
  final double bbUpper;
  final double bbMiddle;
  final double bbLower;
  final double support1;
  final double support2;
  final double resistance1;
  final double resistance2;
  final double fib236;
  final double fib382;
  final double fib500;
  final double fib618;
  final double fib786;
  final String orderBlockType;
  final double orderBlockLow;
  final double orderBlockHigh;
  final bool hasValidOrderBlock;
  final double fvgLow;
  final double fvgHigh;
  final bool hasActiveFvg;
  final String structureBreak; // BULLISH_BOS, BEARISH_BOS, NONE
  final String liquiditySweep; // BULLISH_SWEEP, BEARISH_SWEEP, NONE
  final String rsiDivergence; // BULLISH_DIV, BEARISH_DIV, NONE
  final String trendDirection; // BULLISH, BEARISH, RANGING
  final String dominantCandlePattern;
  final double volumeChange;
  final int confidenceScore;
  final String recommendedDecision; // BUY, SELL, WAIT
  final double netWeightedScore; // -1.0 to +1.0
  final Map<String, double> factorScores; // [-1.0 .. +1.0]
  final String waitReason;

  TechnicalIndicators({
    required this.currentPrice,
    required this.rsi,
    required this.adx,
    required this.ema9,
    required this.ema21,
    required this.sma50,
    required this.sma200,
    required this.atr,
    required this.vwap,
    required this.vpoc,
    required this.macdLine,
    required this.macdSignal,
    required this.macdHist,
    required this.bbUpper,
    required this.bbMiddle,
    required this.bbLower,
    required this.support1,
    required this.support2,
    required this.resistance1,
    required this.resistance2,
    required this.fib236,
    required this.fib382,
    required this.fib500,
    required this.fib618,
    required this.fib786,
    required this.orderBlockType,
    required this.orderBlockLow,
    required this.orderBlockHigh,
    required this.hasValidOrderBlock,
    required this.fvgLow,
    required this.fvgHigh,
    required this.hasActiveFvg,
    required this.structureBreak,
    required this.liquiditySweep,
    required this.rsiDivergence,
    required this.trendDirection,
    required this.dominantCandlePattern,
    required this.volumeChange,
    required this.confidenceScore,
    required this.recommendedDecision,
    required this.netWeightedScore,
    required this.factorScores,
    required this.waitReason,
  });

  String toPromptSummary() {
    return '''
📊 مؤشرات التحليل الكمي الحقيقية (Real Institutional Engine):
- السعر الحالي: ${currentPrice.toStringAsFixed(3)}
- قرار المحرك التكيفي المبدئي: $recommendedDecision (صافي التصويت المرجح: ${(netWeightedScore * 100).toStringAsFixed(1)}%)
- الاتجاه العام والهيكلي: $trendDirection | قوة الاتجاه (ADX 14): ${adx.toStringAsFixed(1)} ${adx < 18 ? '(سوق عرضي ضعيف - خطر تذبذب)' : '(اتجاه نشط)'}
- مؤشر القوة النسبية (Wilder RSI 14): ${rsi.toStringAsFixed(1)} | دايفرجنس: $rsiDivergence
- مؤشر الماكد الحقيقي (MACD 12,26,9): Line=${macdLine.toStringAsFixed(4)}, Signal=${macdSignal.toStringAsFixed(4)}, Hist=${macdHist.toStringAsFixed(4)}
- السعر الحجمي المرجح (VWAP): ${vwap.toStringAsFixed(3)} | نقطة تمركز السيولة (VPOC): ${vpoc.toStringAsFixed(3)}
- المتوسطات المتحركة: EMA9=${ema9.toStringAsFixed(3)}, EMA21=${ema21.toStringAsFixed(3)}, SMA50=${sma50.toStringAsFixed(3)}, SMA200=${sma200.toStringAsFixed(3)}
- التذبذب الحقيقي (ATR 14): ${atr.toStringAsFixed(3)}
- مستويات الدعم والمقاومة الهيكلية: S1=${support1.toStringAsFixed(3)}, S2=${support2.toStringAsFixed(3)} | R1=${resistance1.toStringAsFixed(3)}, R2=${resistance2.toStringAsFixed(3)}
- مستويات فيبوناتشي: 0.618=${fib618.toStringAsFixed(3)}, 0.5=${fib500.toStringAsFixed(3)}, 0.382=${fib382.toStringAsFixed(3)}
- كسر الهيكل (Structure Break): $structureBreak | مصيدة سيولة (Liquidity Sweep): $liquiditySweep
- كتلة الأوامر الحقيقية (Order Block): $orderBlockType [${orderBlockLow.toStringAsFixed(3)} - ${orderBlockHigh.toStringAsFixed(3)}] (نشطة: $hasValidOrderBlock)
- فجوة القيمة العادلة (FVG): [${fvgLow.toStringAsFixed(3)} - ${fvgHigh.toStringAsFixed(3)}] (مفتوحة: $hasActiveFvg)
- نموذج الشموع: $dominantCandlePattern | تغير الحجم: ${volumeChange > 0 ? '+' : ''}${volumeChange.toStringAsFixed(1)}%
- درجة التوافق المحسوبة: $confidenceScore%
''';
  }
}

class TechnicalAnalysisEngine {
  /// Calculate full institutional technical indicators, SMC, OrderFlow alignment, and Weighted Decision
  static TechnicalIndicators calculate(
    List<CandleData> candles, {
    AdaptiveWeights weights = const AdaptiveWeights(),
    MultiTimeframeContext? mtfContext,
    OrderFlowSnapshot orderFlow = const OrderFlowSnapshot(),
    BacktestSummary? backtest,
  }) {
    if (candles.length < 5) {
      return TechnicalIndicators(
        currentPrice: candles.isNotEmpty ? candles.last.close : 0.0,
        rsi: 50.0,
        adx: 15.0,
        ema9: 0.0,
        ema21: 0.0,
        sma50: 0.0,
        sma200: 0.0,
        atr: 0.0,
        vwap: 0.0,
        vpoc: 0.0,
        macdLine: 0.0,
        macdSignal: 0.0,
        macdHist: 0.0,
        bbUpper: 0.0,
        bbMiddle: 0.0,
        bbLower: 0.0,
        support1: 0.0,
        support2: 0.0,
        resistance1: 0.0,
        resistance2: 0.0,
        fib236: 0.0,
        fib382: 0.0,
        fib500: 0.0,
        fib618: 0.0,
        fib786: 0.0,
        orderBlockType: 'بيانات غير كافية',
        orderBlockLow: 0.0,
        orderBlockHigh: 0.0,
        hasValidOrderBlock: false,
        fvgLow: 0.0,
        fvgHigh: 0.0,
        hasActiveFvg: false,
        structureBreak: 'NONE',
        liquiditySweep: 'NONE',
        rsiDivergence: 'NONE',
        trendDirection: 'NEUTRAL',
        dominantCandlePattern: 'بيانات شموع غير كافية',
        volumeChange: 0.0,
        confidenceScore: 0,
        recommendedDecision: 'WAIT',
        netWeightedScore: 0.0,
        factorScores: const {},
        waitReason: 'لا توجد شموع تاريخية كافية لإجراء تحليل كمي حقيقي.',
      );
    }

    final current = candles.last.close;
    final closes = candles.map((c) => c.close).toList();

    // 1. Real Wilder RSI (14) Series
    final rsiSeries = _calculateWilderRsiSeries(closes, 14);
    final double rsi = rsiSeries.last;

    // 2. EMAs and SMAs
    final double ema9 = _calculateEMA(closes, 9);
    final double ema21 = _calculateEMA(closes, 21);
    final double sma50 = _calculateSMA(closes, min(50, closes.length));
    final double sma200 = _calculateSMA(closes, min(200, closes.length));

    // 3. Real MACD (12, 26, 9) with true EMA-9 Signal
    final macdRes = _calculateRealMacd(closes);
    final double macdLine = macdRes['line']!;
    final double macdSignal = macdRes['signal']!;
    final double macdHist = macdRes['hist']!;

    // 4. Bollinger Bands (20, 2)
    final int bbPeriod = min(20, closes.length);
    final double bbMiddle = _calculateSMA(closes, bbPeriod);
    double varianceSum = 0;
    for (int i = closes.length - bbPeriod; i < closes.length; i++) {
      varianceSum += pow(closes[i] - bbMiddle, 2);
    }
    final double stdDev = sqrt(varianceSum / bbPeriod);
    final double bbUpper = bbMiddle + (stdDev * 2);
    final double bbLower = bbMiddle - (stdDev * 2);

    // 5. Real ATR (14) & ADX (14)
    final double atr = _calculateWilderAtr(candles, 14);
    final double adx = _calculateAdx(candles, 14);

    // 6. VWAP & Volume Profile Point of Control (VPOC)
    final double vwap = _calculateVwap(candles.length > 60 ? candles.sublist(candles.length - 60) : candles);
    final double vpoc = _calculateVpoc(candles.length > 160 ? candles.sublist(candles.length - 160) : candles);

    // 7. Real Swing Highs / Swing Lows (Fractals N=3)
    final swings = _findSwingPoints(candles, lookback: 3);
    final List<int> swingHighIndices = swings['highs']!;
    final List<int> swingLowIndices = swings['lows']!;

    double support1 = candles.reversed.take(40).map((c) => c.low).reduce(min);
    double resistance1 = candles.reversed.take(40).map((c) => c.high).reduce(max);
    if (swingLowIndices.isNotEmpty) {
      final validLows = swingLowIndices.map((idx) => candles[idx].low).where((l) => l <= current * 1.01).toList();
      if (validLows.isNotEmpty) support1 = validLows.last;
    }
    if (swingHighIndices.isNotEmpty) {
      final validHighs = swingHighIndices.map((idx) => candles[idx].high).where((h) => h >= current * 0.99).toList();
      if (validHighs.isNotEmpty) resistance1 = validHighs.last;
    }
    final double support2 = support1 - (atr * 1.5);
    final double resistance2 = resistance1 + (atr * 1.5);

    // 8. Fibonacci Retracements based on macro swing
    double macroLow = candles.reversed.take(100).map((c) => c.low).reduce(min);
    double macroHigh = candles.reversed.take(100).map((c) => c.high).reduce(max);
    final double swingRange = max(atr, macroHigh - macroLow);
    final double fib236 = macroHigh - (swingRange * 0.236);
    final double fib382 = macroHigh - (swingRange * 0.382);
    final double fib500 = macroHigh - (swingRange * 0.500);
    final double fib618 = macroHigh - (swingRange * 0.618);
    final double fib786 = macroHigh - (swingRange * 0.786);

    // 9. Real Break of Structure (BOS) & Unmitigated Order Block Detection
    String structureBreak = 'NONE';
    String obType = 'غير مؤكد';
    double obLow = support1;
    double obHigh = support1 + (atr * 0.5);
    bool hasValidOrderBlock = false;

    if (swingHighIndices.isNotEmpty && current > candles[swingHighIndices.last].high) {
      structureBreak = 'BULLISH_BOS';
    } else if (swingLowIndices.isNotEmpty && current < candles[swingLowIndices.last].low) {
      structureBreak = 'BEARISH_BOS';
    } else if (candles.length > 20) {
      final recentPrevHigh = candles.sublist(max(0, candles.length - 30), candles.length - 5).map((c) => c.high).reduce(max);
      final recentPrevLow = candles.sublist(max(0, candles.length - 30), candles.length - 5).map((c) => c.low).reduce(min);
      if (candles.last.close > recentPrevHigh) {
        structureBreak = 'BULLISH_BOS';
      } else if (candles.last.close < recentPrevLow) {
        structureBreak = 'BEARISH_BOS';
      }
    }

    // Search backwards up to 45 candles for true opposing candle before strong impulse
    final startScan = max(1, candles.length - 45);
    for (int i = candles.length - 3; i >= startScan; i--) {
      final c = candles[i];
      final next = candles[i + 1];
      final nextBody = (next.close - next.open).abs();
      // Bullish Order Block: last bearish candle before strong bullish impulse
      if (!c.isBullish && next.isBullish && nextBody > atr * 0.9 && c.low <= current) {
        // Check if unmitigated (no subsequent candle closed cleanly below c.low)
        bool broken = false;
        for (int k = i + 2; k < candles.length; k++) {
          if (candles[k].close < c.low) {
            broken = true;
            break;
          }
        }
        if (!broken) {
          obType = 'Bullish Demand OB (طلب مؤسسي غير ملموس)';
          obLow = c.low;
          obHigh = c.high;
          hasValidOrderBlock = true;
          break;
        }
      }
      // Bearish Order Block: last bullish candle before strong bearish impulse
      if (c.isBullish && !next.isBullish && nextBody > atr * 0.9 && c.high >= current) {
        bool broken = false;
        for (int k = i + 2; k < candles.length; k++) {
          if (candles[k].close > c.high) {
            broken = true;
            break;
          }
        }
        if (!broken) {
          obType = 'Bearish Supply OB (عرض مؤسسي غير ملموس)';
          obLow = c.low;
          obHigh = c.high;
          hasValidOrderBlock = true;
          break;
        }
      }
    }

    // 10. Real Unmitigated FVG scan over last 35 candles
    double fvgLow = 0.0;
    double fvgHigh = 0.0;
    bool hasActiveFvg = false;
    for (int i = candles.length - 1; i >= max(2, candles.length - 35); i--) {
      final c0 = candles[i - 2];
      final c2 = candles[i];
      if (c2.low > c0.high && (c2.low - c0.high) > atr * 0.15) {
        // Bullish FVG; verify not completely filled yet
        bool filled = false;
        for (int k = i + 1; k < candles.length; k++) {
          if (candles[k].low <= c0.high) {
            filled = true;
            break;
          }
        }
        if (!filled) {
          fvgLow = c0.high;
          fvgHigh = c2.low;
          hasActiveFvg = true;
          break;
        }
      } else if (c0.low > c2.high && (c0.low - c2.high) > atr * 0.15) {
        bool filled = false;
        for (int k = i + 1; k < candles.length; k++) {
          if (candles[k].high >= c0.low) {
            filled = true;
            break;
          }
        }
        if (!filled) {
          fvgLow = c2.high;
          fvgHigh = c0.low;
          hasActiveFvg = true;
          break;
        }
      }
    }
    if (!hasActiveFvg) {
      fvgLow = fib618;
      fvgHigh = fib500;
    }

    // 11. Liquidity Sweep (Stop Hunt) Detection on last 3 candles
    String liquiditySweep = 'NONE';
    final avgVol20 = _calculateSMA(candles.map((c) => c.volume).toList(), min(20, candles.length));
    if (candles.length > 20) {
      final priorSlice = candles.sublist(max(0, candles.length - 35), candles.length - 3);
      if (priorSlice.isNotEmpty) {
        final priorLow = priorSlice.map((c) => c.low).reduce(min);
        final priorHigh = priorSlice.map((c) => c.high).reduce(max);
        final recent3 = candles.sublist(candles.length - 3);
        for (final rc in recent3) {
          if (rc.low < priorLow && rc.close > priorLow && rc.volume >= avgVol20 * 1.1) {
            liquiditySweep = 'BULLISH_SWEEP';
          } else if (rc.high > priorHigh && rc.close < priorHigh && rc.volume >= avgVol20 * 1.1) {
            liquiditySweep = 'BEARISH_SWEEP';
          }
        }
      }
    }

    // 12. RSI Divergence Detection
    String rsiDivergence = _detectRsiDivergence(candles, rsiSeries);

    // 13. Volume Momentum
    final last = candles.last;
    double volChange = 0.0;
    if (avgVol20 > 0) {
      volChange = ((last.volume - avgVol20) / avgVol20) * 100;
    }

    // 14. Trend Classification
    String trend = 'RANGING (نطاق عرضي)';
    if (adx < 18 && liquiditySweep == 'NONE') {
      trend = 'RANGING (سوق متذبذب ضعيف ADX=${adx.toStringAsFixed(1)})';
    } else if (current > ema9 && ema9 > ema21 && current > sma50) {
      trend = 'BULLISH 🟢 (اتجاه صاعد مؤسسي)';
    } else if (current < ema9 && ema9 < ema21 && current < sma50) {
      trend = 'BEARISH 🔴 (اتجاه هابط مؤسسي)';
    } else if (current >= ema21) {
      trend = 'MODERATE BULLISH (صاعد معتدل)';
    } else {
      trend = 'MODERATE BEARISH (هابط معتدل)';
    }

    // 15. Candlestick Pattern
    String pattern = 'حركة توازن (Equilibrium)';
    final body = (last.close - last.open).abs();
    final upperWick = last.high - max(last.close, last.open);
    final lowerWick = min(last.close, last.open) - last.low;
    if (lowerWick > body * 1.8 && upperWick < body * 0.6) {
      pattern = 'شمعة مطرقة صاعدة (Bullish Pin Bar)';
    } else if (upperWick > body * 1.8 && lowerWick < body * 0.6) {
      pattern = 'شمعة شهاب بيعي (Shooting Star)';
    } else if (candles.length >= 2) {
      final prev = candles[candles.length - 2];
      if (!prev.isBullish && last.isBullish && last.close > prev.open && last.open < prev.close) {
        pattern = 'ابتلاع شرائي مؤسسي (Bullish Engulfing)';
      } else if (prev.isBullish && !last.isBullish && last.close < prev.open && last.open > prev.close) {
        pattern = 'ابتلاع بيعي تصريفي (Bearish Engulfing)';
      }
    }

    // 16. Compute 6 Signed Factor Scores [-1.0 .. +1.0] for Adaptive Learning
    // Factor A: Multi-Timeframe & Moving Average Trend
    double trendFactor = 0.0;
    if (current > ema9 && ema9 > ema21) trendFactor += 0.5;
    if (current < ema9 && ema9 < ema21) trendFactor -= 0.5;
    if (current > sma50) {
      trendFactor += 0.25;
    } else {
      trendFactor -= 0.25;
    }
    if (mtfContext != null) {
      trendFactor = (trendFactor * 0.45) + (mtfContext.alignmentScore * 0.55);
    }
    trendFactor = trendFactor.clamp(-1.0, 1.0);

    // Factor B: SMC Structure (BOS, Order Block, FVG)
    double smcFactor = 0.0;
    if (structureBreak == 'BULLISH_BOS') smcFactor += 0.5;
    if (structureBreak == 'BEARISH_BOS') smcFactor -= 0.5;
    if (hasValidOrderBlock) {
      if (obType.contains('Bullish') && (current - obHigh).abs() <= atr * 2.5) smcFactor += 0.4;
      if (obType.contains('Bearish') && (current - obLow).abs() <= atr * 2.5) smcFactor -= 0.4;
    }
    if (hasActiveFvg) {
      if (current >= fvgLow && current <= fvgHigh) {
        smcFactor += current > ema21 ? 0.2 : -0.2;
      }
    }
    smcFactor = smcFactor.clamp(-1.0, 1.0);

    // Factor C: Momentum (Wilder RSI + Real MACD + Divergence)
    double momentumFactor = 0.0;
    if (macdHist > 0 && macdLine > macdSignal) momentumFactor += 0.4;
    if (macdHist < 0 && macdLine < macdSignal) momentumFactor -= 0.4;
    if (rsi < 35) {
      momentumFactor += 0.35;
    } else if (rsi > 65) {
      momentumFactor -= 0.35;
    } else if (rsi >= 50 && rsi < 65) {
      momentumFactor += 0.15;
    } else if (rsi <= 50 && rsi > 35) {
      momentumFactor -= 0.15;
    }
    if (rsiDivergence == 'BULLISH_DIV') momentumFactor += 0.35;
    if (rsiDivergence == 'BEARISH_DIV') momentumFactor -= 0.35;
    momentumFactor = momentumFactor.clamp(-1.0, 1.0);

    // Factor D: Volume Flow, VWAP, VPOC & OrderBook
    double volumeFactor = 0.0;
    if (current > vwap) {
      volumeFactor += 0.25;
    } else {
      volumeFactor -= 0.25;
    }
    if (current > vpoc) {
      volumeFactor += 0.20;
    } else {
      volumeFactor -= 0.20;
    }
    if (volChange > 25 && last.isBullish) volumeFactor += 0.30;
    if (volChange > 25 && !last.isBullish) volumeFactor -= 0.30;
    if (orderFlow.hasCryptoOrderFlow) {
      volumeFactor += (orderFlow.bidAskImbalance * 0.55);
      if (orderFlow.fundingRate != null) {
        // Extreme positive funding warns of long crowding
        if (orderFlow.fundingRate! > 0.0008) volumeFactor -= 0.20;
        if (orderFlow.fundingRate! < -0.0005) volumeFactor += 0.20;
      }
    }
    volumeFactor = volumeFactor.clamp(-1.0, 1.0);

    // Factor E: Liquidity Sweep / Stop Hunt
    double sweepFactor = 0.0;
    if (liquiditySweep == 'BULLISH_SWEEP') sweepFactor = 0.90;
    if (liquiditySweep == 'BEARISH_SWEEP') sweepFactor = -0.90;
    if (pattern.contains('Pin Bar') || pattern.contains('Bullish Engulfing')) sweepFactor += 0.3;
    if (pattern.contains('Shooting Star') || pattern.contains('Bearish Engulfing')) sweepFactor -= 0.3;
    sweepFactor = sweepFactor.clamp(-1.0, 1.0);

    // Factor F: Macro Correlation (DXY)
    double macroFactor = 0.0;
    if (orderFlow.hasDxyContext) {
      // Strong Dollar normally weighs on Gold & EURUSD
      if (orderFlow.dxyTrend == 'BULLISH') macroFactor = -0.75;
      if (orderFlow.dxyTrend == 'BEARISH') macroFactor = 0.75;
    }

    final factorScores = <String, double>{
      'trendMtf': trendFactor,
      'smcStructure': smcFactor,
      'momentum': momentumFactor,
      'volumeFlow': volumeFactor,
      'liquiditySweep': sweepFactor,
      'macro': macroFactor,
    };

    // Weighted Consensus Calculation
    final wSum = max(0.01, weights.weightSum);
    final double netWeightedScore = (
      (trendFactor * weights.trendMtfWeight) +
      (smcFactor * weights.smcStructureWeight) +
      (momentumFactor * weights.momentumWeight) +
      (volumeFactor * weights.volumeFlowWeight) +
      (sweepFactor * weights.liquiditySweepWeight) +
      (macroFactor * weights.macroWeight)
    ) / wSum;

    // 17. Strict Quality & Chop Filter -> Decides BUY / SELL / WAIT
    String decision = netWeightedScore >= 0 ? 'BUY' : 'SELL';
    String waitReason = '';

    if (adx < 17.5 && liquiditySweep == 'NONE') {
      decision = 'WAIT';
      waitReason = 'السوق في حالة تذبذب عرضي ضعيف (ADX=${adx.toStringAsFixed(1)} < 17.5) ولا توجد مصيدة سيولة مؤكدة؛ الانتظار يحمي رأس المال.';
    } else if (netWeightedScore.abs() < 0.16) {
      decision = 'WAIT';
      waitReason = 'تعارض بين المؤشرات والأطر الزمنية (صافي التصويت ${(netWeightedScore * 100).toStringAsFixed(1)}% فقط)؛ لا توجد أفضلية إحصائية للدخول.';
    } else if (mtfContext != null &&
        ((decision == 'BUY' && mtfContext.alignmentScore < -0.45) ||
         (decision == 'SELL' && mtfContext.alignmentScore > 0.45)) &&
        liquiditySweep == 'NONE') {
      decision = 'WAIT';
      waitReason = 'الإشارة تعاكس اتجاه الأطر الزمنية الكبرى (${mtfContext.htf4hTrend} / ${mtfContext.htf1dTrend}) دون وجود كنس سيولة.';
    } else if (backtest != null && backtest.totalSignals >= 5 && backtest.winRate < 42.0) {
      decision = 'WAIT';
      waitReason = 'الاختبار التاريخي على آخر ${backtest.sampleCandles} شمعة أظهر نسبة نجاح ضعيفة (${backtest.winRate.toStringAsFixed(0)}%) لهذه الشروط.';
    }

    int confidence = (50 + (netWeightedScore.abs() * 55)).round().clamp(45, 95);
    if (adx > 25) confidence = min(96, confidence + 4);
    if (decision == 'WAIT') confidence = min(60, confidence);

    return TechnicalIndicators(
      currentPrice: current,
      rsi: rsi,
      adx: adx,
      ema9: ema9,
      ema21: ema21,
      sma50: sma50,
      sma200: sma200,
      atr: atr,
      vwap: vwap,
      vpoc: vpoc,
      macdLine: macdLine,
      macdSignal: macdSignal,
      macdHist: macdHist,
      bbUpper: bbUpper,
      bbMiddle: bbMiddle,
      bbLower: bbLower,
      support1: support1,
      support2: support2,
      resistance1: resistance1,
      resistance2: resistance2,
      fib236: fib236,
      fib382: fib382,
      fib500: fib500,
      fib618: fib618,
      fib786: fib786,
      orderBlockType: obType,
      orderBlockLow: obLow,
      orderBlockHigh: obHigh,
      hasValidOrderBlock: hasValidOrderBlock,
      fvgLow: fvgLow,
      fvgHigh: fvgHigh,
      hasActiveFvg: hasActiveFvg,
      structureBreak: structureBreak,
      liquiditySweep: liquiditySweep,
      rsiDivergence: rsiDivergence,
      trendDirection: trend,
      dominantCandlePattern: pattern,
      volumeChange: volChange,
      confidenceScore: confidence,
      recommendedDecision: decision,
      netWeightedScore: netWeightedScore,
      factorScores: factorScores,
      waitReason: waitReason,
    );
  }

  /// Evaluate Multi-Timeframe alignment across 1H, 4H, 1D
  static MultiTimeframeContext evaluateMtf({
    required List<CandleData> primary,
    required List<CandleData> h1,
    required List<CandleData> h4,
    required List<CandleData> d1,
  }) {
    String classifyTrend(List<CandleData> list) {
      if (list.length < 25) return 'NEUTRAL';
      final closes = list.map((c) => c.close).toList();
      final cur = closes.last;
      final ema9 = _calculateEMA(closes, 9);
      final ema21 = _calculateEMA(closes, 21);
      final sma50 = _calculateSMA(closes, min(50, closes.length));
      if (cur > ema9 && ema9 > ema21 && cur >= sma50) return 'BULLISH';
      if (cur < ema9 && ema9 < ema21 && cur <= sma50) return 'BEARISH';
      if (cur > ema21) return 'BULLISH';
      if (cur < ema21) return 'BEARISH';
      return 'NEUTRAL';
    }

    final pTrend = classifyTrend(primary);
    final t1h = classifyTrend(h1);
    final t4h = classifyTrend(h4);
    final t1d = classifyTrend(d1);

    double score = 0.0;
    score += t1h == 'BULLISH' ? 0.30 : (t1h == 'BEARISH' ? -0.30 : 0.0);
    score += t4h == 'BULLISH' ? 0.40 : (t4h == 'BEARISH' ? -0.40 : 0.0);
    score += t1d == 'BULLISH' ? 0.30 : (t1d == 'BEARISH' ? -0.30 : 0.0);

    return MultiTimeframeContext(
      primaryTrend: pTrend,
      htf1hTrend: t1h,
      htf4hTrend: t4h,
      htf1dTrend: t1d,
      alignmentScore: score.clamp(-1.0, 1.0),
      summary: '1H: $t1h | 4H: $t4h | 1D: $t1d',
    );
  }

  /// Walk-Forward Micro-Backtest on historical candles to measure real Win Rate & Profit Factor
  static BacktestSummary runMicroBacktest(
    List<CandleData> candles, {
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

    final int startIdx = 45;
    final int endIdx = candles.length - 14;
    int i = startIdx;

    while (i < endIdx) {
      final slice = candles.sublist(max(0, i - 60), i + 1);
      final ind = calculate(slice, weights: weights);

      if (ind.recommendedDecision == 'BUY' || ind.recommendedDecision == 'SELL') {
        final isBuy = ind.recommendedDecision == 'BUY';
        final entry = candles[i].close;
        final slDist = max(ind.atr * 1.3, entry * 0.002);
        final tpDist = slDist * 1.8;

        final sl = isBuy ? entry - slDist : entry + slDist;
        final tp = isBuy ? entry + tpDist : entry - tpDist;

        bool resolved = false;
        for (int k = i + 1; k < min(candles.length, i + 20); k++) {
          final future = candles[k];
          if (isBuy) {
            if (future.low <= sl) {
              losses++;
              grossLoss += slDist;
              resolved = true;
              break;
            } else if (future.high >= tp) {
              wins++;
              grossProfit += tpDist;
              resolved = true;
              break;
            }
          } else {
            if (future.high >= sl) {
              losses++;
              grossLoss += slDist;
              resolved = true;
              break;
            } else if (future.low <= tp) {
              wins++;
              grossProfit += tpDist;
              resolved = true;
              break;
            }
          }
        }
        // Step ahead by 5 candles after a signal to avoid overlapping duplicate trades
        i += resolved ? 6 : 4;
      } else {
        i += 2;
      }
    }

    final total = wins + losses;
    final winRate = total == 0 ? 0.0 : (wins / total) * 100.0;
    final pf = grossLoss == 0 ? (grossProfit > 0 ? 3.0 : 1.0) : (grossProfit / grossLoss);

    return BacktestSummary(
      sampleCandles: candles.length,
      totalSignals: total,
      wins: wins,
      losses: losses,
      winRate: winRate,
      profitFactor: pf,
    );
  }

  static List<double> _calculateWilderRsiSeries(List<double> closes, int period) {
    if (closes.length <= period) {
      return List.filled(closes.length, 50.0);
    }
    final List<double> rsis = List.filled(period, 50.0, growable: true);
    double gainSum = 0.0;
    double lossSum = 0.0;
    for (int i = 1; i <= period; i++) {
      final diff = closes[i] - closes[i - 1];
      if (diff >= 0) {
        gainSum += diff;
      } else {
        lossSum += diff.abs();
      }
    }
    double avgGain = gainSum / period;
    double avgLoss = lossSum / period;
    rsis.add(avgLoss == 0 ? 100.0 : 100.0 - (100.0 / (1.0 + (avgGain / avgLoss))));

    for (int i = period + 1; i < closes.length; i++) {
      final diff = closes[i] - closes[i - 1];
      final gain = diff > 0 ? diff : 0.0;
      final loss = diff < 0 ? diff.abs() : 0.0;
      avgGain = ((avgGain * (period - 1)) + gain) / period;
      avgLoss = ((avgLoss * (period - 1)) + loss) / period;
      rsis.add(avgLoss == 0 ? 100.0 : 100.0 - (100.0 / (1.0 + (avgGain / avgLoss))));
    }
    return rsis;
  }

  static Map<String, double> _calculateRealMacd(List<double> closes) {
    if (closes.length < 26) {
      final line = _calculateEMA(closes, 12) - _calculateEMA(closes, closes.length);
      return {'line': line, 'signal': line * 0.8, 'hist': line * 0.2};
    }

    final ema12List = _calculateEmaSeries(closes, 12);
    final ema26List = _calculateEmaSeries(closes, 26);
    final List<double> macdSeries = [];
    for (int i = 0; i < closes.length; i++) {
      macdSeries.add(ema12List[i] - ema26List[i]);
    }
    final signalSeries = _calculateEmaSeries(macdSeries, 9);
    final line = macdSeries.last;
    final signal = signalSeries.last;
    return {'line': line, 'signal': signal, 'hist': line - signal};
  }

  static double _calculateWilderAtr(List<CandleData> candles, int period) {
    if (candles.length < 2) return 0.0;
    final List<double> trs = [];
    for (int i = 1; i < candles.length; i++) {
      final h = candles[i].high;
      final l = candles[i].low;
      final pc = candles[i - 1].close;
      trs.add(max(h - l, max((h - pc).abs(), (l - pc).abs())));
    }
    if (trs.length < period) {
      return trs.reduce((a, b) => a + b) / trs.length;
    }
    double atr = trs.sublist(0, period).reduce((a, b) => a + b) / period;
    for (int i = period; i < trs.length; i++) {
      atr = ((atr * (period - 1)) + trs[i]) / period;
    }
    return atr > 0 ? atr : candles.last.close * 0.002;
  }

  static double _calculateAdx(List<CandleData> candles, int period) {
    if (candles.length < period * 2 + 2) return 22.0;

    final List<double> trList = [];
    final List<double> plusDmList = [];
    final List<double> minusDmList = [];

    for (int i = 1; i < candles.length; i++) {
      final h = candles[i].high;
      final l = candles[i].low;
      final ph = candles[i - 1].high;
      final pl = candles[i - 1].low;
      final pc = candles[i - 1].close;

      final tr = max(h - l, max((h - pc).abs(), (l - pc).abs()));
      final upMove = h - ph;
      final downMove = pl - l;

      trList.add(tr);
      plusDmList.add((upMove > downMove && upMove > 0) ? upMove : 0.0);
      minusDmList.add((downMove > upMove && downMove > 0) ? downMove : 0.0);
    }

    double smTr = trList.sublist(0, period).reduce((a, b) => a + b);
    double smPlus = plusDmList.sublist(0, period).reduce((a, b) => a + b);
    double smMinus = minusDmList.sublist(0, period).reduce((a, b) => a + b);

    final List<double> dxList = [];
    for (int i = period; i < trList.length; i++) {
      smTr = smTr - (smTr / period) + trList[i];
      smPlus = smPlus - (smPlus / period) + plusDmList[i];
      smMinus = smMinus - (smMinus / period) + minusDmList[i];

      final plusDi = smTr == 0 ? 0.0 : (100.0 * smPlus / smTr);
      final minusDi = smTr == 0 ? 0.0 : (100.0 * smMinus / smTr);
      final diSum = plusDi + minusDi;
      final dx = diSum == 0 ? 0.0 : (100.0 * (plusDi - minusDi).abs() / diSum);
      dxList.add(dx);
    }

    if (dxList.isEmpty) return 20.0;
    if (dxList.length < period) {
      return dxList.reduce((a, b) => a + b) / dxList.length;
    }
    double adx = dxList.sublist(0, period).reduce((a, b) => a + b) / period;
    for (int i = period; i < dxList.length; i++) {
      adx = ((adx * (period - 1)) + dxList[i]) / period;
    }
    return adx.clamp(0.0, 100.0);
  }

  static double _calculateVwap(List<CandleData> candles) {
    double pvSum = 0.0;
    double volSum = 0.0;
    for (final c in candles) {
      final typicalPrice = (c.high + c.low + c.close) / 3.0;
      final vol = c.volume > 0 ? c.volume : 1.0;
      pvSum += typicalPrice * vol;
      volSum += vol;
    }
    return volSum == 0 ? candles.last.close : (pvSum / volSum);
  }

  static double _calculateVpoc(List<CandleData> candles) {
    if (candles.isEmpty) return 0.0;
    final minP = candles.map((c) => c.low).reduce(min);
    final maxP = candles.map((c) => c.high).reduce(max);
    if (maxP <= minP) return candles.last.close;

    const int bins = 24;
    final step = (maxP - minP) / bins;
    final List<double> volBins = List.filled(bins, 0.0);

    for (final c in candles) {
      final typical = (c.high + c.low + c.close) / 3.0;
      final idx = ((typical - minP) / step).floor().clamp(0, bins - 1);
      volBins[idx] += (c.volume > 0 ? c.volume : 1.0);
    }

    int maxIdx = 0;
    for (int i = 1; i < bins; i++) {
      if (volBins[i] > volBins[maxIdx]) maxIdx = i;
    }
    return minP + ((maxIdx + 0.5) * step);
  }

  static Map<String, List<int>> _findSwingPoints(List<CandleData> candles, {int lookback = 3}) {
    final List<int> highs = [];
    final List<int> lows = [];
    if (candles.length < lookback * 2 + 1) {
      return {'highs': highs, 'lows': lows};
    }

    for (int i = lookback; i < candles.length - lookback; i++) {
      bool isHigh = true;
      bool isLow = true;
      for (int j = 1; j <= lookback; j++) {
        if (candles[i].high <= candles[i - j].high || candles[i].high <= candles[i + j].high) {
          isHigh = false;
        }
        if (candles[i].low >= candles[i - j].low || candles[i].low >= candles[i + j].low) {
          isLow = false;
        }
      }
      if (isHigh) highs.add(i);
      if (isLow) lows.add(i);
    }
    return {'highs': highs, 'lows': lows};
  }

  static String _detectRsiDivergence(List<CandleData> candles, List<double> rsis) {
    if (candles.length < 30 || rsis.length != candles.length) return 'NONE';
    final swings = _findSwingPoints(candles, lookback: 3);
    final lows = swings['lows']!;
    final highs = swings['highs']!;

    if (lows.length >= 2) {
      final i1 = lows[lows.length - 2];
      final i2 = lows.last;
      if (candles.length - 1 - i2 <= 12) {
        if (candles[i2].low < candles[i1].low && rsis[i2] > rsis[i1] + 2.0) {
          return 'BULLISH_DIV';
        }
      }
    }
    if (highs.length >= 2) {
      final i1 = highs[highs.length - 2];
      final i2 = highs.last;
      if (candles.length - 1 - i2 <= 12) {
        if (candles[i2].high > candles[i1].high && rsis[i2] < rsis[i1] - 2.0) {
          return 'BEARISH_DIV';
        }
      }
    }
    return 'NONE';
  }

  static double _calculateSMA(List<double> data, int period) {
    if (data.isEmpty || period <= 0) return 0.0;
    final slice = data.sublist(max(0, data.length - period));
    return slice.reduce((a, b) => a + b) / slice.length;
  }

  static double _calculateEMA(List<double> data, int period) {
    if (data.isEmpty) return 0.0;
    return _calculateEmaSeries(data, period).last;
  }

  static List<double> _calculateEmaSeries(List<double> data, int period) {
    if (data.isEmpty) return [];
    final List<double> result = [];
    final double k = 2.0 / (period + 1);
    double ema = data.first;
    result.add(ema);
    for (int i = 1; i < data.length; i++) {
      ema = (data[i] * k) + (ema * (1.0 - k));
      result.add(ema);
    }
    return result;
  }

  static List<double> calculateWilderRsiSeries(List<double> closes, int period) =>
      _calculateWilderRsiSeries(closes, period);
  static double calculateWilderAtr(List<CandleData> candles, int period) =>
      _calculateWilderAtr(candles, period);
  static double calculateAdx(List<CandleData> candles, int period) =>
      _calculateAdx(candles, period);
  static double calculateVwap(List<CandleData> candles) => _calculateVwap(candles);
  static double calculateVpoc(List<CandleData> candles) => _calculateVpoc(candles);
  static double calculateSma(List<double> data, int period) => _calculateSMA(data, period);
  static double calculateEma(List<double> data, int period) => _calculateEMA(data, period);
  static List<double> calculateEmaSeries(List<double> data, int period) =>
      _calculateEmaSeries(data, period);
}
