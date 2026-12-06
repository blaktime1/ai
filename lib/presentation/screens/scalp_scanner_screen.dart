import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/ai_analysis_result.dart';
import '../../data/services/market_data_service.dart';
import '../../data/services/news_session_service.dart';
import '../../data/services/scalping_engine.dart';
import '../../data/services/telegram_service.dart';
import '../providers/execution_provider.dart';
import 'auto_trader_screen.dart';

class ScalpScannerScreen extends StatefulWidget {
  const ScalpScannerScreen({super.key});

  @override
  State<ScalpScannerScreen> createState() => _ScalpScannerScreenState();
}

class _ScalpScannerScreenState extends State<ScalpScannerScreen> {
  final MarketDataService _marketService = MarketDataService();
  final ScalpingEngine _scalpingEngine = ScalpingEngine();
  final NewsSessionService _newsService = NewsSessionService();
  final TelegramService _telegramService = TelegramService();

  String _selectedTf = '5m';
  bool _isScanning = false;
  final List<AiAnalysisResult> _results = [];
  NewsShieldStatus? _newsStatus;

  final List<String> _pairs = const [
    'XAUUSD',
    'BTCUSDT',
    'ETHUSDT',
    'SOLUSDT',
    'EURUSD',
  ];

  @override
  void initState() {
    super.initState();
    _runScalpScan();
  }

  String _fmtPrice(double value, String symbol) {
    if (value == 0) return '0.00';
    final clean = symbol.toUpperCase();
    if (clean.contains('EUR') || clean.contains('GBP') || value.abs() < 10) {
      return value.toStringAsFixed(5);
    }
    return value.toStringAsFixed(2);
  }

  Future<void> _runScalpScan() async {
    setState(() {
      _isScanning = true;
      _results.clear();
    });

    final newsCheck = await _newsService.checkEconomicNewsShield(enabled: true);
    if (mounted) {
      setState(() => _newsStatus = newsCheck);
    }

    for (final sym in _pairs) {
      try {
        final bundle = await _marketService.fetchMarketBundle(
          sym,
          primaryInterval: _selectedTf,
        );
        final res = await _scalpingEngine.analyzeScalp(
          symbol: sym,
          timeframe: _selectedTf,
          candles: bundle.primaryCandles,
          anchor15mCandles: bundle.htf1hCandles,
          anchor1hCandles: bundle.htf4hCandles,
          orderFlow: bundle.orderFlow,
          dataSourceWarning: bundle.dataSourceWarning,
        );
        if (mounted) {
          setState(() => _results.add(res));
        }
      } catch (_) {}
    }

    if (mounted) {
      setState(() => _isScanning = false);
    }
  }

