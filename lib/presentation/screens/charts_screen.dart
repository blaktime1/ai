import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/ai_analysis_result.dart';
import '../../data/services/ai_trading_service.dart';
import '../../data/services/market_data_service.dart';
import '../providers/settings_provider.dart';

class ChartsScreen extends StatefulWidget {
  const ChartsScreen({super.key});

  @override
  State<ChartsScreen> createState() => _ChartsScreenState();
}

class _ChartsScreenState extends State<ChartsScreen> {
  late final WebViewController _webViewController;
  final MarketDataService _marketService = MarketDataService();
  final AiTradingService _aiService = AiTradingService();

  // Active States from Screenshot 1
  int _activeTopTab = 0; // 0 = تحليل كامل, 1 = إشارة تداول
  int _activeTimeframeIndex = 0; // 0 = مضاربة سريعة (15m)
  String _selectedSymbol = 'XAUUSD'; // Default from screenshot: Gold Spot
  String _tvSymbol = 'OANDA:XAUUSD';
  String _currentInterval = '15';
  bool _isAnalyzing = false;
  AiAnalysisResult? _currentAnalysis;

  final List<Map<String, String>> _timeframes = [
    {'name': 'مضاربة سريعة', 'interval': '15', 'api': '15m'},
    {'name': 'تداول يومي', 'interval': '60', 'api': '1h'},
    {'name': 'تداول متأرجح', 'interval': '240', 'api': '4h'},
    {'name': 'طويل الأجل', 'interval': 'D', 'api': '1d'},
  ];

  final List<Map<String, String>> _symbols = [
    {'symbol': 'XAUUSD', 'tv': 'OANDA:XAUUSD', 'name': 'Gold Spot / U.S. Dollar'},
    {'symbol': 'BTCUSDT', 'tv': 'BINANCE:BTCUSDT', 'name': 'Bitcoin / Tether USDT'},
    {'symbol': 'ETHUSDT', 'tv': 'BINANCE:ETHUSDT', 'name': 'Ethereum / Tether USDT'},
    {'symbol': 'SOLUSDT', 'tv': 'BINANCE:SOLUSDT', 'name': 'Solana / Tether USDT'},
    {'symbol': 'EURUSD', 'tv': 'FX:EURUSD', 'name': 'Euro / U.S. Dollar'},
  ];

  @override
  void initState() {
    super.initState();
    _initWebView();
  }

  void _initWebView() {
    _webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(NavigationDelegate(onPageFinished: (_) {}));
    _loadTradingView();
  }

