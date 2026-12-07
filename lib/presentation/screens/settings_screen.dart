import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../data/services/telegram_service.dart';
import '../providers/execution_provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/brain_portability_card.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _apiKeyController;
  late final TextEditingController _tgTokenController;
  late final TextEditingController _tgChatController;
  final TelegramService _telegramService = TelegramService();
  bool _tgEnabled = false;
  bool _tgCommandsEnabled = true;
  bool _tgInitialized = false;
  bool _tgTesting = false;
  bool _tgSyncing = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsProvider>();
    _apiKeyController = TextEditingController(text: settings.openAiApiKey);
    _tgTokenController = TextEditingController(text: settings.telegramBotToken);
    _tgChatController = TextEditingController(text: settings.telegramChatId);
    _tgEnabled = settings.telegramEnabled;
    _tgCommandsEnabled = settings.telegramCommandsEnabled;
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _tgTokenController.dispose();
    _tgChatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    if (!_tgInitialized &&
        (_tgTokenController.text.isEmpty && settings.telegramBotToken.isNotEmpty)) {
      _tgTokenController.text = settings.telegramBotToken;
      _tgChatController.text = settings.telegramChatId;
      _tgEnabled = settings.telegramEnabled;
      _tgCommandsEnabled = settings.telegramCommandsEnabled;
      _tgInitialized = true;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('الإعدادات والربط الذكي'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // API Key Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.primary.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.vpn_key_rounded, color: AppTheme.primary, size: 20),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'مفتاح OpenAI API (gpt-4o-mini)',
                      style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'يُستخدم لربط محرك تحليل صور الشارت وتوليد إشارات التداول ومساعد المحادثة. (إذا تركته فارغاً سيعمل التطبيق بمحرك النماذج الفنية المدمج).',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.4),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _apiKeyController,
                  obscureText: true,
                  style: const TextStyle(color: AppTheme.textPrimary, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'sk-proj-...',
                    hintStyle: const TextStyle(color: AppTheme.textMuted),
                    filled: true,
                    fillColor: AppTheme.background,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppTheme.border),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ElevatedButton(
                    onPressed: () {
                      settings.setApiKey(_apiKeyController.text);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('تم حفظ مفتاح API بنجاح!'),
                          backgroundColor: AppTheme.primary,
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text('حفظ المفتاح', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Telegram Instant Alerts Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.gold.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.gold.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.send_rounded, color: AppTheme.gold, size: 20),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'تنبيهات تليجرام الفورية (Telegram Bot)',
                        style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                    ),
                    Switch(
                      value: _tgEnabled,
                      activeThumbColor: AppTheme.gold,
                      onChanged: (v) => setState(() => _tgEnabled = v),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'يرسل إشعاراً فورياً إلى حسابك أو قناتك عند فتح أي صفقة، تحقق TP1 ونقل الوقف للدخول، إغلاق TP2/SL، تفعيل Kill Switch، أو إرسال إشارة السكالبينج.',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.4),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _tgTokenController,
                  obscureText: true,
                  style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13.5, fontFamily: 'monospace'),
                  decoration: InputDecoration(
                    labelText: 'Bot Token (من BotFather)',
                    labelStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                    hintText: '123456789:ABCdef...',
                    hintStyle: const TextStyle(color: AppTheme.textMuted),
                    filled: true,
                    fillColor: AppTheme.background,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppTheme.border),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _tgChatController,
                  style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13.5, fontFamily: 'monospace'),
                  decoration: InputDecoration(
                    labelText: 'Chat ID',
                    labelStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                    hintText: 'مثال: 987654321 أو -100...',
                    hintStyle: const TextStyle(color: AppTheme.textMuted),
                    filled: true,
                    fillColor: AppTheme.background,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppTheme.border),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeThumbColor: AppTheme.gold,
                  title: const Text(
                    'تفعيل أوامر التحكم عن بُعد (/start, /status, /scan, /kill)',
                    style: TextStyle(color: AppTheme.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'يستقبل الأوامر من Chat ID المعتمد فقط كل 5 ثوانٍ طالما التطبيق مفتوح',
                    style: TextStyle(color: AppTheme.textSecondary, fontSize: 10.5),
                  ),
                  value: _tgCommandsEnabled,
                  onChanged: (v) => setState(() => _tgCommandsEnabled = v),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final exec = context.read<ExecutionProvider>();
                        await settings.setTelegramConfig(
                          botToken: _tgTokenController.text,
                          chatId: _tgChatController.text,
                          enabled: _tgEnabled,
                          commandsEnabled: _tgCommandsEnabled,
                        );
                        await exec.configureTelegramPolling();
                        if (!mounted) return;
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text('✅ تم حفظ إعدادات وأوامر تليجرام'),
                            backgroundColor: Color(0xFF1A1A1A),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.gold,
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text('حفظ التليجرام', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    OutlinedButton.icon(
                      onPressed: _tgTesting
                          ? null
                          : () async {
                              final messenger = ScaffoldMessenger.of(context);
                              final exec = context.read<ExecutionProvider>();
                              setState(() => _tgTesting = true);
                              await settings.setTelegramConfig(
                                botToken: _tgTokenController.text,
                                chatId: _tgChatController.text,
                                enabled: _tgEnabled,
                                commandsEnabled: _tgCommandsEnabled,
                              );
                              await _telegramService.syncBotCommands(
                                botToken: _tgTokenController.text,
                              );
                              await exec.configureTelegramPolling();
                              final res = await _telegramService.sendMessage(
                                botToken: _tgTokenController.text,
                                chatId: _tgChatController.text,
                                text: TelegramService.buildStartCommandsText(),
                              );
                              if (!mounted) return;
                              setState(() => _tgTesting = false);
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(res['message']?.toString() ?? ''),
                                  backgroundColor: const Color(0xFF1A1A1A),
                                ),
                              );
                            },
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: AppTheme.gold.withValues(alpha: 0.5)),
                        foregroundColor: AppTheme.gold,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: _tgTesting
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.gold),
                            )
                          : const Icon(Icons.bolt_rounded, size: 16),
                      label: const Text('اختبار ومزامنة الأوامر 📲', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    OutlinedButton.icon(
                      onPressed: _tgSyncing
                          ? null
                          : () async {
                              final messenger = ScaffoldMessenger.of(context);
                              final exec = context.read<ExecutionProvider>();
                              setState(() => _tgSyncing = true);
                              await settings.setTelegramConfig(
                                botToken: _tgTokenController.text,
                                chatId: _tgChatController.text,
                                enabled: _tgEnabled,
                                commandsEnabled: _tgCommandsEnabled,
                              );
                              final count = await exec.pollTelegramCommandsNow();
                              if (!mounted) return;
                              setState(() => _tgSyncing = false);
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text('🔄 تم فحص تليجرام — الأوامر المنفذة: $count'),
                                  backgroundColor: const Color(0xFF1A1A1A),
                                ),
                              );
                            },
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.white24),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: _tgSyncing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.sync_rounded, size: 16),
                      label: const Text('فحص الأوامر الآن', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          const BrainPortabilityCard(),

          const SizedBox(height: 16),

          // About Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.border),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'عن هذا التطبيق (Clean Architecture):',
                  style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 14),
                ),
                SizedBox(height: 10),
                Text(
                  '• نسخة فلاتر احترافية مطابقة ومحسنة عن النسخة المفككة بالهندسة العكسية.\n'
                  '• بيانات الأسعار من Binance و Yahoo Finance بدون وسطاء.\n'
                  '• رسوم بيانية تفاعلية من TradingView.\n'
                  '• تحليل الشارت بالرؤية الحاسوبية ونماذج الشموع الـ 12 بنظام JSON Schema الصارم.\n'
                  '• خالية تماماً من الإعلانات المزعجة وثغرات التخزين المحلي.',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12.5, height: 1.6),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
