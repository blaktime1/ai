import 'dart:math';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/learning_models.dart';
import '../../data/services/adaptive_learning_service.dart';
import '../providers/execution_provider.dart';
import '../widgets/brain_portability_card.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  final AdaptiveLearningService _learningService = AdaptiveLearningService();

  List<RecordedTradePrediction> _journal = [];
  AdaptiveWeights _selectedWeights = const AdaptiveWeights();
  String _selectedSymbol = 'XAUUSD';
  String _selectedProfileTf = 'scalp_5m';
  bool _loading = true;

  static const List<String> _symbols = [
    'XAUUSD',
    'BTCUSDT',
    'ETHUSDT',
    'SOLUSDT',
    'EURUSD',
  ];

  static const List<String> _profileTfs = [
    'scalp_1m',
    'scalp_5m',
    '15m',
    '1h',
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final j = await _learningService.getJournal();
    final w = await _learningService.getWeights(_selectedSymbol, _selectedProfileTf);
    if (!mounted) return;
    setState(() {
      _journal = j;
      _selectedWeights = w;
      _loading = false;
    });
  }

  Future<void> _reloadWeights() async {
    final w = await _learningService.getWeights(_selectedSymbol, _selectedProfileTf);
    if (!mounted) return;
    setState(() => _selectedWeights = w);
  }

  @override
  Widget build(BuildContext context) {
    final exec = context.watch<ExecutionProvider>();
    final closed = exec.closedPositions
        .where((p) => p.status == 'CLOSED')
        .toList()
        .reversed
        .toList();
    final usd = NumberFormat.currency(symbol: '\$', decimalDigits: 2);

    // Build Equity Curve starting from 10,000 (or inferred starting equity)
    final double totalRealized = closed.fold(0.0, (s, p) => s + p.realizedPnl);
    final double baseEquity = max(100.0, exec.paperBalance - totalRealized);
    final List<double> curvePoints = [baseEquity];
    double running = baseEquity;
    double peak = baseEquity;
    double maxDrawdownUsd = 0.0;
    double maxDrawdownPct = 0.0;

    int wins = 0;
    int losses = 0;
    double grossProfit = 0.0;
    double grossLoss = 0.0;
    double bestTrade = 0.0;
    double worstTrade = 0.0;

    final Map<String, Map<String, dynamic>> perSymbol = {};
    final Map<String, List<bool>> sessionOutcomes = {
      'آسيا (00-07 UTC)': [],
      'لندن (07-12 UTC)': [],
      'تداخل لندن/نيويورك (12-17)': [],
      'نيويورك (17-21 UTC)': [],
      'هادئة (21-00 UTC)': [],
    };

    for (final pos in closed) {
      final pnl = pos.realizedPnl;
      running += pnl;
      curvePoints.add(running);
      if (running > peak) peak = running;
      final dd = peak - running;
      if (dd > maxDrawdownUsd) {
        maxDrawdownUsd = dd;
        maxDrawdownPct = peak > 0 ? (dd / peak) * 100.0 : 0.0;
      }

      if (pnl >= 0) {
        wins++;
        grossProfit += pnl;
        if (pnl > bestTrade) bestTrade = pnl;
      } else {
        losses++;
        grossLoss += pnl.abs();
        if (pnl < worstTrade) worstTrade = pnl;
      }

      perSymbol.putIfAbsent(pos.symbol, () => {'count': 0, 'wins': 0, 'pnl': 0.0});
      perSymbol[pos.symbol]!['count'] = (perSymbol[pos.symbol]!['count'] as int) + 1;
      if (pnl >= 0) {
        perSymbol[pos.symbol]!['wins'] = (perSymbol[pos.symbol]!['wins'] as int) + 1;
      }
      perSymbol[pos.symbol]!['pnl'] = (perSymbol[pos.symbol]!['pnl'] as double) + pnl;

      final bucket = _sessionBucket(
        DateTime.fromMillisecondsSinceEpoch(pos.openedAtMs, isUtc: true).hour,
      );
      sessionOutcomes[bucket]?.add(pnl >= 0);
    }

    // Merge resolved Self-Learning journal outcomes into Session Heatmap
    for (final pred in _journal.where((j) => j.status == 'WIN' || j.status == 'LOSS')) {
      final bucket = _sessionBucket(
        DateTime.fromMillisecondsSinceEpoch(pred.createdAtMs, isUtc: true).hour,
      );
      sessionOutcomes[bucket]?.add(pred.status == 'WIN');
    }

    final int totalClosed = closed.length;
    final double winRate = totalClosed > 0 ? (wins / totalClosed) * 100.0 : 0.0;
    final double profitFactor = grossLoss > 0
        ? grossProfit / grossLoss
        : (grossProfit > 0 ? 9.99 : 0.0);
    final double expectancy = totalClosed > 0 ? totalRealized / totalClosed : 0.0;

    final int aiResolved = _journal.where((j) => j.status == 'WIN' || j.status == 'LOSS').length;
    final int aiWins = _journal.where((j) => j.status == 'WIN').length;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('لوحة التحليلات والأداء الكمي 📊'),
        actions: [
          IconButton(
            tooltip: 'تحديث الإحصائيات',
            onPressed: _loadData,
            icon: const Icon(Icons.refresh_rounded, color: AppTheme.gold),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.gold))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // 1. Equity Curve Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF111111),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppTheme.gold.withValues(alpha: 0.45)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'منحنى نمو المحفظة (Equity Curve)',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14),
                          ),
                          Text(
                            '${totalRealized >= 0 ? "+" : ""}${usd.format(totalRealized)}',
                            style: TextStyle(
                              color: totalRealized >= 0 ? AppTheme.buyGreen : AppTheme.sellRed,
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'الرصيد الحالي: ${usd.format(exec.currentEquity)} | أقصى تراجع: -${maxDrawdownPct.toStringAsFixed(2)}% (-${usd.format(maxDrawdownUsd)})',
                        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11.5),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 150,
                        width: double.infinity,
                        child: CustomPaint(
                          painter: _EquityCurvePainter(points: curvePoints),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // 2. KPI Metrics Grid
                Row(
                  children: [
                    Expanded(
                      child: _kpiCard(
                        'نسبة النجاح (WinRate)',
                        '${winRate.toStringAsFixed(1)}%',
                        '$wins ربح / $losses خسارة ($totalClosed مغلقة)',
                        winRate >= 50 ? AppTheme.buyGreen : AppTheme.gold,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _kpiCard(
                        'معامل الربح (Profit Factor)',
                        profitFactor.toStringAsFixed(2),
                        'متوسط الصفقة: ${expectancy >= 0 ? "+" : ""}${usd.format(expectancy)}',
                        profitFactor >= 1.5 ? AppTheme.buyGreen : AppTheme.gold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _kpiCard(
                        'أكبر ربح / أسوأ خسارة',
                        '+${usd.format(bestTrade)}',
                        'الأسوأ: ${usd.format(worstTrade)}',
                        AppTheme.gold,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _kpiCard(
                        'سجل التعلّم الذاتي (AI)',
                        '$aiResolved إشارة مقيمة',
                        aiResolved > 0
                            ? 'دقة الخوارزمية: ${((aiWins / aiResolved) * 100).toStringAsFixed(1)}%'
                            : 'بانتظار إغلاق إشارات جديدة',
                        AppTheme.gold,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // 3. Per-Symbol Breakdown
                _sectionHeader('أداء كل أصل مالي (Asset Breakdown)'),
                if (perSymbol.isEmpty)
                  _emptyHint('لا توجد صفقات مغلقة بعد — ستظهر إحصائيات كل زوج هنا تلقائياً.')
                else
                  ...perSymbol.entries.map((e) {
                    final cnt = e.value['count'] as int;
                    final symWins = e.value['wins'] as int;
                    final pnl = e.value['pnl'] as double;
                    final wr = cnt > 0 ? (symWins / cnt) * 100.0 : 0.0;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF141414),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF262626)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(e.key, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5)),
                              Text('$cnt صفقة | نسبة النجاح ${wr.toStringAsFixed(0)}%', style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11)),
                            ],
                          ),
                          Text(
                            '${pnl >= 0 ? "+" : ""}${usd.format(pnl)}',
                            style: TextStyle(
                              color: pnl >= 0 ? AppTheme.buyGreen : AppTheme.sellRed,
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ],
                      ),
                    );
                  }),

                const SizedBox(height: 16),

                // 4. Session Heatmap
                _sectionHeader('خريطة أداء جلسات التداول (Session Heatmap UTC)'),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF131313),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF262626)),
                  ),
                  child: Column(
                    children: sessionOutcomes.entries.map((entry) {
                      final total = entry.value.length;
                      final w = entry.value.where((x) => x).length;
                      final rate = total > 0 ? (w / total) : 0.0;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(entry.key, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
                                Text(
                                  total == 0
                                      ? 'لا بيانات بعد'
                                      : '$w/$total (${(rate * 100).toStringAsFixed(0)}%)',
                                  style: TextStyle(
                                    color: total == 0
                                        ? AppTheme.textMuted
                                        : (rate >= 0.5 ? AppTheme.buyGreen : AppTheme.sellRed),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                minHeight: 7,
                                value: total == 0 ? 0.05 : rate.clamp(0.05, 1.0),
                                backgroundColor: const Color(0xFF222222),
                                color: total == 0
                                    ? Colors.white12
                                    : (rate >= 0.5 ? AppTheme.buyGreen : AppTheme.sellRed),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),

                const SizedBox(height: 16),

                // 5. Self-Learning Adaptive Weights Inspector
                _sectionHeader('أوزان التعلّم الذاتي المباشرة (Adaptive Weights)'),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF13110A),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.gold.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _symbols.map((s) {
                          final sel = s == _selectedSymbol;
                          return ChoiceChip(
                            label: Text(s, style: TextStyle(color: sel ? Colors.black : Colors.white, fontWeight: FontWeight.w800, fontSize: 11)),
                            selected: sel,
                            selectedColor: AppTheme.gold,
                            backgroundColor: const Color(0xFF1C1C1C),
                            onSelected: (_) {
                              setState(() => _selectedSymbol = s);
                              _reloadWeights();
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        children: _profileTfs.map((tf) {
                          final sel = tf == _selectedProfileTf;
                          return ChoiceChip(
                            label: Text(tf, style: TextStyle(color: sel ? Colors.black : Colors.white70, fontWeight: FontWeight.w700, fontSize: 10.5)),
                            selected: sel,
                            selectedColor: AppTheme.gold,
                            backgroundColor: const Color(0xFF1A1A1A),
                            onSelected: (_) {
                              setState(() => _selectedProfileTf = tf);
                              _reloadWeights();
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'صفقات التقييم لهذا الملف: ${_selectedWeights.totalTrades} (نجاح ${_selectedWeights.wins} | خسارة ${_selectedWeights.losses} | نسبة ${_selectedWeights.winRate.toStringAsFixed(1)}%)',
                        style: const TextStyle(color: AppTheme.gold, fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 10),
                      ..._selectedWeights.asMap().entries.map((w) => _weightRow(w.key, w.value)),
                      if (_selectedWeights.learnedNotes.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        const Text('أحدث الدروس المتعلّمة تلقائياً:', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5)),
                        const SizedBox(height: 4),
                        ..._selectedWeights.learnedNotes.take(4).map(
                              (n) => Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Text('• $n', style: const TextStyle(color: Color(0xFFBBBBBB), fontSize: 11)),
                              ),
                            ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                BrainPortabilityCard(onImported: _loadData),

                const SizedBox(height: 28),
              ],
            ),
    );
  }

  String _sessionBucket(int utcHour) {
    if (utcHour >= 0 && utcHour < 7) return 'آسيا (00-07 UTC)';
    if (utcHour >= 7 && utcHour < 12) return 'لندن (07-12 UTC)';
    if (utcHour >= 12 && utcHour < 17) return 'تداخل لندن/نيويورك (12-17)';
    if (utcHour >= 17 && utcHour < 21) return 'نيويورك (17-21 UTC)';
    return 'هادئة (21-00 UTC)';
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5),
      ),
    );
  }

  Widget _emptyHint(String text) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF141414),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF242424)),
      ),
      child: Text(text, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
    );
  }

  Widget _kpiCard(String title, String value, String sub, Color accent) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF131313),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 10.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(color: accent, fontWeight: FontWeight.w900, fontSize: 15.5, fontFamily: 'monospace'),
          ),
          const SizedBox(height: 4),
          Text(sub, style: const TextStyle(color: Color(0xFF999999), fontSize: 10.5)),
        ],
      ),
    );
  }

  Widget _weightRow(String key, double weight) {
    final labels = {
      'trendMtf': 'توافق الأطر MTF',
      'smcStructure': 'هيكل SMC & Order Blocks',
      'momentum': 'الزخم RSI/MACD',
      'volumeFlow': 'تدفق السيولة VWAP/VPOC',
      'liquiditySweep': 'مصائد السيولة Sweeps',
      'macro': 'الارتباط بالدولار DXY',
    };
    final double ratio = ((weight - 0.3) / 1.9).clamp(0.05, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 145,
            child: Text(labels[key] ?? key, style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                minHeight: 7,
                value: ratio,
                backgroundColor: const Color(0xFF222222),
                color: weight >= 1.2 ? AppTheme.buyGreen : (weight < 0.8 ? AppTheme.sellRed : AppTheme.gold),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 38,
            child: Text(
              '${weight.toStringAsFixed(2)}x',
              textAlign: TextAlign.end,
              style: const TextStyle(color: AppTheme.gold, fontSize: 11, fontFamily: 'monospace', fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _EquityCurvePainter extends CustomPainter {
  final List<double> points;
  const _EquityCurvePainter({required this.points});

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    final double minVal = points.reduce(min);
    final double maxVal = points.reduce(max);
    final double span = max(1.0, maxVal - minVal);
    final double padTop = 10;
    final double padBottom = 10;
    final double drawH = max(10.0, size.height - padTop - padBottom);

    // Grid lines
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1;
    for (int i = 0; i <= 3; i++) {
      final y = padTop + (drawH * (i / 3.0));
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final List<Offset> coords = [];
    if (points.length == 1) {
      final y = padTop + drawH * 0.5;
      coords.add(Offset(0, y));
      coords.add(Offset(size.width, y));
    } else {
      for (int i = 0; i < points.length; i++) {
        final x = (i / (points.length - 1)) * size.width;
        final norm = (points[i] - minVal) / span;
        final y = padTop + drawH * (1.0 - norm);
        coords.add(Offset(x, y));
      }
    }

    final bool isProfitable = points.last >= points.first;
    final Color lineColor = isProfitable ? AppTheme.buyGreen : AppTheme.sellRed;

    final path = Path()..moveTo(coords.first.dx, coords.first.dy);
    for (int i = 1; i < coords.length; i++) {
      path.lineTo(coords[i].dx, coords[i].dy);
    }

    final fillPath = Path.from(path)
      ..lineTo(coords.last.dx, size.height)
      ..lineTo(coords.first.dx, size.height)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lineColor.withValues(alpha: 0.28),
          lineColor.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);

    // Highlight last point
    canvas.drawCircle(
      coords.last,
      4.5,
      Paint()..color = AppTheme.gold,
    );
  }

  @override
  bool shouldRepaint(covariant _EquityCurvePainter oldDelegate) =>
      oldDelegate.points != points;
}
