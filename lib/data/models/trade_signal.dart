class TradeSignal {
  final String symbol;
  final String direction; // BUY / SELL / WAIT
  final String riskLevel; // Low, Medium, High
  final String entry;
  final String stopLoss;
  final String takeProfit1;
  final String takeProfit2;
  final DateTime timestamp;
  final double? currentPrice;
  final double? backtestWinRate;
  final String? reasonNote;

  TradeSignal({
    required this.symbol,
    required this.direction,
    required this.riskLevel,
    required this.entry,
    required this.stopLoss,
    required this.takeProfit1,
    required this.takeProfit2,
    required this.timestamp,
    this.currentPrice,
    this.backtestWinRate,
    this.reasonNote,
  });

  bool get isBuy => direction.toUpperCase() == 'BUY';
  bool get isWait => direction.toUpperCase() == 'WAIT';

  factory TradeSignal.fromJson(String symbol, Map<String, dynamic> json, {double? currentPrice}) {
    return TradeSignal(
      symbol: symbol,
      direction: (json['direction'] ?? 'BUY').toString().toUpperCase(),
      riskLevel: json['riskLevel'] ?? 'Medium',
      entry: json['entry']?.toString() ?? '0.0',
      stopLoss: json['stopLoss']?.toString() ?? '0.0',
      takeProfit1: json['takeProfit1']?.toString() ?? '0.0',
      takeProfit2: json['takeProfit2']?.toString() ?? '0.0',
      timestamp: DateTime.now(),
      currentPrice: currentPrice,
    );
  }
}
