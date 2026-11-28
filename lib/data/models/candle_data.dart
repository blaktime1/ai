class CandleData {
  final int openTime;
  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;

  CandleData({
    required this.openTime,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volume,
  });

  bool get isBullish => close >= open;

  factory CandleData.fromBinanceList(List<dynamic> list) {
    return CandleData(
      openTime: list[0] is int ? list[0] : int.tryParse(list[0].toString()) ?? 0,
      open: double.tryParse(list[1].toString()) ?? 0.0,
      high: double.tryParse(list[2].toString()) ?? 0.0,
      low: double.tryParse(list[3].toString()) ?? 0.0,
      close: double.tryParse(list[4].toString()) ?? 0.0,
      volume: double.tryParse(list[5].toString()) ?? 0.0,
    );
  }

  String toOhlcString() {
    return 'O:${open.toStringAsFixed(2)}, H:${high.toStringAsFixed(2)}, L:${low.toStringAsFixed(2)}, C:${close.toStringAsFixed(2)}';
  }
}
