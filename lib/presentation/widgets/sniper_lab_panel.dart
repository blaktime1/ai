import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/ai_analysis_result.dart';
import '../../data/models/learning_models.dart';
import '../../data/services/binance_socket_service.dart';
import '../../data/services/market_data_service.dart';
import '../../data/services/scalping_engine.dart';
import '../../data/services/sniper_journal_service.dart';
import '../../data/services/telegram_service.dart';
import '../providers/execution_provider.dart';
import '../screens/auto_trader_screen.dart';

class SniperLabPanel extends StatefulWidget {
  final String initialSymbol;
  final ValueChanged<String>? onSymbolChanged;

  const SniperLabPanel({
    super.key,
    required this.initialSymbol,
    this.onSymbolChanged,
  });

  @override
  State<SniperLabPanel> createState() => _SniperLabPanelState();
}

class _SniperLabPanelState extends State<SniperLabPanel> {
  final MarketDataService _marketService = MarketDataService();
  final ScalpingEngine _scalpingEngine = ScalpingEngine();
  final SniperJournalService _journalService = SniperJournalService();
  final TelegramService _telegramService = TelegramService();
  final BinanceSocketService _socketService = BinanceSocketService();
  StreamSubscription<LiveTickSnapshot>? _socketSub;
  LiveTickSnapshot? _liveTick;
  int _lastTickUiMs = 0;

  static const List<String> _pairs = [
    'XAUUSD',
    'BTCUSDT',
    'ETHUSDT',
    'SOLUSDT',
    'EURUSD',
  ];
  static const List<String> _tfs = ['1m', '3m', '5m', '15m'];

  late String _symbol;
  String _timeframe = '5m';
  bool _strictAPlusOnly = false;
  bool _isScanning = false;
  AiAnalysisResult? _result;
  List<SniperSignalRecord> _records = [];
  Map<String, dynamic> _stats = const {
    'total': 0,
    'open': 0,
    'wins': 0,
    'losses': 0,
    'winRate': 0.0,
    'aPlusCount': 0,
  };

  @override
  void initState() {
    super.initState();
    _symbol = _pairs.contains(widget.initialSymbol) ? widget.initialSymbol : 'XAUUSD';
    _loadJournal();
    _syncLiveSocket();
  }

  @override
  void dispose() {
    _socketSub?.cancel();
    _socketService.dispose();
    super.dispose();
  }

  Future<void> _syncLiveSocket() async {
    await _socketSub?.cancel();
    _socketSub = null;
    if (!BinanceSocketService.supportsLiveSocket(_symbol)) {
      await _socketService.disconnect();
      if (mounted) setState(() => _liveTick = null);
      return;
    }

    _socketSub = _socketService.stream.listen((tick) {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (!mounted) return;
      if (nowMs - _lastTickUiMs >= 650 || _liveTick == null) {
        _lastTickUiMs = nowMs;
        setState(() => _liveTick = tick);
      } else {
        _liveTick = tick;
      }
    });

    await _socketService.connect(_symbol, interval: _timeframe);
  }

  Future<void> _loadJournal() async {
    final recs = await _journalService.getRecords();
    final st = await _journalService.getStats();
    if (!mounted) return;
    setState(() {
      _records = recs;
      _stats = st;
    });
  }

  String _fmt(double v, String sym) {
    if (v == 0) return '0.00';
    final clean = sym.toUpperCase();
    if (clean.contains('EUR') || clean.contains('GBP') || v.abs() < 10) {
      return v.toStringAsFixed(5);
    }
    return v.toStringAsFixed(2);
  }

