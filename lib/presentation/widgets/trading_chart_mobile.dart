import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

class TradingChartWidget extends StatefulWidget {
  final String tvSymbol;
  final String interval;
  final List<String> studies;

  const TradingChartWidget({
    super.key,
    required this.tvSymbol,
    required this.interval,
    this.studies = const [],
  });

  @override
  State<TradingChartWidget> createState() => _TradingChartWidgetState();
}

class _TradingChartWidgetState extends State<TradingChartWidget> {
  WebViewController? _controller;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  void _initController() {
    if (WebViewPlatform.instance == null) {
      _isLoading = false;
      return;
    }

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _isLoading = false);
          },
        ),
      );
    _loadHtml();
  }

  @override
  void didUpdateWidget(covariant TradingChartWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tvSymbol != widget.tvSymbol ||
        oldWidget.interval != widget.interval) {
      if (mounted) setState(() => _isLoading = true);
      _loadHtml();
    }
  }

  void _loadHtml() {
    if (_controller == null) return;
    final studiesJson = widget.studies.isEmpty
        ? ''
        : ',"studies": [${widget.studies.map((s) => '"$s"').join(',')}]';

    final html = '''
    <!DOCTYPE html>
    <html>
      <head>
        <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
        <style>
          body, html { margin:0; padding:0; width:100%; height:100%; background-color:#000000; overflow:hidden; }
          #tv_container { width:100%; height:100%; }
        </style>
      </head>
      <body>
        <div id="tv_container"></div>
        <script type="text/javascript" src="https://s3.tradingview.com/tv.js"></script>
        <script type="text/javascript">
          new TradingView.widget({
            "autosize": true,
            "symbol": "${widget.tvSymbol}",
            "interval": "${widget.interval}",
            "timezone": "Etc/UTC",
            "theme": "dark",
            "style": "1",
            "locale": "ar",
            "toolbar_bg": "#000000",
            "enable_publishing": false,
            "allow_symbol_change": false,
            "container_id": "tv_container",
            "hide_side_toolbar": false
            $studiesJson
          });
        </script>
      </body>
    </html>
    ''';

    _controller!.loadHtmlString(html);
  }

  @override
  Widget build(BuildContext context) {
    if (_controller == null) {
      return Container(
        color: Colors.black,
        alignment: Alignment.center,
        child: Text(
          '${widget.tvSymbol} (${widget.interval})',
          style: const TextStyle(color: Colors.white54),
        ),
      );
    }

    return Stack(
      children: [
        WebViewWidget(controller: _controller!),
        if (_isLoading)
          const ColoredBox(
            color: Colors.black,
            child: Center(
              child: CircularProgressIndicator(color: Color(0xFFFFB703)),
            ),
          ),
      ],
    );
  }
}
