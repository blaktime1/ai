import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/execution_models.dart';
import '../../data/services/mt5_execution_service.dart';
import '../providers/execution_provider.dart';
import '../providers/settings_provider.dart';
import 'analytics_screen.dart';
import 'settings_screen.dart';

class AutoTraderScreen extends StatefulWidget {
  const AutoTraderScreen({super.key});

  @override
  State<AutoTraderScreen> createState() => _AutoTraderScreenState();
}

class _AutoTraderScreenState extends State<AutoTraderScreen> {
  final TextEditingController _metaTokenController = TextEditingController();
  final TextEditingController _metaAccountController = TextEditingController();
  final TextEditingController _metaBaseUrlController = TextEditingController();
  final TextEditingController _bridgeUrlController = TextEditingController();
  final TextEditingController _lotController = TextEditingController();
  bool _controllersSeeded = false;
  bool _hideToken = true;

  static const List<String> _symbols = [
    'XAUUSD',
    'BTCUSDT',
    'ETHUSDT',
    'SOLUSDT',
    'EURUSD',
  ];

  static const List<String> _timeframes = ['1m', '3m', '5m', '15m'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<ExecutionProvider>().refreshEnvironmentGuards();
      }
    });
  }

  @override
  void dispose() {
    _metaTokenController.dispose();
    _metaAccountController.dispose();
    _metaBaseUrlController.dispose();
    _bridgeUrlController.dispose();
    _lotController.dispose();
    super.dispose();
  }

  void _syncControllersIfNeeded(BotConfig cfg) {
    if (_controllersSeeded) return;
    _metaTokenController.text = cfg.metaApiToken;
    _metaAccountController.text = cfg.metaApiAccountId;
    _metaBaseUrlController.text = cfg.metaApiBaseUrl;
    _bridgeUrlController.text = cfg.bridgeWebhookUrl;
    _lotController.text = cfg.lotSize.toStringAsFixed(2);
    _controllersSeeded = true;
  }

  String _formatPrice(double value) {
    if (value == 0) return '0.00';
    if (value.abs() < 10) return value.toStringAsFixed(4);
    return value.toStringAsFixed(2);
  }

  Future<void> _saveConnectionFields(ExecutionProvider exec) async {
    final parsedLot = double.tryParse(_lotController.text.trim()) ?? exec.config.lotSize;
    final clampedLot = parsedLot.clamp(0.01, 50.0).toDouble();
    await exec.updateConfig(
      exec.config.copyWith(
        lotSize: clampedLot,
        metaApiToken: _metaTokenController.text.trim(),
        metaApiAccountId: _metaAccountController.text.trim(),
        metaApiBaseUrl: _metaBaseUrlController.text.trim().isEmpty
            ? 'https://mt-client-api-v1.london.agiliumtrade.ai'
            : _metaBaseUrlController.text.trim(),
        bridgeWebhookUrl: _bridgeUrlController.text.trim(),
      ),
    );
    await exec.refreshAccountSnapshot();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('✅ تم حفظ إعدادات الربط والتحقق من الاتصال'),
        backgroundColor: Color(0xFF1A1A1A),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final exec = context.watch<ExecutionProvider>();
    final settings = context.watch<SettingsProvider>();
    final cfg = exec.config;
    final acc = exec.accountSnapshot;
    _syncControllersIfNeeded(cfg);

    final usdFormat = NumberFormat.currency(symbol: '\$', decimalDigits: 2);

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('مركز التداول التلقائي وربط MT5'),
        actions: [
          IconButton(
            tooltip: 'لوحة التحليلات والأداء',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AnalyticsScreen()),
            ),
            icon: const Icon(Icons.insights_rounded, color: AppTheme.gold),
          ),
          IconButton(
            tooltip: 'إعدادات تليجرام والمفاتيح',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
            icon: const Icon(Icons.send_rounded, color: Colors.white70, size: 20),
          ),
          IconButton(
            tooltip: 'تحديث الرصيد والأخبار',
            onPressed: () async {
              await exec.refreshAccountSnapshot();
              await exec.refreshEnvironmentGuards();
            },
            icon: const Icon(Icons.refresh_rounded, color: AppTheme.gold),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1. Local Execution Responsibility Disclaimer Banner
          _buildDisclaimerCard(exec, cfg),
          const SizedBox(height: 12),

          // 1b. Live Session & Economic News Shield Banner
          _buildSessionNewsShieldCard(exec, cfg),
          const SizedBox(height: 14),

          // 2. Execution Mode Selector
          _buildModeSelector(exec, cfg),
          const SizedBox(height: 14),

          // 3. Account Snapshot + Controls
          _buildAccountSnapshotCard(exec, cfg, acc, usdFormat, settings.openAiApiKey),
          const SizedBox(height: 14),

          // 4. Bot Risk & Pair Configuration
          _buildRiskConfigCard(exec, cfg),
          const SizedBox(height: 14),

          // 5. Mode-specific credentials (MetaApi / MQ5 Bridge)
          if (cfg.mode == ExecutionMode.metaApi) ...[
            _buildMetaApiCard(exec, cfg),
            const SizedBox(height: 14),
          ] else if (cfg.mode == ExecutionMode.mq5Bridge) ...[
            _buildMq5BridgeCard(exec),
            const SizedBox(height: 14),
          ],

          // 6. Active & Pending Positions
          _buildPositionsSection(exec, usdFormat),
          const SizedBox(height: 14),

          // 7. History Positions
          _buildHistorySection(exec, usdFormat),
          const SizedBox(height: 14),

          // 8. Execution Audit Log
          _buildAuditLogSection(exec),
          const SizedBox(height: 28),
        ],
      ),
    );
  }

  Widget _buildDisclaimerCard(ExecutionProvider exec, BotConfig cfg) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cfg.acceptedLocalResponsibility
            ? const Color(0xFF101812)
            : const Color(0xFF1D1408),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: cfg.acceptedLocalResponsibility
              ? AppTheme.buyGreen.withValues(alpha: 0.45)
              : AppTheme.gold.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                cfg.acceptedLocalResponsibility
                    ? Icons.verified_user_rounded
                    : Icons.warning_amber_rounded,
                color: cfg.acceptedLocalResponsibility ? AppTheme.buyGreen : AppTheme.gold,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'تنويه التشغيل المحلي بدون VPS (Local Execution)',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'يعمل الروبوت محلياً على جهازك فقط. يجب بقاء التطبيق مفتوحاً والإنترنت متصلاً أثناء التشغيل التلقائي. الصفقات المفتوحة محمية بوقف خسارة (SL) وحد أقصى للخسارة اليومية (Daily Max Loss) وزر طوارئ فوري (Kill Switch)، ويتحمل المستخدم كامل مسؤولية تشغيله.',
            style: TextStyle(color: Color(0xFFD0D0D0), fontSize: 12, height: 1.5),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            activeThumbColor: AppTheme.gold,
            title: const Text(
              'أوافق على شروط التشغيل المحلي وتحمل المسؤولية',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5),
            ),
            value: cfg.acceptedLocalResponsibility,
            onChanged: (val) async {
              await exec.updateConfig(
                cfg.copyWith(
                  acceptedLocalResponsibility: val,
                  isAutoEnabled: val ? cfg.isAutoEnabled : false,
                ),
              );
              if (!val && cfg.isAutoEnabled) {
                await exec.toggleAutoBot(false);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSessionNewsShieldCard(ExecutionProvider exec, BotConfig cfg) {
    final sess = exec.currentSessionStatus;
    final news = exec.newsShieldStatus;
    final bool blocked = !sess.isAllowed || news.isBlocked;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: blocked ? const Color(0xFF1F0F0F) : const Color(0xFF111310),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: blocked
              ? AppTheme.sellRed.withValues(alpha: 0.6)
              : AppTheme.gold.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                blocked ? Icons.shield_rounded : Icons.public_rounded,
                color: blocked ? AppTheme.sellRed : AppTheme.gold,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '🕒 ${sess.sessionName} (${sess.utcHour.toString().padLeft(2, '0')}:00 UTC)',
                  style: TextStyle(
                    color: sess.isAllowed ? AppTheme.buyGreen : AppTheme.sellRed,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
              InkWell(
                onTap: () => exec.refreshEnvironmentGuards(),
                child: const Text(
                  'فحص الأخبار ↻',
                  style: TextStyle(color: AppTheme.gold, fontSize: 11, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            news.statusMessage,
            style: TextStyle(
              color: news.isBlocked ? AppTheme.sellRed : const Color(0xFFCCCCCC),
              fontSize: 11.5,
              fontWeight: news.isBlocked ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModeSelector(ExecutionProvider exec, BotConfig cfg) {
    Widget chip(ExecutionMode mode, String label, String sub, IconData icon) {
      final selected = cfg.mode == mode;
      return Expanded(
        child: GestureDetector(
          onTap: () => exec.updateConfig(cfg.copyWith(mode: mode)).then((_) => exec.refreshAccountSnapshot()),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? AppTheme.gold.withValues(alpha: 0.16) : AppTheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? AppTheme.gold : Colors.white12,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Column(
              children: [
                Icon(icon, color: selected ? AppTheme.gold : AppTheme.textSecondary, size: 20),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: selected ? AppTheme.gold : Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 11.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sub,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 10),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        chip(ExecutionMode.paper, 'Paper MT5', 'محاكاة محلية', Icons.science_rounded),
        const SizedBox(width: 8),
        chip(ExecutionMode.metaApi, 'MetaApi MT5', 'ربط مباشر', Icons.cloud_sync_rounded),
        const SizedBox(width: 8),
        chip(ExecutionMode.mq5Bridge, 'Bridge .mq5', 'ميتاتريدر ديسكتوب', Icons.terminal_rounded),
      ],
    );
  }

  Widget _buildAccountSnapshotCard(
    ExecutionProvider exec,
    BotConfig cfg,
    AccountSnapshot acc,
    NumberFormat usdFormat,
    String apiKey,
  ) {
    final pnlColor = acc.dailyPnl >= 0 ? AppTheme.buyGreen : AppTheme.sellRed;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.goldBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: acc.isConnected ? AppTheme.buyGreen : AppTheme.sellRed,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  acc.statusMessage,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5),
                ),
              ),
              if (cfg.mode == ExecutionMode.paper)
                TextButton(
                  onPressed: () async {
                    await exec.resetPaperAccount();
                  },
                  child: const Text('تصفير \$10k', style: TextStyle(color: AppTheme.gold, fontSize: 11.5)),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _statBox('الرصيد (Balance)', usdFormat.format(acc.balance), Colors.white),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _statBox('السيولة (Equity)', usdFormat.format(acc.equity), AppTheme.gold),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _statBox(
                  'ربح/خسارة اليوم',
                  '${acc.dailyPnl >= 0 ? '+' : ''}${usdFormat.format(acc.dailyPnl)}',
                  pnlColor,
                ),
              ),
            ],
          ),
          if (exec.liveTick != null && exec.liveTick!.lastPrice > 0) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFF0E1B12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.buyGreen.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '🟢 بث Binance WS حي (${exec.liveTick!.symbol}): ${_formatPrice(exec.liveTick!.lastPrice)}',
                    style: const TextStyle(
                      color: AppTheme.buyGreen,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'monospace',
                    ),
                  ),
                  Text(
                    'CVD ${(exec.liveTick!.cvdImbalance * 100).toStringAsFixed(0)}%',
                    style: TextStyle(
                      color: exec.liveTick!.cvdImbalance >= 0 ? AppTheme.buyGreen : AppTheme.sellRed,
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    if (!cfg.isAutoEnabled && !cfg.acceptedLocalResponsibility) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('⚠️ يرجى تفعيل الموافقة على شروط التشغيل المحلي أولاً'),
                          backgroundColor: Colors.redAccent,
                        ),
                      );
                      return;
                    }
                    await exec.toggleAutoBot(!cfg.isAutoEnabled);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: cfg.isAutoEnabled ? AppTheme.warning : AppTheme.buyGreen,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: Icon(cfg.isAutoEnabled ? Icons.pause_circle_filled_rounded : Icons.play_arrow_rounded),
                  label: Text(
                    cfg.isAutoEnabled ? 'إيقاف الروبوت التلقائي' : 'تشغيل الروبوت التلقائي',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  onPressed: () => exec.killSwitchAll(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.sellRed,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.dangerous_rounded, size: 18),
                  label: const Text('Kill Switch', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: exec.isBusy ? null : () => exec.runCycleNow(apiKey: apiKey),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppTheme.goldBorder),
                foregroundColor: AppTheme.gold,
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: exec.isBusy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.gold),
                    )
                  : const Icon(Icons.bolt_rounded, size: 18),
              label: Text(
                exec.isBusy ? 'جاري فحص السوق وتحديث الصفقات...' : 'مسح وتنفيذ دورة الآن ⚡',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statBox(String label, String value, Color valColor) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 10.5)),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: valColor,
              fontWeight: FontWeight.w900,
              fontSize: 13,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRiskConfigCard(ExecutionProvider exec, BotConfig cfg) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.tune_rounded, color: AppTheme.gold, size: 18),
              SizedBox(width: 8),
              Text('إعدادات الاستراتيجية وإدارة المخاطر', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _symbols.contains(cfg.symbol) ? cfg.symbol : _symbols.first,
                  dropdownColor: AppTheme.surfaceLight,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                  decoration: _inputDecoration('الزوج المستهدف'),
                  items: _symbols
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) exec.updateConfig(cfg.copyWith(symbol: val));
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _timeframes.contains(cfg.timeframe) ? cfg.timeframe : '5m',
                  dropdownColor: AppTheme.surfaceLight,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                  decoration: _inputDecoration('الإطار الزمني'),
                  items: _timeframes
                      .map((tf) => DropdownMenuItem(value: tf, child: Text(tf)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) exec.updateConfig(cfg.copyWith(timeframe: val));
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _lotController,
                  enabled: !cfg.useDynamicRiskSizing,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: TextStyle(
                    color: cfg.useDynamicRiskSizing ? AppTheme.textMuted : Colors.white,
                    fontFamily: 'monospace',
                  ),
                  decoration: _inputDecoration(
                    cfg.useDynamicRiskSizing ? 'اللوت (تلقائي حسب المخاطرة %)' : 'حجم اللوت (Lot)',
                  ),
                  onSubmitted: (_) => _saveConnectionFields(exec),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: cfg.maxOpenPositions.clamp(1, 5),
                  dropdownColor: AppTheme.surfaceLight,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                  decoration: _inputDecoration('أقصى صفقات مفتوحة'),
                  items: [1, 2, 3, 4, 5]
                      .map((n) => DropdownMenuItem(value: n, child: Text('$n صفقات')))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) exec.updateConfig(cfg.copyWith(maxOpenPositions: val));
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('حد أقصى للخسارة اليومية (Auto-Stop):', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
              Text(
                '${cfg.maxDailyLossPercent.toStringAsFixed(1)}%',
                style: const TextStyle(color: AppTheme.sellRed, fontWeight: FontWeight.w900, fontFamily: 'monospace'),
              ),
            ],
          ),
          Slider(
            value: cfg.maxDailyLossPercent.clamp(1.0, 10.0),
            min: 1.0,
            max: 10.0,
            divisions: 18,
            activeColor: AppTheme.gold,
            inactiveColor: Colors.white12,
            onChanged: (val) => exec.updateConfig(cfg.copyWith(maxDailyLossPercent: val)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            activeThumbColor: AppTheme.gold,
            title: const Text('حجم اللوت الذكي تلقائياً حسب % المخاطرة (Auto-Lot)', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
            subtitle: const Text('يحسب حجم العقد تلقائياً بناءً على مسافة وقف الخسارة ورصيدك', style: TextStyle(color: AppTheme.textSecondary, fontSize: 10.5)),
            value: cfg.useDynamicRiskSizing,
            onChanged: (val) => exec.updateConfig(cfg.copyWith(useDynamicRiskSizing: val)),
          ),
          if (cfg.useDynamicRiskSizing) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('نسبة المخاطرة لكل صفقة:', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                Text(
                  '${cfg.riskPerTradePercent.toStringAsFixed(1)}% (تلقائي)',
                  style: const TextStyle(color: AppTheme.gold, fontWeight: FontWeight.w900, fontFamily: 'monospace'),
                ),
              ],
            ),
            Slider(
              value: cfg.riskPerTradePercent.clamp(0.2, 5.0),
              min: 0.2,
              max: 5.0,
              divisions: 24,
              activeColor: AppTheme.gold,
              inactiveColor: Colors.white12,
              onChanged: (val) => exec.updateConfig(
                cfg.copyWith(riskPerTradePercent: double.parse(val.toStringAsFixed(1))),
              ),
            ),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            activeThumbColor: AppTheme.gold,
            title: const Text('فلتر جلسات السيولة القوية (Killzones)', style: TextStyle(color: Colors.white, fontSize: 12)),
            value: cfg.enableSessionFilter,
            onChanged: (val) => exec.updateConfig(cfg.copyWith(enableSessionFilter: val)),
          ),
          if (cfg.enableSessionFilter) ...[
            DropdownButtonFormField<String>(
              initialValue: ['ALL', 'LONDON_NY', 'NY_OVERLAP'].contains(cfg.sessionMode)
                  ? cfg.sessionMode
                  : 'LONDON_NY',
              dropdownColor: AppTheme.surfaceLight,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
              decoration: _inputDecoration('نطاق ساعات التداول'),
              items: const [
                DropdownMenuItem(value: 'LONDON_NY', child: Text('لندن + نيويورك (07:00 - 21:00 UTC) 🔥')),
                DropdownMenuItem(value: 'NY_OVERLAP', child: Text('ذروة تداخل لندن/نيويورك فقط (12:00 - 17:00 UTC) ⚡')),
                DropdownMenuItem(value: 'ALL', child: Text('كل الساعات (24/7)')),
              ],
              onChanged: (val) {
                if (val != null) exec.updateConfig(cfg.copyWith(sessionMode: val));
              },
            ),
            const SizedBox(height: 8),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            activeThumbColor: AppTheme.gold,
            title: const Text('درع الأخبار الاقتصادية القوية (±30 دقيقة)', style: TextStyle(color: Colors.white, fontSize: 12)),
            value: cfg.enableNewsShield,
            onChanged: (val) async {
              await exec.updateConfig(cfg.copyWith(enableNewsShield: val));
              await exec.refreshEnvironmentGuards();
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            activeThumbColor: AppTheme.gold,
            title: const Text('وضع القناص فقط (Sniper A+ Only 🔥)', style: TextStyle(color: AppTheme.gold, fontSize: 12, fontWeight: FontWeight.w800)),
            subtitle: const Text('لا يفتح صفقة إلا عند توافق 3+ استراتيجيات من أصل 6 مع سيولة RVOL', style: TextStyle(color: AppTheme.textSecondary, fontSize: 10.5)),
            value: cfg.sniperOnlyMode,
            onChanged: (val) => exec.updateConfig(cfg.copyWith(sniperOnlyMode: val)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            activeThumbColor: AppTheme.gold,
            title: const Text('تأمين تلقائي عند TP1 (إغلاق 50% + نقل SL للدخول)', style: TextStyle(color: Colors.white, fontSize: 12)),
            value: cfg.moveToBreakevenAtTp1,
            onChanged: (val) => exec.updateConfig(cfg.copyWith(moveToBreakevenAtTp1: val)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            activeThumbColor: AppTheme.gold,
            title: const Text('إلغاء الأوامر المعلقة المعاكسة تلقائياً', style: TextStyle(color: Colors.white, fontSize: 12)),
            value: cfg.cancelOppositePending,
            onChanged: (val) => exec.updateConfig(cfg.copyWith(cancelOppositePending: val)),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: ElevatedButton.icon(
              onPressed: () => _saveConnectionFields(exec),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.gold,
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.save_rounded, size: 17),
              label: const Text('حفظ اللوت والإعدادات', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetaApiCard(ExecutionProvider exec, BotConfig cfg) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.goldBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.cloud_done_rounded, color: AppTheme.gold, size: 18),
              SizedBox(width: 8),
              Text('ربط MetaApi (MT5 مباشر من الجوال والويب)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5)),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'أدخل MetaApi Token و Account ID لفتح وإدارة الصفقات مباشرة على حساب MT5 الحقيقي أو التجريبي بدون الحاجة لـ VPS.',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 11.5, height: 1.45),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _metaTokenController,
            obscureText: _hideToken,
            style: const TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'monospace'),
            decoration: _inputDecoration('MetaApi Auth Token').copyWith(
              suffixIcon: IconButton(
                icon: Icon(_hideToken ? Icons.visibility : Icons.visibility_off, color: AppTheme.textSecondary, size: 18),
                onPressed: () => setState(() => _hideToken = !_hideToken),
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _metaAccountController,
            style: const TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'monospace'),
            decoration: _inputDecoration('MetaApi Account ID'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _metaBaseUrlController,
            style: const TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'monospace'),
            decoration: _inputDecoration('MetaApi Region URL (مثال London / New York)'),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              ActionChip(
                label: const Text('London', style: TextStyle(fontSize: 11)),
                backgroundColor: AppTheme.surfaceLight,
                labelStyle: const TextStyle(color: AppTheme.gold),
                onPressed: () => _metaBaseUrlController.text = 'https://mt-client-api-v1.london.agiliumtrade.ai',
              ),
              ActionChip(
                label: const Text('New York', style: TextStyle(fontSize: 11)),
                backgroundColor: AppTheme.surfaceLight,
                labelStyle: const TextStyle(color: AppTheme.gold),
                onPressed: () => _metaBaseUrlController.text = 'https://mt-client-api-v1.new-york.agiliumtrade.ai',
              ),
              ActionChip(
                label: const Text('Singapore', style: TextStyle(fontSize: 11)),
                backgroundColor: AppTheme.surfaceLight,
                labelStyle: const TextStyle(color: AppTheme.gold),
                onPressed: () => _metaBaseUrlController.text = 'https://mt-client-api-v1.singapore.agiliumtrade.ai',
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _saveConnectionFields(exec),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.gold,
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.link_rounded, size: 18),
              label: const Text('حفظ وفحص اتصال MetaApi', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMq5BridgeCard(ExecutionProvider exec) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.goldBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.terminal_rounded, color: AppTheme.gold, size: 18),
              SizedBox(width: 8),
              Text('جسر MQL5 المجاني (AI_Tradex_Bridge.mq5)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5)),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'أدخل رابط الجسر المحلي (Webhook / Local Relay) ثم انسخ كود الميتاتريدر وضعه في مجلد MQL5/Experts داخل MT5 Desktop وأضف الرابط في Allow WebRequest.',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 11.5, height: 1.45),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _bridgeUrlController,
            style: const TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'monospace'),
            decoration: _inputDecoration('Bridge Endpoint URL (مثال: http://127.0.0.1:8787)'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _saveConnectionFields(exec),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.gold,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.save_rounded, size: 17),
                  label: const Text('حفظ رابط الجسر', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(const ClipboardData(text: Mt5ExecutionService.mql5BridgeCode));
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('📋 تم نسخ كود AI_Tradex_Bridge.mq5 للحافظة'),
                        backgroundColor: Color(0xFF1A1A1A),
                      ),
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppTheme.goldBorder),
                    foregroundColor: AppTheme.gold,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  label: const Text('نسخ كود .mq5', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPositionsSection(ExecutionProvider exec, NumberFormat usdFormat) {
    final active = exec.activePositions;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'الصفقات والأوامر النشطة (${active.length})',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14),
          ),
          const SizedBox(height: 10),
          if (active.isEmpty)
            const Text(
              'لا توجد صفقات مفتوحة أو أوامر معلقة حالياً.',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
            )
          else
            for (final pos in active) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceLight,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: pos.isBuy ? AppTheme.buyGreen.withValues(alpha: 0.4) : AppTheme.sellRed.withValues(alpha: 0.4),
                  ),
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
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: pos.isBuy ? AppTheme.buyGreen : AppTheme.sellRed,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${pos.direction} ${pos.symbol}',
                                style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 11),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              pos.isPending ? 'أمر معلق (${pos.orderType})' : '${pos.lotSize.toStringAsFixed(2)} Lot',
                              style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                            ),
                          ],
                        ),
                        Text(
                          pos.isPending
                              ? 'Pending'
                              : '${pos.unrealizedPnl >= 0 ? '+' : ''}${usdFormat.format(pos.unrealizedPnl)}',
                          style: TextStyle(
                            color: pos.isPending
                                ? AppTheme.gold
                                : (pos.unrealizedPnl >= 0 ? AppTheme.buyGreen : AppTheme.sellRed),
                            fontWeight: FontWeight.w900,
                            fontFamily: 'monospace',
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'الدخول: ${_formatPrice(pos.entryPrice)} | الحالي: ${_formatPrice(pos.currentPrice)} | SL: ${_formatPrice(pos.stopLoss)}',
                      style: const TextStyle(color: Color(0xFFCCCCCC), fontSize: 11, fontFamily: 'monospace'),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'TP1: ${_formatPrice(pos.takeProfit1)} | TP2: ${_formatPrice(pos.takeProfit2)}${pos.movedToBreakeven ? ' • 🛡️ Breakeven' : ''}',
                      style: const TextStyle(color: AppTheme.gold, fontSize: 11, fontFamily: 'monospace'),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => exec.closeOrCancelPosition(pos.id),
                        icon: const Icon(Icons.close_rounded, size: 16, color: AppTheme.sellRed),
                        label: Text(
                          pos.isPending ? 'إلغاء الأمر المعلق' : 'إغلاق الصفقة الآن',
                          style: const TextStyle(color: AppTheme.sellRed, fontWeight: FontWeight.w800, fontSize: 11.5),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }

  Widget _buildHistorySection(ExecutionProvider exec, NumberFormat usdFormat) {
    final history = exec.closedPositions.take(8).toList();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'سجل الصفقات المنتهية (${exec.closedPositions.length})',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14),
          ),
          const SizedBox(height: 10),
          if (history.isEmpty)
            const Text('لا يوجد سجل صفقات مغلقة بعد.', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12))
          else
            for (final pos in history)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '${pos.symbol} ${pos.direction} • ${pos.closeReason.isEmpty ? pos.status : pos.closeReason}',
                        style: const TextStyle(color: Color(0xFFD0D0D0), fontSize: 12),
                      ),
                    ),
                    Text(
                      '${pos.realizedPnl >= 0 ? '+' : ''}${usdFormat.format(pos.realizedPnl)}',
                      style: TextStyle(
                        color: pos.realizedPnl >= 0 ? AppTheme.buyGreen : AppTheme.sellRed,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildAuditLogSection(ExecutionProvider exec) {
    final logs = exec.logs.take(15).toList();
    final timeFormat = DateFormat('HH:mm:ss');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.receipt_long_rounded, color: AppTheme.gold, size: 18),
              SizedBox(width: 8),
              Text('سجل العمليات اللحظي (Execution Audit Log)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5)),
            ],
          ),
          const SizedBox(height: 10),
          if (logs.isEmpty)
            const Text('لا توجد أحداث مسجلة بعد.', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12))
          else
            for (final entry in logs)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '[${timeFormat.format(DateTime.fromMillisecondsSinceEpoch(entry.timestampMs))}] ${entry.type}: ${entry.message}',
                  style: TextStyle(
                    color: entry.type == 'ERROR' || entry.type == 'KILL'
                        ? AppTheme.sellRed
                        : (entry.type == 'TRADE' ? AppTheme.buyGreen : const Color(0xFFBBBBBB)),
                    fontSize: 11.5,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
      filled: true,
      fillColor: AppTheme.surfaceLight,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.white12),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppTheme.gold),
      ),
    );
  }
}
