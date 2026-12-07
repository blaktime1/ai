class AdaptiveWeights {
  final double trendMtfWeight;
  final double smcStructureWeight;
  final double momentumWeight;
  final double volumeFlowWeight;
  final double liquiditySweepWeight;
  final double macroWeight;
  final int totalTrades;
  final int wins;
  final int losses;
  final List<String> learnedNotes;

  const AdaptiveWeights({
    this.trendMtfWeight = 1.25,
    this.smcStructureWeight = 1.20,
    this.momentumWeight = 0.95,
    this.volumeFlowWeight = 1.00,
    this.liquiditySweepWeight = 1.15,
    this.macroWeight = 0.85,
    this.totalTrades = 0,
    this.wins = 0,
    this.losses = 0,
    this.learnedNotes = const [],
  });

  double get winRate => totalTrades == 0 ? 0.0 : (wins / totalTrades) * 100.0;

  double get weightSum =>
      trendMtfWeight +
      smcStructureWeight +
      momentumWeight +
      volumeFlowWeight +
      liquiditySweepWeight +
      macroWeight;

  Map<String, double> asMap() => {
        'trendMtf': trendMtfWeight,
        'smcStructure': smcStructureWeight,
        'momentum': momentumWeight,
        'volumeFlow': volumeFlowWeight,
        'liquiditySweep': liquiditySweepWeight,
        'macro': macroWeight,
      };

  AdaptiveWeights copyWith({
    double? trendMtfWeight,
    double? smcStructureWeight,
    double? momentumWeight,
    double? volumeFlowWeight,
    double? liquiditySweepWeight,
    double? macroWeight,
    int? totalTrades,
    int? wins,
    int? losses,
    List<String>? learnedNotes,
  }) {
    return AdaptiveWeights(
      trendMtfWeight: trendMtfWeight ?? this.trendMtfWeight,
      smcStructureWeight: smcStructureWeight ?? this.smcStructureWeight,
      momentumWeight: momentumWeight ?? this.momentumWeight,
      volumeFlowWeight: volumeFlowWeight ?? this.volumeFlowWeight,
      liquiditySweepWeight: liquiditySweepWeight ?? this.liquiditySweepWeight,
      macroWeight: macroWeight ?? this.macroWeight,
      totalTrades: totalTrades ?? this.totalTrades,
      wins: wins ?? this.wins,
      losses: losses ?? this.losses,
      learnedNotes: learnedNotes ?? this.learnedNotes,
    );
  }

  Map<String, dynamic> toJson() => {
        'trendMtfWeight': trendMtfWeight,
        'smcStructureWeight': smcStructureWeight,
        'momentumWeight': momentumWeight,
        'volumeFlowWeight': volumeFlowWeight,
        'liquiditySweepWeight': liquiditySweepWeight,
        'macroWeight': macroWeight,
        'totalTrades': totalTrades,
        'wins': wins,
        'losses': losses,
        'learnedNotes': learnedNotes,
      };

  factory AdaptiveWeights.fromJson(Map<String, dynamic> json) {
    return AdaptiveWeights(
      trendMtfWeight: (json['trendMtfWeight'] as num?)?.toDouble() ?? 1.25,
      smcStructureWeight: (json['smcStructureWeight'] as num?)?.toDouble() ?? 1.20,
      momentumWeight: (json['momentumWeight'] as num?)?.toDouble() ?? 0.95,
      volumeFlowWeight: (json['volumeFlowWeight'] as num?)?.toDouble() ?? 1.00,
      liquiditySweepWeight: (json['liquiditySweepWeight'] as num?)?.toDouble() ?? 1.15,
      macroWeight: (json['macroWeight'] as num?)?.toDouble() ?? 0.85,
      totalTrades: (json['totalTrades'] as num?)?.toInt() ?? 0,
      wins: (json['wins'] as num?)?.toInt() ?? 0,
      losses: (json['losses'] as num?)?.toInt() ?? 0,
      learnedNotes: (json['learnedNotes'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }
}

class RecordedTradePrediction {
  final String id;
  final String symbol;
  final String timeframe;
  final String direction; // BUY | SELL
  final double entryPrice;
  final double stopLoss;
  final double takeProfit1;
  final double takeProfit2;
  final int createdAtMs;
  final Map<String, double> factorScores; // [-1.0 .. +1.0]
  final String status; // OPEN | WIN | LOSS
  final int? resolvedAtMs;
  final String? failureReason;

  RecordedTradePrediction({
    required this.id,
    required this.symbol,
    required this.timeframe,
    required this.direction,
    required this.entryPrice,
    required this.stopLoss,
    required this.takeProfit1,
    required this.takeProfit2,
    required this.createdAtMs,
    required this.factorScores,
    this.status = 'OPEN',
    this.resolvedAtMs,
    this.failureReason,
  });

  RecordedTradePrediction copyWith({
    String? status,
    int? resolvedAtMs,
    String? failureReason,
  }) {
    return RecordedTradePrediction(
      id: id,
      symbol: symbol,
      timeframe: timeframe,
      direction: direction,
      entryPrice: entryPrice,
      stopLoss: stopLoss,
      takeProfit1: takeProfit1,
      takeProfit2: takeProfit2,
      createdAtMs: createdAtMs,
      factorScores: factorScores,
      status: status ?? this.status,
      resolvedAtMs: resolvedAtMs ?? this.resolvedAtMs,
      failureReason: failureReason ?? this.failureReason,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'symbol': symbol,
        'timeframe': timeframe,
        'direction': direction,
        'entryPrice': entryPrice,
        'stopLoss': stopLoss,
        'takeProfit1': takeProfit1,
        'takeProfit2': takeProfit2,
        'createdAtMs': createdAtMs,
        'factorScores': factorScores,
        'status': status,
        'resolvedAtMs': resolvedAtMs,
        'failureReason': failureReason,
      };

  factory RecordedTradePrediction.fromJson(Map<String, dynamic> json) {
    final rawScores = json['factorScores'] as Map<String, dynamic>? ?? {};
    return RecordedTradePrediction(
      id: json['id']?.toString() ?? '',
      symbol: json['symbol']?.toString() ?? '',
      timeframe: json['timeframe']?.toString() ?? '',
      direction: json['direction']?.toString() ?? 'BUY',
      entryPrice: (json['entryPrice'] as num?)?.toDouble() ?? 0.0,
      stopLoss: (json['stopLoss'] as num?)?.toDouble() ?? 0.0,
      takeProfit1: (json['takeProfit1'] as num?)?.toDouble() ?? 0.0,
      takeProfit2: (json['takeProfit2'] as num?)?.toDouble() ?? 0.0,
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? 0,
      factorScores: rawScores.map((k, v) => MapEntry(k, (v as num).toDouble())),
      status: json['status']?.toString() ?? 'OPEN',
      resolvedAtMs: (json['resolvedAtMs'] as num?)?.toInt(),
      failureReason: json['failureReason']?.toString(),
    );
  }
}

class BacktestSummary {
  final int sampleCandles;
  final int totalSignals;
  final int wins;
  final int losses;
  final double winRate;
  final double profitFactor;

  const BacktestSummary({
    required this.sampleCandles,
    required this.totalSignals,
    required this.wins,
    required this.losses,
    required this.winRate,
    required this.profitFactor,
  });
}

class MultiTimeframeContext {
  final String primaryTrend; // BULLISH | BEARISH | RANGING
  final String htf1hTrend;
  final String htf4hTrend;
  final String htf1dTrend;
  final double alignmentScore; // -1.0 to +1.0
  final String summary;

  const MultiTimeframeContext({
    required this.primaryTrend,
    required this.htf1hTrend,
    required this.htf4hTrend,
    required this.htf1dTrend,
    required this.alignmentScore,
    required this.summary,
  });
}

class OrderFlowSnapshot {
  final double bidAskImbalance; // -1.0 (heavy ask) to +1.0 (heavy bid)
  final double topBidWall;
  final double topAskWall;
  final double bestBid;
  final double bestAsk;
  final double? fundingRate;
  final double? openInterest;
  final String dxyTrend; // BULLISH | BEARISH | NEUTRAL
  final double dxyChangePct;
  final bool hasCryptoOrderFlow;
  final bool hasDxyContext;

  const OrderFlowSnapshot({
    this.bidAskImbalance = 0.0,
    this.topBidWall = 0.0,
    this.topAskWall = 0.0,
    this.bestBid = 0.0,
    this.bestAsk = 0.0,
    this.fundingRate,
    this.openInterest,
    this.dxyTrend = 'NEUTRAL',
    this.dxyChangePct = 0.0,
    this.hasCryptoOrderFlow = false,
    this.hasDxyContext = false,
  });

  double get liveSpreadPercent {
    if (bestBid <= 0 || bestAsk <= 0 || bestAsk < bestBid) return 0.0;
    return ((bestAsk - bestBid) / bestAsk) * 100.0;
  }
}

class ScalpStrategyHit {
  final String id; // vwap_ema | bb_squeeze | liquidity_sweep | stoch_orderflow
  final String name;
  final String bias; // BUY | SELL | NEUTRAL
  final double strength; // 0.0 - 1.0
  final String description;

  const ScalpStrategyHit({
    required this.id,
    required this.name,
    required this.bias,
    required this.strength,
    required this.description,
  });
}

class ScalpAnalysisDetails {
  final String timeframe; // 1m | 3m | 5m
  final double stochK;
  final double stochD;
  final bool isSqueezeActive;
  final double bbBandwidthPct;
  final double spreadPct;
  final double expectedRewardPct;
  final bool passesSpreadFilter;
  final String estimatedDuration;
  final List<ScalpStrategyHit> strategyHits;
  final String sniperGrade; // '' | 'A+' | 'A' | 'B' | 'WAIT'
  final double rvol;
  final int confluenceCount;
  final String marketRegime;
  final String marketStudy;
  final bool isSniperMode;

  const ScalpAnalysisDetails({
    required this.timeframe,
    required this.stochK,
    required this.stochD,
    required this.isSqueezeActive,
    required this.bbBandwidthPct,
    required this.spreadPct,
    required this.expectedRewardPct,
    required this.passesSpreadFilter,
    required this.estimatedDuration,
    required this.strategyHits,
    this.sniperGrade = '',
    this.rvol = 1.0,
    this.confluenceCount = 0,
    this.marketRegime = '',
    this.marketStudy = '',
    this.isSniperMode = false,
  });
}