  void _loadTradingView() {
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
            "symbol": "$_tvSymbol",
            "interval": "$_currentInterval",
            "timezone": "Etc/UTC",
            "theme": "dark",
            "style": "1",
            "locale": "ar",
            "toolbar_bg": "#000000",
            "enable_publishing": false,
            "allow_symbol_change": false,
            "container_id": "tv_container",
            "hide_side_toolbar": false
          });
        </script>
      </body>
    </html>
    ''';
    _webViewController.loadHtmlString(html);
  }

  Future<void> _performAnalysis() async {
    setState(() => _isAnalyzing = true);
    final settings = context.read<SettingsProvider>();

    try {
      // 1. Fetch Multi-Timeframe Bundle (300 candles + 1H + 4H + 1D + OrderFlow/DXY)
      final intervalApi = _timeframes[_activeTimeframeIndex]['api']!;
      final bundle = await _marketService.fetchMarketBundle(
        _selectedSymbol,
        primaryInterval: intervalApi,
      );

      // 2. Run Deep Institutional Self-Learning AI Analysis
      final result = await _aiService.performDeepChartAnalysis(
        symbol: _selectedSymbol,
        timeframe: intervalApi,
        liveCandles: bundle.primaryCandles,
        htf1hCandles: bundle.htf1hCandles,
        htf4hCandles: bundle.htf4hCandles,
        htf1dCandles: bundle.htf1dCandles,
        orderFlow: bundle.orderFlow,
        dataSourceWarning: bundle.dataSourceWarning,
        apiKey: settings.openAiApiKey,
      );

      setState(() {
        _currentAnalysis = result;
        _isAnalyzing = false;
      });

      if (mounted) {
        _showAnalysisBottomSheet(result);
      }
    } catch (e) {
      setState(() => _isAnalyzing = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ في التحليل: $e'), backgroundColor: AppTheme.sellRed),
        );
      }
    }
  }

  void _showAnalysisBottomSheet(AiAnalysisResult analysis) {
    final currency = NumberFormat('#,##0.00', 'en_US');
    final primary = analysis.primarySignal;
    final counter = analysis.counterTrade;
    final isBuy = primary.isBuy;
    final isWait = primary.isWait;
    final Color statusColor = isWait
        ? AppTheme.gold
        : (isBuy ? AppTheme.buyGreen : AppTheme.sellRed);
    final ind = analysis.indicators;
    final backtest = analysis.backtest;
    final mtf = analysis.mtfContext;
    final weights = analysis.adaptiveWeights;
    final flow = analysis.orderFlow;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.90,
          decoration: const BoxDecoration(
            color: Color(0xFF0F0F0F),
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(top: BorderSide(color: AppTheme.gold, width: 2)),
          ),
          child: Column(
            children: [
              // Sheet Handle
              Container(
                margin: const EdgeInsets.only(top: 12),
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),

              // Title Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 14.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.bolt_rounded, color: AppTheme.gold, size: 26),
                        const SizedBox(width: 8),
                        Text(
                          'التحليل الكمي المتكيف (${analysis.symbol})',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white70),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              const Divider(color: Color(0xFF222222), height: 1),

              // Analysis Body
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(18),
                  children: [
                    if (analysis.dataSourceWarning != null) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.gold.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.gold.withValues(alpha: 0.4)),
                        ),
                        child: Text(
                          '⚠️ ${analysis.dataSourceWarning}',
                          style: const TextStyle(color: AppTheme.gold, fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],

                    if (analysis.newlyResolvedCount > 0) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.buyGreen.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.buyGreen.withValues(alpha: 0.5)),
                        ),
                        child: Text(
                          '🧠 تم تقييم ${analysis.newlyResolvedCount} صفقة سابقة ضد السوق الحقيقي وتحديث أوزان النموذج تلقائياً!',
                          style: const TextStyle(color: AppTheme.buyGreen, fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],

                    // Signal Badge Box
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: statusColor, width: 1.5),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                decoration: BoxDecoration(
                                  color: statusColor,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  isWait ? 'WAIT (انتظار - لا تدخل)' : '${primary.direction} (${primary.orderType})',
                                  style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 13),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Colors.black45,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: statusColor.withValues(alpha: 0.5)),
                                ),
                                child: Text(
                                  'التوافق الموزون: ${primary.favourability}%',
                                  style: TextStyle(
                                    color: statusColor,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Text(
                            primary.setupDescription,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15.5),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            primary.reasoning,
                            style: const TextStyle(color: Color(0xFFD0D0D0), fontSize: 13, height: 1.5),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Self-Learning & Micro-Backtest & MTF Intelligence Card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF131318),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppTheme.gold.withValues(alpha: 0.4)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.psychology_rounded, color: AppTheme.gold, size: 20),
                              SizedBox(width: 8),
                              Text('الذكاء التكيفي والاختبار التاريخي (Self-Learning):', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5)),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (mtf != null) ...[
                            Text('🔄 توافق الأطر الكبرى: ${mtf.summary}', style: const TextStyle(color: Color(0xFFD0D0D0), fontSize: 12, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 8),
                          ],
                          Row(
                            children: [
                              Expanded(
                                child: _buildIndicatorCard(
                                  'اختبار ${backtest?.sampleCandles ?? 0} شمعة',
                                  backtest != null && backtest.totalSignals > 0
                                      ? '${backtest.winRate.toStringAsFixed(0)}% (${backtest.wins}W/${backtest.losses}L)'
                                      : 'عينة متوازنة',
                                  (backtest?.winRate ?? 0) >= 55 ? AppTheme.buyGreen : AppTheme.gold,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _buildIndicatorCard(
                                  'معامل الربح (PF)',
                                  backtest != null ? backtest.profitFactor.toStringAsFixed(2) : '1.00',
                                  (backtest?.profitFactor ?? 1.0) >= 1.3 ? AppTheme.buyGreen : AppTheme.gold,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _buildIndicatorCard(
                                  'التعلّم الذاتي',
                                  weights != null && weights.totalTrades > 0
                                      ? '${weights.winRate.toStringAsFixed(0)}% (${weights.totalTrades} صفقة)'
                                      : 'قيد التأسيس',
                                  AppTheme.gold,
                                ),
                              ),
                            ],
                          ),
                          if (weights != null && weights.learnedNotes.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            const Text('أحدث الدروس المستفادة من السوق:', style: TextStyle(color: AppTheme.gold, fontSize: 11.5, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            for (final note in weights.learnedNotes.take(2))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: Text(note, style: const TextStyle(color: Color(0xFFBBBBBB), fontSize: 11.5)),
                              ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Target Levels (Entry, SL, TP1, TP2, TP3) or Key Breakout Zones for WAIT
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF141414),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFF262626)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.gps_fixed_rounded, color: AppTheme.gold, size: 18),
                              const SizedBox(width: 8),
                              Text(
                                isWait ? 'نطاق التذبذب ونقاط الاختراق المنتظرة:' : 'مستويات الصفقة والأهداف الفنية بدقة:',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _buildLevelBox(isWait ? 'النطاق المحصور (Range)' : 'نطاق الدخول (Entry Zone)', '${currency.format(primary.entryFrom)} - ${currency.format(primary.entryTo)}', AppTheme.gold),
                          const SizedBox(height: 8),
                          _buildLevelBox(isWait ? 'دعم كسر البيع' : 'وقف الخسارة (Stop Loss)', currency.format(primary.stopLoss), AppTheme.sellRed),
                          const SizedBox(height: 8),
                          for (int i = 0; i < primary.takeProfits.length; i++) ...[
                            _buildLevelBox(isWait ? 'مقاومة هدف ${i + 1}' : 'الهدف ${i + 1} (Take Profit ${i + 1})', currency.format(primary.takeProfits[i]), AppTheme.buyGreen),
                            if (i < primary.takeProfits.length - 1) const SizedBox(height: 8),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Real Quantitative Indicators Grid
                    if (ind != null) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF121212),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppTheme.gold.withValues(alpha: 0.3)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.analytics_rounded, color: AppTheme.gold, size: 18),
                                SizedBox(width: 8),
                                Text('المؤشرات الكمية والسيولة الحقيقية:', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5)),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(child: _buildIndicatorCard('Wilder RSI', ind.rsi.toStringAsFixed(1), ind.rsi > 70 ? AppTheme.sellRed : (ind.rsi < 30 ? AppTheme.buyGreen : Colors.white))),
                                const SizedBox(width: 8),
                                Expanded(child: _buildIndicatorCard('ADX (القوة)', ind.adx.toStringAsFixed(1), ind.adx < 18 ? AppTheme.sellRed : AppTheme.buyGreen)),
                                const SizedBox(width: 8),
                                Expanded(child: _buildIndicatorCard('ATR (14)', ind.atr.toStringAsFixed(2), AppTheme.gold)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(child: _buildIndicatorCard('VPOC (السيولة)', ind.vpoc.toStringAsFixed(2), AppTheme.gold)),
                                const SizedBox(width: 8),
                                Expanded(child: _buildIndicatorCard('VWAP', ind.vwap.toStringAsFixed(2), Colors.white)),
                                const SizedBox(width: 8),
                                Expanded(child: _buildIndicatorCard('حجم التداول', '${ind.volumeChange > 0 ? '+' : ''}${ind.volumeChange.toStringAsFixed(1)}%', ind.volumeChange >= 0 ? AppTheme.buyGreen : AppTheme.sellRed)),
                              ],
                            ),
                            if (flow != null && (flow.hasCryptoOrderFlow || flow.hasDxyContext)) ...[
                              const SizedBox(height: 8),
                              Text(
                                flow.hasCryptoOrderFlow
                                    ? '📘 دفتر الأوامر: عدم توازن ${(flow.bidAskImbalance * 100).toStringAsFixed(1)}% | جدار شراء ${flow.topBidWall.toStringAsFixed(2)} | جدار بيع ${flow.topAskWall.toStringAsFixed(2)}'
                                    : '💵 مؤشر الدولار DXY: ${flow.dxyTrend} (${flow.dxyChangePct.toStringAsFixed(2)}%)',
                                style: const TextStyle(color: AppTheme.gold, fontSize: 11.5, fontFamily: 'monospace'),
                              ),
                            ],
                            const SizedBox(height: 8),
                            Text('🏛️ الهيكل: ${ind.structureBreak} | المصيدة: ${ind.liquiditySweep} | الدايفرجنس: ${ind.rsiDivergence}', style: const TextStyle(color: Color(0xFFBBBBBB), fontSize: 11.5)),
                            const SizedBox(height: 4),
                            Text('📦 ${ind.orderBlockType}: [${ind.orderBlockLow.toStringAsFixed(2)} - ${ind.orderBlockHigh.toStringAsFixed(2)}]', style: const TextStyle(color: Color(0xFFBBBBBB), fontSize: 11.5, fontFamily: 'monospace')),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Counter Trade (Hedging Plan)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF16130A),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppTheme.gold.withValues(alpha: 0.4)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.shield_outlined, color: AppTheme.gold, size: 18),
                                  SizedBox(width: 8),
                                  Text('خطة التحوط المعاكسة (Counter-Trade Hedge):', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
                                ],
                              ),
                              Text('مخاطرة: ${counter.riskLevel}', style: const TextStyle(color: AppTheme.gold, fontSize: 11, fontWeight: FontWeight.w700)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(counter.description, style: const TextStyle(color: Color(0xFFBBBBBB), fontSize: 12.5)),
                          const SizedBox(height: 8),
                          Text(
                            'الدخول: ${currency.format(counter.entryFrom)} | وقف الخسارة: ${currency.format(counter.stopLoss)} | الهدف: ${currency.format(counter.takeProfit)}',
                            style: const TextStyle(color: AppTheme.gold, fontWeight: FontWeight.w800, fontSize: 12.5, fontFamily: 'monospace'),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // AI Recommendation
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('💡 توجيهات الذكاء الاصطناعي وإدارة رأس المال:', style: TextStyle(color: AppTheme.gold, fontWeight: FontWeight.w800, fontSize: 13)),
                          const SizedBox(height: 6),
                          Text(
                            analysis.aiRecommendation,
                            style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.5),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            primary.generalAnalysis,
                            style: const TextStyle(color: Color(0xFFAAAAAA), fontSize: 12, height: 1.45),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildIndicatorCard(String title, String val, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: Color(0xFF888888), fontSize: 10, fontWeight: FontWeight.w600)),
          const SizedBox(height: 3),
          Text(val, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w800, fontFamily: 'monospace')),
        ],
      ),
    );
  }

  Widget _buildLevelBox(String title, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1C),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: const TextStyle(color: Color(0xFFAAAAAA), fontSize: 12.5, fontWeight: FontWeight.w600)),
          Text(
            value,
            style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 14, fontFamily: 'monospace'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('تحليل الرسم البياني'),
        actions: const [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16.0),
            child: Icon(Icons.workspace_premium_rounded, color: AppTheme.gold, size: 28),
          ),
        ],
      ),
      body: Column(
        children: [
          // Top Two Tabs: تحليل كامل | إشارة تداول
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: Row(
              children: [
                Expanded(
                  child: _buildTopTab(
                    title: 'تحليل كامل',
                    icon: Icons.description_rounded,
                    isActive: _activeTopTab == 0,
                    onTap: () => setState(() => _activeTopTab = 0),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildTopTab(
                    title: 'إشارة تداول',
                    icon: Icons.bar_chart_rounded,
                    isActive: _activeTopTab == 1,
                    onTap: () => setState(() => _activeTopTab = 1),
                  ),
                ),
              ],
            ),
          ),

          // Timeframe Filter Pills (مضاربة سريعة, تداول يومي, تداول متأرجح, طويل الأجل)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(_timeframes.length, (index) {
                  final tf = _timeframes[index];
                  final isSelected = _activeTimeframeIndex == index;
                  return Padding(
                    padding: const EdgeInsets.only(left: 8.0),
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          _activeTimeframeIndex = index;
                          _currentInterval = tf['interval']!;
                        });
                        _loadTradingView();
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: isSelected ? AppTheme.gold : const Color(0xFF161616),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected ? AppTheme.gold : const Color(0xFF2E2E2E),
                          ),
                        ),
                        child: Text(
                          tf['name']!,
                          style: TextStyle(
                            color: isSelected ? Colors.black : Colors.white,
                            fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),

          // If a signal exists and top tab is 'إشارة تداول', show active signal banner
          if (_currentAnalysis != null && _activeTopTab == 1) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
              child: InkWell(
                onTap: () => _showAnalysisBottomSheet(_currentAnalysis!),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: _currentAnalysis!.primarySignal.isWait
                        ? AppTheme.gold.withValues(alpha: 0.15)
                        : (_currentAnalysis!.primarySignal.isBuy
                            ? AppTheme.buyGreen.withValues(alpha: 0.15)
                            : AppTheme.sellRed.withValues(alpha: 0.15)),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _currentAnalysis!.primarySignal.isWait
                          ? AppTheme.gold
                          : (_currentAnalysis!.primarySignal.isBuy ? AppTheme.buyGreen : AppTheme.sellRed),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'إشارة حالية: ${_currentAnalysis!.primarySignal.direction} (${_currentAnalysis!.symbol}) - توافق ${_currentAnalysis!.primarySignal.favourability}%',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                      const Text(
                        'عرض التحليل ➔',
                        style: TextStyle(color: AppTheme.gold, fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],

          // TradingView Live Chart Box with Gold Border (Screenshot 1)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: AppTheme.goldBorder, width: 1.5),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(21),
                  child: Stack(
                    children: [
                      WebViewWidget(controller: _webViewController),
                      // Pair Quick Switcher Overlay at Top-Right
                      Positioned(
                        top: 10,
                        left: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppTheme.gold.withValues(alpha: 0.5)),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _selectedSymbol,
                              dropdownColor: const Color(0xFF161616),
                              icon: const Icon(Icons.arrow_drop_down, color: AppTheme.gold),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                              items: _symbols.map((s) {
                                return DropdownMenuItem(
                                  value: s['symbol'],
                                  child: Text(s['symbol']!),
                                );
                              }).toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  final found = _symbols.firstWhere((e) => e['symbol'] == val);
                                  setState(() {
                                    _selectedSymbol = val;
                                    _tvSymbol = found['tv']!;
                                  });
                                  _loadTradingView();
                                }
                              },
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // If a signal exists and top tab is 'إشارة تداول', show active signal banner
          // Big Yellow Action Button: "تحليل الرسم البياني"
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _isAnalyzing ? null : _performAnalysis,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.gold,
                  disabledBackgroundColor: AppTheme.gold.withValues(alpha: 0.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 6,
                ),
                child: _isAnalyzing
                    ? const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2.5)),
                          SizedBox(width: 12),
                          Text(
                            'جاري معالجة الشارت بنموذج الذكاء الاصطناعي...',
                            style: TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 14),
                          ),
                        ],
                      )
                    : Text(
                        _activeTopTab == 0 ? 'تحليل الرسم البياني' : 'توليد إشارة تداول فورية',
                        style: const TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopTab({
    required String title,
    required IconData icon,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFF18150C) : const Color(0xFF121212),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isActive ? AppTheme.goldBorder : const Color(0xFF262626),
            width: isActive ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: isActive ? AppTheme.gold : const Color(0xFF757575), size: 20),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                color: isActive ? Colors.white : const Color(0xFF757575),
                fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
                fontSize: 13.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
