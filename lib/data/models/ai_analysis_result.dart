import '../services/technical_analysis_engine.dart';

class AiAnalysisResult {
  final String symbol;
  final PrimarySignal primarySignal;
  final CounterTrade counterTrade;
  final String aiRecommendation;
  final TechnicalIndicators? indicators;
  final double currentPrice;

  AiAnalysisResult({
    required this.symbol,
    required this.primarySignal,
    required this.counterTrade,
    required this.aiRecommendation,
    this.indicators,
    this.currentPrice = 0.0,
  });

  factory AiAnalysisResult.fromJson(Map<String, dynamic> json, {TechnicalIndicators? indicators, double? currentPrice}) {
    return AiAnalysisResult(
      symbol: json['symbol'] ?? 'UNKNOWN',
      primarySignal: PrimarySignal.fromJson(json['primarySignal'] ?? {}),
      counterTrade: CounterTrade.fromJson(json['counterTrade'] ?? {}),
      aiRecommendation: (json['aiRecommendation'] is Map) 
          ? (json['aiRecommendation']['text'] ?? '') 
          : (json['aiRecommendation']?.toString() ?? ''),
      indicators: indicators,
      currentPrice: currentPrice ?? 0.0,
    );
  }
}

class PrimarySignal {
  final String direction; // BUY / SELL
  final String orderType; // MARKET_BUY, BUY_LIMIT, etc.
  final double entryFrom;
  final double entryTo;
  final double stopLoss;
  final List<double> takeProfits;
  final String setupDescription;
  final int favourability; // Score 0-100
  final String reasoning;
  final String generalAnalysis;

  PrimarySignal({
    required this.direction,
    required this.orderType,
    required this.entryFrom,
    required this.entryTo,
    required this.stopLoss,
    required this.takeProfits,
    required this.setupDescription,
    required this.favourability,
    required this.reasoning,
    required this.generalAnalysis,
  });

  bool get isBuy => direction.toUpperCase() == 'BUY';

  factory PrimarySignal.fromJson(Map<String, dynamic> json) {
    final entryZone = json['entryZone'] ?? {};
    final tpsRaw = json['takeProfits'] as List? ?? [];
    final tps = tpsRaw.map((e) => (e is num) ? e.toDouble() : double.tryParse(e.toString()) ?? 0.0).toList();

    return PrimarySignal(
      direction: (json['direction'] ?? 'BUY').toString().toUpperCase(),
      orderType: json['orderType'] ?? 'MARKET_BUY',
      entryFrom: (entryZone['from'] is num) ? (entryZone['from'] as num).toDouble() : 0.0,
      entryTo: (entryZone['to'] is num) ? (entryZone['to'] as num).toDouble() : 0.0,
      stopLoss: (json['stopLoss'] is num) ? (json['stopLoss'] as num).toDouble() : 0.0,
      takeProfits: tps.isNotEmpty ? tps : [0.0, 0.0, 0.0],
      setupDescription: json['setupDescription'] ?? '',
      favourability: (json['favourability'] is num) ? (json['favourability'] as num).toInt() : 75,
      reasoning: json['reasoning'] ?? '',
      generalAnalysis: json['generalAnalysis'] ?? '',
    );
  }
}

class CounterTrade {
  final String direction;
  final String orderType;
  final double entryFrom;
  final double entryTo;
  final double stopLoss;
  final double takeProfit;
  final String riskLevel; // LOW, MODERATE, HIGH
  final String description;

  CounterTrade({
    required this.direction,
    required this.orderType,
    required this.entryFrom,
    required this.entryTo,
    required this.stopLoss,
    required this.takeProfit,
    required this.riskLevel,
    required this.description,
  });

  bool get isBuy => direction.toUpperCase() == 'BUY';

  factory CounterTrade.fromJson(Map<String, dynamic> json) {
    final entryZone = json['entryZone'] ?? {};
    return CounterTrade(
      direction: (json['direction'] ?? 'SELL').toString().toUpperCase(),
      orderType: json['orderType'] ?? 'MARKET_SELL',
      entryFrom: (entryZone['from'] is num) ? (entryZone['from'] as num).toDouble() : 0.0,
      entryTo: (entryZone['to'] is num) ? (entryZone['to'] as num).toDouble() : 0.0,
      stopLoss: (json['stopLoss'] is num) ? (json['stopLoss'] as num).toDouble() : 0.0,
      takeProfit: (json['takeProfit'] is num) ? (json['takeProfit'] as num).toDouble() : 0.0,
      riskLevel: json['riskLevel'] ?? 'MODERATE',
      description: json['description'] ?? '',
    );
  }
}