  Future<void> _runSingleStudy() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isScanning = true);
    try {
      final bundle = await _marketService.fetchMarketBundle(
        _symbol,
        primaryInterval: _timeframe,
      );
      if (bundle.primaryCandles.isNotEmpty) {
        await _journalService.autoEvaluateOpenRecords(_symbol, bundle.primaryCandles);
      }
      final effectiveCandles = List.of(bundle.primaryCandles);
      final liveCandle = _liveTick?.liveCandle;
      if (_liveTick != null &&
          _liveTick!.symbol == _symbol.toUpperCase() &&
          liveCandle != null &&
          effectiveCandles.isNotEmpty) {
        if (effectiveCandles.last.openTime == liveCandle.openTime) {
          effectiveCandles[effectiveCandles.length - 1] = liveCandle;
        } else if (liveCandle.openTime > effectiveCandles.last.openTime) {
          effectiveCandles.add(liveCandle);
        }
      }
      final effectiveFlow = (_liveTick != null &&
              _liveTick!.symbol == _symbol.toUpperCase())
          ? _liveTick!.toOrderFlowSnapshot(base: bundle.orderFlow)
          : bundle.orderFlow;

      final res = await _scalpingEngine.analyzeSniper(
        symbol: _symbol,
        timeframe: _timeframe,
        candles: effectiveCandles,
        anchor15mCandles: bundle.htf1hCandles,
        anchor1hCandles: bundle.htf4hCandles,
        orderFlow: effectiveFlow,
        dataSourceWarning: bundle.dataSourceWarning,
        strictAPlusOnly: _strictAPlusOnly,
      );
      await _journalService.recordAnalysis(res);
      await _loadJournal();
      if (!mounted) return;
      setState(() {
        _result = res;
        _isScanning = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isScanning = false);
      messenger.showSnackBar(
        SnackBar(content: Text('خطأ في فحص القناص: $e'), backgroundColor: AppTheme.sellRed),
      );
    }
  }

  Future<void> _huntBestPair() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isScanning = true);
    AiAnalysisResult? best;
    int bestRank = -1;

    try {
      for (final sym in _pairs) {
        final bundle = await _marketService.fetchMarketBundle(
          sym,
          primaryInterval: _timeframe,
        );
        if (bundle.primaryCandles.isNotEmpty) {
          await _journalService.autoEvaluateOpenRecords(sym, bundle.primaryCandles);
        }
        final res = await _scalpingEngine.analyzeSniper(
          symbol: sym,
          timeframe: _timeframe,
          candles: bundle.primaryCandles,
          anchor15mCandles: bundle.htf1hCandles,
          anchor1hCandles: bundle.htf4hCandles,
          orderFlow: bundle.orderFlow,
          dataSourceWarning: bundle.dataSourceWarning,
          strictAPlusOnly: _strictAPlusOnly,
        );
        await _journalService.recordAnalysis(res);

        final details = res.scalpDetails;
        final isActive = !res.primarySignal.isWait;
        final rank = (isActive ? 1000 : 0) +
            (details?.sniperGrade == 'A+' ? 400 : (details?.sniperGrade == 'A' ? 200 : 0)) +
            ((details?.confluenceCount ?? 0) * 40) +
            res.primarySignal.favourability;
        if (rank > bestRank) {
          bestRank = rank;
          best = res;
        }
      }

      await _loadJournal();
      if (!mounted) return;
      setState(() {
        if (best != null) {
          _result = best;
          _symbol = best.symbol;
          widget.onSymbolChanged?.call(best.symbol);
        }
        _isScanning = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isScanning = false);
      messenger.showSnackBar(
        SnackBar(content: Text('تعذر مسح الأزواج: $e'), backgroundColor: AppTheme.sellRed),
      );
    }
  }

  Future<void> _sendTelegram(AiAnalysisResult res) async {
    final messenger = ScaffoldMessenger.of(context);
    final p = res.primarySignal;
    final d = res.scalpDetails;
    final tp1 = p.takeProfits.isNotEmpty ? _fmt(p.takeProfits[0], res.symbol) : '-';
    final tp2 = p.takeProfits.length > 1 ? _fmt(p.takeProfits[1], res.symbol) : '-';
    final tp3 = p.takeProfits.length > 2 ? _fmt(p.takeProfits[2], res.symbol) : '-';

    final msg = '🎯 <b>قناص السكالبينج (${d?.sniperGrade ?? "A"} — ${res.symbol} $_timeframe)</b>\n'
        'الاتجاه: <b>${p.direction}</b> | التوافق: <b>${d?.confluenceCount ?? 0}/6</b> | RVOL: <code>${d?.rvol.toStringAsFixed(2) ?? "1.0"}x</code>\n'
        '📍 الدخول: <code>${_fmt(p.entryFrom, res.symbol)}</code>\n'
        '🛑 الوقف الهيكلي SL: <code>${_fmt(p.stopLoss, res.symbol)}</code>\n'
        '🎯 TP1: <code>$tp1</code> | TP2: <code>$tp2</code> | TP3: <code>$tp3</code>\n'
        '📊 النظام: ${d?.marketRegime ?? ""}';

    final ok = await _telegramService.notifyIfEnabled(msg);
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? '📲 تم إرسال تقرير القناص إلى تليجرام بنجاح'
              : '⚠️ فعّل تليجرام وأدخل التوكن في الإعدادات أولاً',
        ),
        backgroundColor: const Color(0xFF1A1A1A),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final res = _result;
    final details = res?.scalpDetails;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      children: [
        // 1. Controls & Strict Sniper Mode Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF13110A),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppTheme.goldBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.gps_fixed_rounded, color: AppTheme.gold, size: 19),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'مختبر القناص A+ — دراسة السوق و6 استراتيجيات',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _pairs.map((sym) {
                    final sel = sym == _symbol;
                    return Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: ChoiceChip(
                        label: Text(
                          sym,
                          style: TextStyle(
                            color: sel ? Colors.black : Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 11.5,
                          ),
                        ),
                        selected: sel,
                        selectedColor: AppTheme.gold,
                        backgroundColor: const Color(0xFF1C1C1C),
                        onSelected: (_) {
                          setState(() => _symbol = sym);
                          widget.onSymbolChanged?.call(sym);
                          _syncLiveSocket();
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final tf in _tfs)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: InkWell(
                        onTap: () {
                          setState(() => _timeframe = tf);
                          _syncLiveSocket();
                        },
                        borderRadius: BorderRadius.circular(9),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: _timeframe == tf ? AppTheme.gold : const Color(0xFF1B1B1B),
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: _timeframe == tf ? AppTheme.gold : Colors.white12,
                            ),
                          ),
                          child: Text(
                            tf,
                            style: TextStyle(
                              color: _timeframe == tf ? Colors.black : Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              _buildLiveWsStrip(),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                activeThumbColor: AppTheme.gold,
                title: const Text(
                  'وضع القناص الصارم (A+ Only — 3+ استراتيجيات + RVOL)',
                  style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'يرفض الصفقات المتوسطة (A/B) ولا يصدر إشارة إلا عند انفجار التوافق الكامل',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 10.5),
                ),
                value: _strictAPlusOnly,
                onChanged: (v) => setState(() => _strictAPlusOnly = v),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _isScanning ? null : _runSingleStudy,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.gold,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: _isScanning
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                            )
                          : const Icon(Icons.radar_rounded, size: 18),
                      label: Text(
                        _isScanning ? 'جاري فحص السوق...' : 'دراسة وقنص $_symbol',
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isScanning ? null : _huntBestPair,
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: AppTheme.gold.withValues(alpha: 0.6)),
                        foregroundColor: AppTheme.gold,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: const Text('صيد الأقوى', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // 2. Sniper Deep Analysis & Market Study Result
        if (res != null && details != null) ...[
          _buildSniperResultCard(res, details),
          const SizedBox(height: 14),
        ] else
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF121212),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white10),
            ),
            child: const Text(
              'اضغط «دراسة وقنص» لفحص 6 استراتيجيات (FVG Sniper + RVOL Surge BOS + مصيدة السيولة بشمعتين + VWAP/EMA + Bollinger Squeeze + StochRSI) وحساب الوقف الهيكلي الدقيق.',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.5),
            ),
          ),

        const SizedBox(height: 14),

        // 3. Dedicated Independent Sniper Journal
        _buildSniperJournalSection(),
      ],
    );
  }

  Widget _buildLiveWsStrip() {
    final tick = _liveTick;
    final supportsWs = BinanceSocketService.supportsLiveSocket(_symbol);
    if (!supportsWs) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1914),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: Colors.white12),
        ),
        child: const Text(
          '📡 تغذية REST/Yahoo لأصل تقليدي (بث WebSocket المباشر مخصص لأزواج Binance)',
          style: TextStyle(color: AppTheme.textSecondary, fontSize: 10.5),
        ),
      );
    }

    final connected = tick != null && tick.isConnected && tick.lastPrice > 0;
    final cvdPct = (tick?.cvdImbalance ?? 0.0) * 100.0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: connected ? const Color(0xFF0E1B12) : const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: connected ? AppTheme.buyGreen.withValues(alpha: 0.45) : Colors.white12,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            connected
                ? '🟢 بث Binance WS: ${_fmt(tick.lastPrice, _symbol)}'
                : '🟡 جاري الاتصال ببث Binance WS ($_symbol)...',
            style: TextStyle(
              color: connected ? AppTheme.buyGreen : AppTheme.gold,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              fontFamily: 'monospace',
            ),
          ),
          if (connected)
            Text(
              'CVD: ${cvdPct >= 0 ? "+" : ""}${cvdPct.toStringAsFixed(0)}% | سبريد: ${tick.spreadPercent.toStringAsFixed(3)}%',
              style: TextStyle(
                color: cvdPct >= 0 ? AppTheme.buyGreen : AppTheme.sellRed,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                fontFamily: 'monospace',
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSniperResultCard(AiAnalysisResult res, ScalpAnalysisDetails d) {
    final p = res.primarySignal;
    final Color accent = p.isWait
        ? AppTheme.gold
        : (p.isBuy ? AppTheme.buyGreen : AppTheme.sellRed);
    final Color gradeColor = d.sniperGrade == 'A+'
        ? AppTheme.buyGreen
        : (d.sniperGrade == 'A' ? AppTheme.gold : AppTheme.textSecondary);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.65), width: 1.4),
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
                      color: accent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      p.isWait ? 'WAIT' : p.direction,
                      style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 12.5),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: gradeColor.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: gradeColor),
                    ),
                    child: Text(
                      'رتبة ${d.sniperGrade}',
                      style: TextStyle(color: gradeColor, fontWeight: FontWeight.w900, fontSize: 11.5),
                    ),
                  ),
                ],
              ),
              Text(
                'توافق ${d.confluenceCount}/6 | ${p.favourability}%',
                style: TextStyle(color: accent, fontWeight: FontWeight.w900, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            p.setupDescription,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5),
          ),
          const SizedBox(height: 8),

          // Market Study Strip
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF18160E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.gold.withValues(alpha: 0.25)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '📚 دراسة السوق اللحظية (Market Study):',
                  style: TextStyle(color: AppTheme.gold, fontWeight: FontWeight.w800, fontSize: 11.5),
                ),
                const SizedBox(height: 4),
                Text(
                  d.marketStudy,
                  style: const TextStyle(color: Color(0xFFD5D5D5), fontSize: 11.5, height: 1.5),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // Entry / Structural SL / TP1-3
          if (p.stopLoss > 0 && p.takeProfits.isNotEmpty) ...[
            Row(
              children: [
                Expanded(child: _metricBox('نطاق الدخول', _fmt(p.entryFrom, res.symbol), AppTheme.gold)),
                const SizedBox(width: 6),
                Expanded(child: _metricBox('الوقف الهيكلي SL', _fmt(p.stopLoss, res.symbol), AppTheme.sellRed)),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(child: _metricBox('TP1 (1:1.45)', _fmt(p.takeProfits[0], res.symbol), AppTheme.buyGreen)),
                const SizedBox(width: 6),
                if (p.takeProfits.length > 1)
                  Expanded(child: _metricBox('TP2 (1:2.35)', _fmt(p.takeProfits[1], res.symbol), AppTheme.buyGreen)),
                if (p.takeProfits.length > 2) ...[
                  const SizedBox(width: 6),
                  Expanded(child: _metricBox('TP3 (1:3.40)', _fmt(p.takeProfits[2], res.symbol), AppTheme.gold)),
                ],
              ],
            ),
            const SizedBox(height: 10),
          ],

          // All 6 Strategies Breakdown
          const Text(
            'تفصيل الاستراتيجيات الست (6-Strategy Confluence):',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
          ),
          const SizedBox(height: 6),
          for (final h in d.strategyHits)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFF171717),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: h.bias == 'BUY'
                      ? AppTheme.buyGreen.withValues(alpha: 0.35)
                      : (h.bias == 'SELL' ? AppTheme.sellRed.withValues(alpha: 0.35) : Colors.white10),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: h.bias == 'BUY'
                          ? AppTheme.buyGreen
                          : (h.bias == 'SELL' ? AppTheme.sellRed : Colors.white24),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      h.bias,
                      style: TextStyle(
                        color: h.bias == 'NEUTRAL' ? Colors.white : Colors.black,
                        fontWeight: FontWeight.w900,
                        fontSize: 10,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(h.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5)),
                        Text(h.description, style: const TextStyle(color: Color(0xFFAAAAAA), fontSize: 10.5)),
                      ],
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 8),
          Row(
            children: [
              if (!p.isWait)
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final nav = Navigator.of(context);
                      final ok = await context.read<ExecutionProvider>().executeSignal(res);
                      if (!mounted) return;
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? '✅ تم تنفيذ صفقة القناص ${p.direction} ${res.symbol} بنجاح'
                                : '⚠️ تعذّر التنفيذ — راجع شروط الأخبار/الحد الأقصى في البوت',
                          ),
                          action: SnackBarAction(
                            label: 'البوت',
                            textColor: AppTheme.gold,
                            onPressed: () => nav.push(
                              MaterialPageRoute(builder: (_) => const AutoTraderScreen()),
                            ),
                          ),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.gold,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.bolt_rounded, size: 17),
                    label: const Text('تنفيذ على MT5 / المحفظة ⚡', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5)),
                  ),
                ),
              if (!p.isWait) const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _sendTelegram(res),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: AppTheme.gold.withValues(alpha: 0.5)),
                    foregroundColor: AppTheme.gold,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.send_rounded, size: 15),
                  label: const Text('تليجرام', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSniperJournalSection() {
    final total = _stats['total'] ?? 0;
    final wins = _stats['wins'] ?? 0;
    final losses = _stats['losses'] ?? 0;
    final openCnt = _stats['open'] ?? 0;
    final winRate = (_stats['winRate'] as double?) ?? 0.0;
    final aPlusCount = _stats['aPlusCount'] ?? 0;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF101010),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.history_edu_rounded, color: AppTheme.gold, size: 18),
                  SizedBox(width: 8),
                  Text('سجل القناص الخاص والمستقل', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
                ],
              ),
              if (total > 0)
                TextButton(
                  onPressed: () async {
                    await _journalService.clearAll();
                    await _loadJournal();
                  },
                  child: const Text('مسح السجل', style: TextStyle(color: AppTheme.sellRed, fontSize: 11)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _metricBox('الإشارات', '$total ($aPlusCount A+)', AppTheme.gold)),
              const SizedBox(width: 6),
              Expanded(child: _metricBox('نجاح القناص', '${winRate.toStringAsFixed(0)}%', winRate >= 50 ? AppTheme.buyGreen : AppTheme.gold)),
              const SizedBox(width: 6),
              Expanded(child: _metricBox('محسومة / نشطة', '$wins✅ $losses❌ / $openCnt⏳', Colors.white)),
            ],
          ),
          const SizedBox(height: 10),
          if (_records.isEmpty)
            const Text(
              'لم تُسجل صفقات قناص بعد — أي صفقة BUY/SELL من هذا المختبر تُحفظ وتُقيّم تلقائياً ضد الشموع اللاحقة.',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 11.5),
            )
          else
            ..._records.take(10).map((r) {
              final timeStr = DateFormat('MM/dd HH:mm').format(
                DateTime.fromMillisecondsSinceEpoch(r.createdAtMs),
              );
              final Color stColor = r.isWin
                  ? AppTheme.buyGreen
                  : (r.isLoss ? AppTheme.sellRed : AppTheme.gold);
              return Container(
                margin: const EdgeInsets.only(bottom: 7),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF171717),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: stColor.withValues(alpha: 0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${r.direction} ${r.symbol} (${r.timeframe}) • رتبة ${r.grade}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                        Text(
                          r.status,
                          style: TextStyle(color: stColor, fontWeight: FontWeight.w900, fontSize: 11),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'دخول: ${_fmt(r.entryPrice, r.symbol)} | SL: ${_fmt(r.stopLoss, r.symbol)} | TP1: ${_fmt(r.tp1, r.symbol)} • RVOL ${r.rvol.toStringAsFixed(2)}x ($timeStr)',
                      style: const TextStyle(color: Color(0xFFAAAAAA), fontSize: 10.5, fontFamily: 'monospace'),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _metricBox(String label, String val, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF171717),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 9.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(
            val,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: accent, fontSize: 11.5, fontWeight: FontWeight.w900, fontFamily: 'monospace'),
          ),
        ],
      ),
    );
  }
}