  Future<void> _sendToTelegram(AiAnalysisResult res) async {
    final p = res.primarySignal;
    final priceStr = _fmtPrice(res.currentPrice, res.symbol);
    final entryStr = _fmtPrice(p.entryFrom, res.symbol);
    final slStr = _fmtPrice(p.stopLoss, res.symbol);
    final tp1Str = p.takeProfits.isNotEmpty ? _fmtPrice(p.takeProfits[0], res.symbol) : '-';
    final tp2Str = p.takeProfits.length > 1 ? _fmtPrice(p.takeProfits[1], res.symbol) : '-';
    final tp3Str = p.takeProfits.length > 2 ? _fmtPrice(p.takeProfits[2], res.symbol) : '-';

    final msg = '⚡ <b>إشارة سكالبينج ($_selectedTf) — ${res.symbol}</b>\n'
        'الاتجاه: <b>${p.direction}</b> (ثقة ${p.favourability}%)\n'
        'السعر الحالي: <code>$priceStr</code>\n'
        '📍 الدخول: <code>$entryStr</code>\n'
        '🛑 وقف الخسارة SL: <code>$slStr</code>\n'
        '🎯 TP1 (50% + Breakeven): <code>$tp1Str</code>\n'
        '🎯 TP2: <code>$tp2Str</code>\n'
        '🎯 TP3: <code>$tp3Str</code>\n'
        '💡 ${p.setupDescription}';

    final ok = await _telegramService.notifyIfEnabled(msg);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? '📲 تم إرسال خطة ${res.symbol} إلى تليجرام بنجاح'
              : '⚠️ فعّل تليجرام وأدخل التوكن في الإعدادات أولاً',
        ),
        backgroundColor: const Color(0xFF1A1A1A),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = NewsSessionService.evaluateSession(
      DateTime.now().toUtc(),
      symbol: 'XAUUSD',
      sessionMode: 'LONDON_NY',
      enabled: false,
    );

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('ماسح استراتيجيات السكالبينج ⚡'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: AppTheme.gold),
            onPressed: _isScanning ? null : _runScalpScan,
            tooltip: 'تحديث المسح السريع',
          ),
        ],
      ),
      body: Column(
        children: [
          // Timeframe Selector: 1m, 3m, 5m
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: const Color(0xFF0E0E0E),
            child: Row(
              children: [
                const Text('فريم السكالب:', style: TextStyle(color: AppTheme.textSecondary, fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(width: 10),
                for (final tf in ['1m', '3m', '5m'])
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: InkWell(
                      onTap: () {
                        if (_isScanning || _selectedTf == tf) return;
                        setState(() => _selectedTf = tf);
                        _runScalpScan();
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                        decoration: BoxDecoration(
                          color: _selectedTf == tf ? AppTheme.gold : const Color(0xFF181818),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _selectedTf == tf ? AppTheme.gold : const Color(0xFF2B2B2B),
                          ),
                        ),
                        child: Text(
                          '⚡ $tf',
                          style: TextStyle(
                            color: _selectedTf == tf ? Colors.black : Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Live Session & News Shield Status Bar
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: const BoxDecoration(
              color: Color(0xFF12100A),
              border: Border(bottom: BorderSide(color: Color(0xFF2A2414))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '🕒 الجلسة الحالية: ${session.sessionName} (${session.utcHour.toString().padLeft(2, '0')}:00 UTC)',
                  style: TextStyle(
                    color: session.isKillzoneActive ? AppTheme.buyGreen : AppTheme.gold,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (_newsStatus != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    _newsStatus!.statusMessage,
                    style: TextStyle(
                      color: _newsStatus!.isBlocked ? AppTheme.sellRed : const Color(0xFFBBBBBB),
                      fontSize: 11,
                      fontWeight: _newsStatus!.isBlocked ? FontWeight.w800 : FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),

          if (_isScanning)
            const LinearProgressIndicator(
              color: AppTheme.gold,
              backgroundColor: Color(0xFF1A1A1A),
            ),

          Expanded(
            child: _results.isEmpty && _isScanning
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircularProgressIndicator(color: AppTheme.gold),
                        SizedBox(height: 14),
                        Text(
                          'جاري فحص VWAP + Squeeze + Liquidity Sweep + الأهداف...',
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _results.length,
                    itemBuilder: (context, idx) {
                      final res = _results[idx];
                      return _buildScalpCard(res);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildScalpCard(AiAnalysisResult res) {
    final p = res.primarySignal;
    final scalp = res.scalpDetails;
    final bt = res.backtest;
    final Color statusColor = p.isWait
        ? AppTheme.gold
        : (p.isBuy ? AppTheme.buyGreen : AppTheme.sellRed);

    final double price = res.currentPrice;
    final double slDistAbs = (price - p.stopLoss).abs();
    final double slPct = price > 0 ? (slDistAbs / price) * 100.0 : 0.0;
    final double tp1 = p.takeProfits.isNotEmpty ? p.takeProfits[0] : 0.0;
    final double tp2 = p.takeProfits.length > 1 ? p.takeProfits[1] : 0.0;
    final double tp3 = p.takeProfits.length > 2 ? p.takeProfits[2] : 0.0;

    final double tp1Pct = price > 0 ? ((tp1 - price).abs() / price) * 100.0 : 0.0;
    final double tp2Pct = price > 0 ? ((tp2 - price).abs() / price) * 100.0 : 0.0;
    final double tp3Pct = price > 0 ? ((tp3 - price).abs() / price) * 100.0 : 0.0;

    final bool hasCalculatedLevels = p.stopLoss > 0 && tp1 > 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: statusColor.withValues(alpha: 0.45), width: 1.3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: statusColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      p.isWait ? 'WAIT' : p.direction,
                      style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 12.5),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        res.symbol,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
                      ),
                      Text(
                        'السعر الحي: ${_fmtPrice(price, res.symbol)}',
                        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11, fontFamily: 'monospace'),
                      ),
                    ],
                  ),
                ],
              ),
              Text(
                bt != null && bt.totalSignals > 0
                    ? 'اختبار: ${bt.winRate.toStringAsFixed(0)}% | توافق ${p.favourability}%'
                    : 'توافق: ${p.favourability}%',
                style: TextStyle(color: statusColor, fontWeight: FontWeight.w800, fontSize: 11.5),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            p.setupDescription,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
          ),
          if (p.isWait && p.reasoning.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              p.reasoning.split('\n').first,
              style: const TextStyle(color: AppTheme.gold, fontSize: 11.5),
            ),
          ],
          if (scalp != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: scalp.strategyHits.map((h) {
                final c = h.bias == 'BUY'
                    ? AppTheme.buyGreen
                    : (h.bias == 'SELL' ? AppTheme.sellRed : Colors.white38);
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: c.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: c.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    '${h.name}: ${h.bias}',
                    style: TextStyle(color: c == Colors.white38 ? Colors.white70 : c, fontSize: 10.5, fontWeight: FontWeight.w700),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            Text(
              'StochRSI: K=${scalp.stochK.toStringAsFixed(0)} | Squeeze: ${scalp.isSqueezeActive ? "نعم 🔥" : "لا"} | سبريد: ${scalp.spreadPct.toStringAsFixed(3)}% | مدة: ${scalp.estimatedDuration}',
              style: const TextStyle(color: Color(0xFFAAAAAA), fontSize: 11),
            ),
          ],
          if (hasCalculatedLevels) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF181818),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: p.isWait ? AppTheme.gold.withValues(alpha: 0.25) : statusColor.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        p.isWait
                            ? '📐 خريطة الأهداف والوقف المرجعية (عند الكسر فقط):'
                            : '🎯 خطة الدخول والخروج الدقيقة (SL & TP1-3):',
                        style: TextStyle(
                          color: p.isWait ? AppTheme.gold : Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 11.5,
                        ),
                      ),
                      Text(
                        'R:R 1:1.35 → 1:3.0',
                        style: const TextStyle(color: AppTheme.textMuted, fontSize: 10, fontFamily: 'monospace'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _levelBox(
                          'نطاق الدخول',
                          p.entryFrom == p.entryTo
                              ? _fmtPrice(p.entryFrom, res.symbol)
                              : '${_fmtPrice(p.entryFrom, res.symbol)} - ${_fmtPrice(p.entryTo, res.symbol)}',
                          AppTheme.gold,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _levelBox(
                          'وقف الخسارة SL (-${slPct.toStringAsFixed(2)}%)',
                          _fmtPrice(p.stopLoss, res.symbol),
                          AppTheme.sellRed,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _levelBox(
                          'TP1 (+${tp1Pct.toStringAsFixed(2)}%)',
                          _fmtPrice(tp1, res.symbol),
                          AppTheme.buyGreen,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _levelBox(
                          'TP2 (+${tp2Pct.toStringAsFixed(2)}%)',
                          _fmtPrice(tp2, res.symbol),
                          AppTheme.buyGreen,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _levelBox(
                          'TP3 (+${tp3Pct.toStringAsFixed(2)}%)',
                          _fmtPrice(tp3, res.symbol),
                          AppTheme.gold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '💡 قاعدة الخروج: أغلق 50% عند TP1 وانقل وقف الخسارة إلى نقطة الدخول لحماية الصفقة.',
                    style: const TextStyle(color: AppTheme.textSecondary, fontSize: 10.5),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              if (!p.isWait)
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.gold,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.bolt_rounded, size: 17),
                    label: const Text('تنفيذ الصفقة ⚡', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                    onPressed: () async {
                      final exec = context.read<ExecutionProvider>();
                      final ok = await exec.executeSignal(res);
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? '✅ تم إرسال صفقة ${p.direction} ${res.symbol} إلى المحفظة / MT5'
                                : '⚠️ تعذّر التنفيذ — تحقق من حد الصفقات أو الأخبار في مركز البوت',
                          ),
                          action: SnackBarAction(
                            label: 'مركز البوت',
                            textColor: AppTheme.gold,
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const AutoTraderScreen()),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              if (!p.isWait) const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: AppTheme.gold.withValues(alpha: 0.45)),
                    foregroundColor: AppTheme.gold,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.send_rounded, size: 15),
                  label: const Text('تليجرام', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5)),
                  onPressed: () => _sendToTelegram(res),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _levelBox(String label, String value, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF101010),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: accent, fontSize: 9.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}
