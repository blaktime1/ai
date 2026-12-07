import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../data/services/adaptive_learning_service.dart';
import '../../data/services/brain_file_helper.dart';
import '../../data/services/telegram_service.dart';
import '../providers/settings_provider.dart';

class BrainPortabilityCard extends StatefulWidget {
  final VoidCallback? onImported;

  const BrainPortabilityCard({super.key, this.onImported});

  @override
  State<BrainPortabilityCard> createState() => _BrainPortabilityCardState();
}

class _BrainPortabilityCardState extends State<BrainPortabilityCard> {
  final AdaptiveLearningService _learningService = AdaptiveLearningService();
  final TelegramService _telegramService = TelegramService();

  Map<String, dynamic>? _summary;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refreshSummary();
  }

  Future<void> _refreshSummary() async {
    final s = await _learningService.getBrainSummary();
    if (!mounted) return;
    setState(() => _summary = s);
  }

  Future<void> _handleExportFile() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final jsonStr = await _learningService.exportBrainJson();
    await Clipboard.setData(ClipboardData(text: jsonStr));
    final savedMsg = await saveOrDownloadJsonFile('ai_tradex_brain.json', jsonStr);
    if (!mounted) return;
    setState(() => _busy = false);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          savedMsg != null
              ? '💾 $savedMsg (وتم نسخ نسخة للحافظة للمشاركة)'
              : '📋 تم نسخ ملف الذكاء بالكامل للحافظة — الصقه أو احفظه كـ ai_tradex_brain.json',
        ),
        backgroundColor: const Color(0xFF1A1A1A),
      ),
    );
  }

  Future<void> _handleTelegramBackup() async {
    final messenger = ScaffoldMessenger.of(context);
    final settings = context.read<SettingsProvider>();
    setState(() => _busy = true);
    final jsonStr = await _learningService.exportBrainJson();
    final s = await _learningService.getBrainSummary();
    final res = await _telegramService.sendDocumentJson(
      botToken: settings.telegramBotToken,
      chatId: settings.telegramChatId,
      filename: 'ai_tradex_brain.json',
      jsonContent: jsonStr,
      caption: '🧠 نسخة ذاكرة التعلّم الذاتي (${s['profilesCount']} ملفات | ${s['resolvedCount']} صفقة مقيمة)',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    messenger.showSnackBar(
      SnackBar(
        content: Text(res['message']?.toString() ?? ''),
        backgroundColor: const Color(0xFF1A1A1A),
      ),
    );
  }

  Future<void> _openImportDialog() async {
    final controller = TextEditingController();
    bool mergeMode = true;
    final parentMessenger = ScaffoldMessenger.of(context);

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF141414),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: AppTheme.gold.withValues(alpha: 0.4)),
              ),
              title: const Text(
                'استيراد ودمج ذاكرة التعلّم 🧠',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15),
              ),
              content: SizedBox(
                width: 360,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'اختر ملف ai_tradex_brain.json أو الصق نص النسخة الاحتياطية لاستعادة خبرة التعلّم الذاتي أو دمجها من مستخدم آخر.',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 11.5),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await pickJsonFileContent();
                              if (picked != null && picked.isNotEmpty) {
                                controller.text = picked;
                                setDialogState(() {});
                              }
                            },
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: AppTheme.gold.withValues(alpha: 0.5)),
                              foregroundColor: AppTheme.gold,
                            ),
                            icon: const Icon(Icons.upload_file_rounded, size: 16),
                            label: const Text('اختيار ملف .json', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final clip = await Clipboard.getData(Clipboard.kTextPlain);
                              if (clip?.text != null) {
                                controller.text = clip!.text!;
                                setDialogState(() {});
                              }
                            },
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Colors.white24),
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(Icons.content_paste_rounded, size: 16),
                            label: const Text('لصق من الحافظة', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: controller,
                      maxLines: 5,
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontFamily: 'monospace'),
                      decoration: InputDecoration(
                        hintText: '{"schema": "ai_tradex_brain_v1", ...}',
                        hintStyle: const TextStyle(color: AppTheme.textMuted),
                        filled: true,
                        fillColor: Colors.black,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: AppTheme.border),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      activeThumbColor: AppTheme.gold,
                      title: const Text(
                        'دمج ذكي مع خبرتي الحالية (Smart Merge)',
                        style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text(
                        'إذا أُغلق سيتم استبدال الذاكرة الحالية بمحتوى الملف بالكامل',
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 10),
                      ),
                      value: mergeMode,
                      onChanged: (v) => setDialogState(() => mergeMode = v),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx),
                  child: const Text('إلغاء', style: TextStyle(color: AppTheme.textSecondary)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.gold,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: () async {
                    final nav = Navigator.of(dialogCtx);
                    final res = await _learningService.importBrainJson(
                      controller.text,
                      merge: mergeMode,
                    );
                    await _refreshSummary();
                    widget.onImported?.call();
                    nav.pop();
                    parentMessenger.showSnackBar(
                      SnackBar(
                        content: Text(res.message),
                        backgroundColor: const Color(0xFF1A1A1A),
                      ),
                    );
                  },
                  child: const Text('تطبيق الاستيراد', style: TextStyle(fontWeight: FontWeight.w900)),
                ),
              ],
            );
          },
        );
      },
    );
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profiles = _summary?['profilesCount'] ?? 6;
    final resolved = _summary?['resolvedCount'] ?? 0;
    final wins = _summary?['wins'] ?? 0;
    final losses = _summary?['losses'] ?? 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF12110C),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.gold.withValues(alpha: 0.45)),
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
                child: const Icon(Icons.memory_rounded, color: AppTheme.gold, size: 20),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'حفظ ومشاركة ذاكرة التعلّم الذاتي (.json Brain)',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'التطبيق مدمج بذاكرة معرفية أولية للأزواج الأساسية حتى لا يبدأ أي مستخدم جديد من الصفر. يمكنك هنا تنزيل خبرتك في ملف واحد قابل للمشاركة أو إرسالها لتليجرام واستعادتها في أي جهاز لاحقاً.',
            style: TextStyle(color: Color(0xFFCCCCCC), fontSize: 11.5, height: 1.45),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF1B1912),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.gold.withValues(alpha: 0.25)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'ملفات الأوزان: $profiles (مدمجة + مكتسبة)',
                  style: const TextStyle(color: AppTheme.gold, fontSize: 11, fontWeight: FontWeight.w800),
                ),
                Text(
                  'سجل التجارب: $resolved ($wins✅ / $losses❌)',
                  style: const TextStyle(color: Colors.white70, fontSize: 11, fontFamily: 'monospace'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: _busy ? null : _handleExportFile,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.gold,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.download_rounded, size: 17),
                label: const Text('تصدير ملف .json 💾', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5)),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _handleTelegramBackup,
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: AppTheme.gold.withValues(alpha: 0.5)),
                  foregroundColor: AppTheme.gold,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.send_rounded, size: 15),
                label: const Text('إرسال لتليجرام 📲', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5)),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _openImportDialog,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.white24),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.restore_rounded, size: 16),
                label: const Text('استيراد / دمج 📥', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
