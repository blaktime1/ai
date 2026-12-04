import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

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
  static final Set<String> _registeredViewTypes = <String>{};

  String get _viewType =>
      'tv-iframe-${widget.tvSymbol}-${widget.interval}-${widget.studies.join('_')}';

  void _ensureRegistered(String viewType) {
    if (_registeredViewTypes.contains(viewType)) return;
    _registeredViewTypes.add(viewType);

    final encodedSymbol = Uri.encodeComponent(widget.tvSymbol);
    final encodedInterval = Uri.encodeComponent(widget.interval);
    final studiesParam = widget.studies.isNotEmpty
        ? '&studies=${Uri.encodeComponent(widget.studies.join(','))}'
        : '';

    final embedUrl =
        'https://www.tradingview.com/widgetembed/'
        '?frameElementId=$viewType'
        '&symbol=$encodedSymbol'
        '&interval=$encodedInterval'
        '&hidesidetoolbar=0'
        '&symboledit=0'
        '&saveimage=0'
        '&toolbarbg=000000'
        '&theme=dark'
        '&style=1'
        '&timezone=Etc%2FUTC'
        '&locale=ar'
        '$studiesParam';

    ui_web.platformViewRegistry.registerViewFactory(viewType, (int viewId) {
      final iframe = web.HTMLIFrameElement()
        ..src = embedUrl
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.backgroundColor = '#000000'
        ..allowFullscreen = true;
      return iframe;
    });
  }

  @override
  Widget build(BuildContext context) {
    final vt = _viewType;
    _ensureRegistered(vt);
    return Container(
      color: Colors.black,
      child: HtmlElementView(
        key: ValueKey(vt),
        viewType: vt,
      ),
    );
  }
}
