import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/ai_analysis_result.dart';
import '../../data/services/ai_trading_service.dart';
import '../../data/services/market_data_service.dart';
import '../providers/settings_provider.dart';
import '../providers/execution_provider.dart';
import '../widgets/sniper_lab_panel.dart';
import '../widgets/trading_chart_widget.dart';
import 'auto_trader_screen.dart';

class ChartsScreen extends StatefulWidget {
  const ChartsScreen({super.key});

  @override
  State<ChartsScreen> createState() => _ChartsScreenState();
}

class _ChartsScreenState extends State<ChartsScreen> {
  final MarketDataService _marketService = MarketDataService();
  final AiTradingService _aiService = AiTradingService();

  // Active States from Screenshot 1
  int _activeTopTab = 0; // 0 = تحليل كامل, 1 = إشارة تداول
  int _activeTimeframeIndex = 2; // Default: 15m (مضاربة سريعة), with 1m/5m Scalping at left
  String _selectedSymbol = 'XAUUSD'; // Default from screenshot: Gold Spot
  String _tvSymbol = 'OANDA:XAUUSD';
  String _currentInterval = '15';
  bool _isAnalyzing = false;
  AiAnalysisResult? _currentAnalysis;

  final List<Map<String, String>> _timeframes = [
    {'name': 'سكالب 1m', 'interval': '1', 'api': '1m'},
    {'name': 'سكالب 5m', 'interval': '5', 'api': '5m'},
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

                    if (primary.stopLoss > 0 && primary.takeProfits.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF141414),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isWait ? AppTheme.gold.withValues(alpha: 0.3) : statusColor.withValues(alpha: 0.55),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isWait
                                  ? '📐 مستويات الاختراق والوقف المرجعية (قبل التفعيل):'
                                  : '🎯 الأهداف ووقف الخسارة الفورية:',
                              style: TextStyle(
                                color: isWait ? AppTheme.gold : Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildIndicatorCard(
                                    'الدخول',
                                    primary.entryFrom < 10
                                        ? primary.entryFrom.toStringAsFixed(5)
                                        : currency.format(primary.entryFrom),
                                    AppTheme.gold,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _buildIndicatorCard(
                                    'وقف الخسارة SL',
                                    primary.stopLoss < 10
                                        ? primary.stopLoss.toStringAsFixed(5)
                                        : currency.format(primary.stopLoss),
                                    AppTheme.sellRed,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildIndicatorCard(
                                    'TP1 (50%+BE)',
                                    primary.takeProfits[0] < 10
                                        ? primary.takeProfits[0].toStringAsFixed(5)
                                        : currency.format(primary.takeProfits[0]),
                                    AppTheme.buyGreen,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                if (primary.takeProfits.length > 1)
                                  Expanded(
                                    child: _buildIndicatorCard(
                                      'TP2',
                                      primary.takeProfits[1] < 10
                                          ? primary.takeProfits[1].toStringAsFixed(5)
                                          : currency.format(primary.takeProfits[1]),
                                      AppTheme.buyGreen,
                                    ),
                                  ),
                                if (primary.takeProfits.length > 2) ...[
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: _buildIndicatorCard(
                                      'TP3',
                                      primary.takeProfits[2] < 10
                                          ? primary.takeProfits[2].toStringAsFixed(5)
                                          : currency.format(primary.takeProfits[2]),
                                      AppTheme.gold,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],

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

                    // Dedicated Scalping Strategies Card when 1m/3m/5m is analyzed
                    if (analysis.scalpDetails != null) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF14120B),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppTheme.gold, width: 1.2),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.flash_on_rounded, color: AppTheme.gold, size: 20),
                                    SizedBox(width: 6),
                                    Text('محرك السكالبينج المتخصص (Scalp Lab):', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5)),
                                  ],
                                ),
                                Text(
                                  analysis.scalpDetails!.estimatedDuration,
                                  style: const TextStyle(color: AppTheme.gold, fontSize: 11, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildIndicatorCard(
                                    'StochRSI K/D',
                                    '${analysis.scalpDetails!.stochK.toStringAsFixed(0)} / ${analysis.scalpDetails!.stochD.toStringAsFixed(0)}',
                                    Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _buildIndicatorCard(
                                    'Bollinger Squeeze',
                                    analysis.scalpDetails!.isSqueezeActive ? 'انكماش نشط 🔥' : '${analysis.scalpDetails!.bbBandwidthPct.toStringAsFixed(2)}%',
                                    analysis.scalpDetails!.isSqueezeActive ? AppTheme.gold : Colors.white70,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _buildIndicatorCard(
                                    'فلتر السبريد',
                                    analysis.scalpDetails!.passesSpreadFilter
                                        ? 'ناجح (${analysis.scalpDetails!.expectedRewardPct.toStringAsFixed(2)}%)'
                                        : 'مرفوض (${analysis.scalpDetails!.spreadPct.toStringAsFixed(3)}%)',
                                    analysis.scalpDetails!.passesSpreadFilter ? AppTheme.buyGreen : AppTheme.sellRed,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            for (final hit in analysis.scalpDetails!.strategyHits) ...[
                              Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1A1A1A),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: hit.bias == 'BUY'
                                        ? AppTheme.buyGreen.withValues(alpha: 0.4)
                                        : (hit.bias == 'SELL'
                                            ? AppTheme.sellRed.withValues(alpha: 0.4)
                                            : Colors.white12),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: hit.bias == 'BUY'
                                            ? AppTheme.buyGreen
                                            : (hit.bias == 'SELL' ? AppTheme.sellRed : Colors.white24),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        hit.bias,
                                        style: TextStyle(
                                          color: hit.bias == 'NEUTRAL' ? Colors.white : Colors.black,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 10.5,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(hit.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
                                          const SizedBox(height: 2),
                                          Text(hit.description, style: const TextStyle(color: Color(0xFFBBBBBB), fontSize: 11.5)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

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
                    if (!isWait) ...[
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.gold,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          icon: const Icon(Icons.bolt_rounded),
                          label: Text(
                            'تنفيذ على المحفظة / MT5 ⚡ (${primary.direction} ${primary.orderType})',
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5),
                          ),
                          onPressed: () async {
                            final execProvider = context.read<ExecutionProvider>();
                            final rootContext = this.context;
                            final messenger = ScaffoldMessenger.of(rootContext);
                            final navigator = Navigator.of(rootContext);
                            Navigator.pop(context);
                            final ok = await execProvider.executeSignal(analysis);
                            if (!mounted) return;
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  ok
                                      ? '✅ تم إرسال الصفقة (${primary.direction} ${analysis.symbol}) بنجاح'
                                      : '⚠️ تعذّر تنفيذ الصفقة — راجع سجل التنفيذ في صفحة البوت',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                                ),
                                backgroundColor: const Color(0xFF1A1A1A),
                                action: SnackBarAction(
                                  label: 'فتح البوت',
                                  textColor: AppTheme.gold,
                                  onPressed: () {
                                    navigator.push(
                                      MaterialPageRoute(builder: (_) => const AutoTraderScreen()),
                                    );
                                  },
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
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
          // Top Three Tabs: تحليل كامل | إشارة تداول | قناص A+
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
                const SizedBox(width: 8),
                Expanded(
                  child: _buildTopTab(
                    title: 'إشارة تداول',
                    icon: Icons.bar_chart_rounded,
                    isActive: _activeTopTab == 1,
                    onTap: () => setState(() => _activeTopTab = 1),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildTopTab(
                    title: 'قناص A+',
                    icon: Icons.gps_fixed_rounded,
                    isActive: _activeTopTab == 2,
                    onTap: () => setState(() => _activeTopTab = 2),
                  ),
                ),
              ],
            ),
          ),

          if (_activeTopTab == 2)
            Expanded(
              child: SniperLabPanel(
                initialSymbol: _selectedSymbol,
                onSymbolChanged: (sym) {
                  final match = _symbols.where((e) => e['symbol'] == sym);
                  if (match.isNotEmpty) {
                    setState(() {
                      _selectedSymbol = sym;
                      _tvSymbol = match.first['tv']!;
                    });
                  }
                },
              ),
            )
          else ...[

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
                      TradingChartWidget(
                        tvSymbol: _tvSymbol,
                        interval: _currentInterval,
                      ),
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
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFF18150C) : const Color(0xFF121212),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isActive ? AppTheme.goldBorder : const Color(0xFF262626),
            width: isActive ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: isActive ? AppTheme.gold : const Color(0xFF757575), size: 17),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isActive ? Colors.white : const Color(0xFF757575),
                  fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
