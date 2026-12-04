import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/ai_analysis_result.dart';
import '../providers/ai_analyze_provider.dart';
import '../providers/settings_provider.dart';
import 'home_market_screen.dart';
import 'settings_screen.dart';

class AnalyzeScreen extends StatelessWidget {
  const AnalyzeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final analyzer = context.watch<AiAnalyzeProvider>();
    final settings = context.watch<SettingsProvider>();

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header matching Screenshot 2
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'مساعد تداول بالذكاء الاصطناعي',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.3,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'حمّل الرسم البياني واحصل على إعدادات تداول ذكية',
                        style: TextStyle(
                          color: Color(0xFF9E9E9E),
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      // Unlimited Conversations Gift Badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1C1405),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.gold.withValues(alpha: 0.4)),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.card_giftcard_rounded, color: AppTheme.gold, size: 16),
                            SizedBox(width: 4),
                            Text(
                              '∞',
                              style: TextStyle(color: AppTheme.gold, fontSize: 13, fontWeight: FontWeight.w900),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Settings Gear
                      InkWell(
                        onTap: () {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF181818),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.settings_rounded, color: Colors.white, size: 20),
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // 4 Quick Action Cards (الرموز اليومية, تنبيهات الأسعار, الأسعار المباشرة, قائمة المراقبة)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildQuickAction(
                    context,
                    icon: Icons.card_giftcard_rounded,
                    label: 'الرموز اليومية',
                    onTap: () {},
                  ),
                  _buildQuickAction(
                    context,
                    icon: Icons.notifications_none_rounded,
                    label: 'تنبيهات الأسعار',
                    onTap: () {},
                  ),
                  _buildQuickAction(
                    context,
                    icon: Icons.show_chart_rounded,
                    label: 'الأسعار المباشرة',
                    onTap: () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const HomeMarketScreen()));
                    },
                  ),
                  _buildQuickAction(
                    context,
                    icon: Icons.bookmark_border_rounded,
                    label: 'قائمة المراقبة',
                    onTap: () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const HomeMarketScreen()));
                    },
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // Main Upload Card with Gold Border (Screenshot 2)
              Container(
                padding: const EdgeInsets.all(26),
                decoration: BoxDecoration(
                  color: const Color(0xFF101010),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: AppTheme.goldBorder, width: 1.5),
                ),
                child: Column(
                  children: [
                    // Gold Upload Icon Box
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppTheme.gold,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Icon(
                        Icons.add_photo_alternate_rounded,
                        color: Colors.black,
                        size: 38,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'تحميل مخطط التداول',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Big Yellow Action Button: "اختر لقطة شاشة"
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton.icon(
                        onPressed: () => _showPickerModal(context, analyzer, settings.openAiApiKey),
                        icon: const Icon(Icons.upload_rounded, color: Colors.black, size: 22),
                        label: const Text(
                          'اختر لقطة شاشة',
                          style: TextStyle(
                            color: Colors.black,
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.gold,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'حد أقصى ملف واحد • PNG, JPG, WEBP',
                      style: TextStyle(
                        color: Color(0xFF757575),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // How it works Card (Screenshot 2)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFF121212),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFF222222)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'كيف يعمل',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _buildStepRow('١.', 'حمّل ما يصل إلى لقطة شاشة واحدة للإطار الزمني للرسم البياني.'),
                    const SizedBox(height: 10),
                    _buildStepRow('٢.', 'يقوم الذكاء الاصطناعي لدينا بتحليل الاتجاه والبنية والزخم والأنماط.'),
                    const SizedBox(height: 10),
                    _buildStepRow('٣.', 'احصل على الإعداد ونوع الأمر ونطاق الدخول ووقف الخسارة وأهداف جني أرباح متعددة.'),
                  ],
                ),
              ),

              // If an image is analyzed, show its results
              if (analyzer.isAnalyzing) ...[
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: const Color(0xFF121212),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppTheme.gold.withValues(alpha: 0.4)),
                  ),
                  child: const Column(
                    children: [
                      CircularProgressIndicator(color: AppTheme.gold),
                      SizedBox(height: 16),
                      Text(
                        'جاري فحص الشارت بنموذج الذكاء الاصطناعي...',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ] else if (analyzer.analysisResult != null) ...[
                const SizedBox(height: 20),
                _buildAnalysisResult(context, analyzer.analysisResult!),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showPickerModal(BuildContext context, AiAnalyzeProvider analyzer, String apiKey) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141414),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('اختر مصدر لقطة الشاشة', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 20),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded, color: AppTheme.gold),
                title: const Text('المعرض (Gallery)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                onTap: () {
                  Navigator.pop(context);
                  analyzer.pickImage(ImageSource.gallery, apiKey);
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_rounded, color: AppTheme.gold),
                title: const Text('الكاميرا (Camera)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                onTap: () {
                  Navigator.pop(context);
                  analyzer.pickImage(ImageSource.camera, apiKey);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildQuickAction(BuildContext context, {required IconData icon, required String label, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: const Color(0xFF161616),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF282828)),
            ),
            child: Icon(icon, color: AppTheme.gold, size: 24),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF9E9E9E),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepRow(String number, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          number,
          style: const TextStyle(color: AppTheme.gold, fontWeight: FontWeight.w900, fontSize: 13),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: Color(0xFFB5B5B5), fontSize: 12.5, height: 1.4),
          ),
        ),
      ],
    );
  }

  Widget _buildAnalysisResult(BuildContext context, AiAnalysisResult analysis) {
    final currency = NumberFormat('#,##0.00', 'en_US');
    final primary = analysis.primarySignal;
    final isBuy = primary.isBuy;
    final isWait = primary.isWait;
    final statusColor = isWait ? AppTheme.gold : (isBuy ? AppTheme.buyGreen : AppTheme.sellRed);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF141414),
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
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isWait ? 'WAIT (يتطلب مفتاح AI للصور)' : '${primary.direction} (${primary.orderType})',
                  style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 13),
                ),
              ),
              Text(
                'نسبة التوافق: ${primary.favourability}%',
                style: TextStyle(color: statusColor, fontWeight: FontWeight.w900, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(primary.setupDescription, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 6),
          Text(primary.reasoning, style: const TextStyle(color: Color(0xFFCCCCCC), fontSize: 12.5, height: 1.4)),
          if (!isWait) ...[
            const SizedBox(height: 14),
            Text('• نطاق الدخول: ${currency.format(primary.entryFrom)} - ${currency.format(primary.entryTo)}', style: const TextStyle(color: AppTheme.gold, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('• وقف الخسارة: ${currency.format(primary.stopLoss)}', style: const TextStyle(color: AppTheme.sellRed, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('• الأهداف: ${primary.takeProfits.map((e) => currency.format(e)).join(' | ')}', style: const TextStyle(color: AppTheme.buyGreen, fontWeight: FontWeight.w700)),
          ],
        ],
      ),
    );
  }
}
