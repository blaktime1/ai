import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/ai_analysis_result.dart';
import '../../data/services/market_data_service.dart';
import '../../data/services/scalping_engine.dart';

class ScalpScannerScreen extends StatefulWidget {
  const ScalpScannerScreen({super.key});

  @override
  State<ScalpScannerScreen> createState() => _ScalpScannerScreenState();
}

class _ScalpScannerScreenState extends State<ScalpScannerScreen> {
  final MarketDataService _marketService = MarketDataService();
  final ScalpingEngine _scalpingEngine = ScalpingEngine();

  String _selectedTf = '5m';
  bool _isScanning = false;
  final List<AiAnalysisResult> _results = [];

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

  Future<void> _runScalpScan() async {
    setState(() {
      _isScanning = true;
      _results.clear();
    });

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

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat('#,##0.00', 'en_US');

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
                          'جاري فحص VWAP + Squeeze + Liquidity Sweep...',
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
                      return _buildScalpCard(res, currency);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildScalpCard(AiAnalysisResult res, NumberFormat currency) {
    final p = res.primarySignal;
    final scalp = res.scalpDetails;
    final bt = res.backtest;
    final Color statusColor = p.isWait
        ? AppTheme.gold
        : (p.isBuy ? AppTheme.buyGreen : AppTheme.sellRed);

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
                  Text(
                    res.symbol,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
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
              'StochRSI: K=${scalp.stochK.toStringAsFixed(0)} | Squeeze: ${scalp.isSqueezeActive ? "نعم 🔥" : "لا"} | سبريد: ${scalp.spreadPct.toStringAsFixed(3)}% | هدف: ${scalp.expectedRewardPct.toStringAsFixed(2)}%',
              style: const TextStyle(color: Color(0xFFAAAAAA), fontSize: 11),
            ),
          ],
          if (!p.isWait) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A1A),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('دخول: ${currency.format(p.entryFrom)}', style: const TextStyle(color: AppTheme.gold, fontWeight: FontWeight.w800, fontSize: 12, fontFamily: 'monospace')),
                  Text('SL: ${currency.format(p.stopLoss)}', style: const TextStyle(color: AppTheme.sellRed, fontWeight: FontWeight.w800, fontSize: 12, fontFamily: 'monospace')),
                  Text('TP1: ${currency.format(p.takeProfits[0])}', style: const TextStyle(color: AppTheme.buyGreen, fontWeight: FontWeight.w800, fontSize: 12, fontFamily: 'monospace')),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
