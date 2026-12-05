import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/trade_signal.dart';
import '../providers/signals_provider.dart';
import '../providers/settings_provider.dart';

class SignalsScreen extends StatefulWidget {
  const SignalsScreen({super.key});

  @override
  State<SignalsScreen> createState() => _SignalsScreenState();
}

class _SignalsScreenState extends State<SignalsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final signals = context.read<SignalsProvider>();
      final settings = context.read<SettingsProvider>();
      if (signals.signals.isEmpty) {
        signals.generateSignals(settings.openAiApiKey);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final signalsProv = context.watch<SignalsProvider>();
    final settings = context.watch<SettingsProvider>();
    final timeFormat = DateFormat('hh:mm a', 'en_US');

    return Scaffold(
      appBar: AppBar(
        title: const Text('إشارات التداول الآلية (AI Signals)'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => signalsProv.generateSignals(settings.openAiApiKey),
            tooltip: 'تحديث الإشارات',
          ),
        ],
      ),
      body: Column(
        children: [
          // Timeframe Filter Bar (with 1m / 5m Scalping)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: AppTheme.surface,
            child: Row(
              children: [
                const Text('الإطار:', style: TextStyle(color: AppTheme.textSecondary, fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(width: 10),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final tf in ['1m', '5m', '15m', '1h', '4h', '1d']) ...[
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: InkWell(
                              onTap: () => signalsProv.setInterval(tf, settings.openAiApiKey),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: signalsProv.selectedInterval == tf ? AppTheme.primary : AppTheme.surfaceLight,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  tf == '1m' || tf == '5m' ? '⚡ $tf' : tf,
                                  style: TextStyle(
                                    color: signalsProv.selectedInterval == tf ? Colors.black : AppTheme.textPrimary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Signals List
          Expanded(
            child: signalsProv.isLoading
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircularProgressIndicator(color: AppTheme.primary),
                        SizedBox(height: 16),
                        Text('جاري فحص الشموع وحساب الصفقات بالذكاء الاصطناعي...', style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
                      ],
                    ),
                  )
                : signalsProv.signals.isEmpty
                    ? Center(
                        child: ElevatedButton.icon(
                          onPressed: () => signalsProv.generateSignals(settings.openAiApiKey),
                          icon: const Icon(Icons.bolt_rounded, color: Colors.black),
                          label: const Text('توليد الإشارات الآن', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w700)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primary,
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: signalsProv.signals.length,
                        itemBuilder: (context, index) {
                          final signal = signalsProv.signals[index];
                          return _buildSignalCard(signal, timeFormat);
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignalCard(TradeSignal signal, DateFormat timeFormat) {
    final isBuy = signal.isBuy;
    final isWait = signal.isWait;
    final Color badgeColor = isWait
        ? AppTheme.gold
        : (isBuy ? AppTheme.buyGreen : AppTheme.danger);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: badgeColor.withValues(alpha: 0.35),
          width: 1.2,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Header: Symbol, Direction, Risk, Time
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: badgeColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        isWait ? 'WAIT' : signal.direction,
                        style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 13),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      signal.symbol,
                      style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceLight,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    signal.backtestWinRate != null
                        ? 'اختبار تاريخي: ${signal.backtestWinRate!.toStringAsFixed(0)}%'
                        : 'مخاطرة: ${signal.riskLevel}',
                    style: const TextStyle(color: AppTheme.warning, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),

            if (signal.reasonNote != null && signal.reasonNote!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  signal.reasonNote!,
                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11.5, height: 1.35),
                ),
              ),
            ],

            const SizedBox(height: 12),

            // Grid of Trade Numbers
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.surfaceLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildMetric(isWait ? 'الحالة' : 'سعر الدخول (Entry)', signal.entry, AppTheme.textPrimary),
                      _buildMetric(isWait ? 'الدعم الحرج' : 'وقف الخسارة (SL)', signal.stopLoss, AppTheme.danger),
                    ],
                  ),
                  const Divider(color: AppTheme.border, height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildMetric(isWait ? 'مقاومة 1' : 'الهدف الأول (TP1)', signal.takeProfit1, AppTheme.buyGreen),
                      _buildMetric(isWait ? 'مقاومة 2' : 'الهدف الثاني (TP2)', signal.takeProfit2, AppTheme.buyGreen),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),

            // Footer Timestamp
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'محرك كمي متكيف (240 شمعة + تعلّم ذاتي)',
                  style: TextStyle(color: AppTheme.textMuted, fontSize: 11),
                ),
                Text(
                  timeFormat.format(signal.timestamp),
                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetric(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11)),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 14, fontFamily: 'monospace'),
        ),
      ],
    );
  }
}
