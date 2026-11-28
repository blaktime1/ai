import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../core/theme/app_theme.dart';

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
  late final WebViewController _controller;
  bool _isLoading = true;
  late String _currentInterval;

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
    _initWebView();
  }

  String _formatTradingViewSymbol(String raw) {
    if (raw.contains(':')) return raw;
    if (raw == 'GC=F') return 'OANDA:XAUUSD';
    if (raw == 'SI=F') return 'OANDA:XAGUSD';
    if (raw.endsWith('=X')) {
      final pair = raw.replaceAll('=X', '');
      return 'FX:$pair';
    }
    // Default to Binance for cryptos
    return 'BINANCE:$raw';
  }

  void _initWebView() {
    final tvSymbol = _formatTradingViewSymbol(widget.symbol);
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppTheme.background)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _isLoading = false);
          },
        ),
      );

    _loadTradingViewHtml(tvSymbol, _currentInterval);
  }

  void _loadTradingViewHtml(String symbol, String interval) {
    final htmlContent = '''
    <!DOCTYPE html>
    <html>
      <head>
        <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
        <style>
          body, html { margin: 0; padding: 0; width: 100%; height: 100%; background-color: #090D14; overflow: hidden; }
          #tv_chart_container { width: 100%; height: 100%; }
        </style>
      </head>
      <body>
        <div id="tv_chart_container"></div>
        <script type="text/javascript" src="https://s3.tradingview.com/tv.js"></script>
        <script type="text/javascript">
          new TradingView.widget({
            "autosize": true,
            "symbol": "$symbol",
            "interval": "$interval",
            "timezone": "Etc/UTC",
            "theme": "dark",
            "style": "1",
            "locale": "ar",
            "toolbar_bg": "#090D14",
            "enable_publishing": false,
            "allow_symbol_change": false,
            "container_id": "tv_chart_container",
            "hide_side_toolbar": false,
            "studies": [
              "MASimple@tv-basicstudies",
              "RSI@tv-basicstudies"
            ]
          });
        </script>
      </body>
    </html>
    ''';

    _controller.loadHtmlString(htmlContent);
  }

  void _changeInterval(String interval) {
    setState(() {
      _currentInterval = interval;
      _isLoading = true;
    });
    final tvSymbol = _formatTradingViewSymbol(widget.symbol);
    _loadTradingViewHtml(tvSymbol, interval);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.displayName),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              final tvSymbol = _formatTradingViewSymbol(widget.symbol);
              _loadTradingViewHtml(tvSymbol, _currentInterval);
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Interval Selector Bar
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
          // WebView Chart
          Expanded(
            child: Stack(
              children: [
                WebViewWidget(controller: _controller),
                if (_isLoading)
                  Container(
                    color: AppTheme.background,
                    child: const Center(
                      child: CircularProgressIndicator(color: AppTheme.primary),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
