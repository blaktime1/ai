import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../widgets/trading_chart_widget.dart';

class ChartWebviewScreen extends StatefulWidget {
  final String symbol; // e.g. BINANCE:BTCUSDT or OANDA:XAUUSD
  final String displayName;
  final String defaultInterval;

  const ChartWebviewScreen({
    super.key,
    required this.symbol,
    required this.displayName,
    this.defaultInterval = '15',
  });

  @override
  State<ChartWebviewScreen> createState() => _ChartWebviewScreenState();
}

class _ChartWebviewScreenState extends State<ChartWebviewScreen> {
  late String _currentInterval;
  int _refreshNonce = 0;

  final List<Map<String, String>> _intervals = [
    {'label': '1m', 'val': '1'},
    {'label': '5m', 'val': '5'},
    {'label': '15m', 'val': '15'},
    {'label': '1h', 'val': '60'},
    {'label': '4h', 'val': '240'},
    {'label': '1D', 'val': 'D'},
  ];

  @override
  void initState() {
    super.initState();
    _currentInterval = widget.defaultInterval;
  }

  String _formatTradingViewSymbol(String raw) {
    if (raw.contains(':')) return raw;
    if (raw == 'GC=F') return 'OANDA:XAUUSD';
    if (raw == 'SI=F') return 'OANDA:XAGUSD';
    if (raw.endsWith('=X')) {
      final pair = raw.replaceAll('=X', '');
      return 'FX:$pair';
    }
    return 'BINANCE:$raw';
  }

  void _changeInterval(String interval) {
    setState(() {
      _currentInterval = interval;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tvSymbol = _formatTradingViewSymbol(widget.symbol);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.displayName),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              setState(() => _refreshNonce++);
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: AppTheme.surface,
            child: Row(
              children: [
                const Text(
                  'الإطار الزمني:',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _intervals.map((item) {
                        final isSelected = _currentInterval == item['val'];
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: InkWell(
                            onTap: () => _changeInterval(item['val']!),
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: isSelected ? AppTheme.primary : AppTheme.surfaceLight,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isSelected ? AppTheme.primary : AppTheme.border,
                                ),
                              ),
                              child: Text(
                                item['label']!,
                                style: TextStyle(
                                  color: isSelected ? Colors.black : AppTheme.textPrimary,
                                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: TradingChartWidget(
              key: ValueKey('$tvSymbol-$_currentInterval-$_refreshNonce'),
              tvSymbol: tvSymbol,
              interval: _currentInterval,
              studies: const ['MASimple@tv-basicstudies', 'RSI@tv-basicstudies'],
            ),
          ),
        ],
      ),
    );
  }
}
