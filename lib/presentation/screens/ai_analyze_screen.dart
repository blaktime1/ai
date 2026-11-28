import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../providers/ai_analyze_provider.dart';
import '../providers/settings_provider.dart';

class AiAnalyzeScreen extends StatelessWidget {
  const AiAnalyzeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final analyzer = context.watch<AiAnalyzeProvider>();
    final settings = context.watch<SettingsProvider>();
    final currency = NumberFormat('#,##0.00', 'en_US');

    return Scaffold(
      appBar: AppBar(
        title: const Text('تحليل الشارت بالرؤية الحاسوبية'),
        actions: [
          if (analyzer.selectedImageBytes != null)
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              onPressed: () => analyzer.clear(),
              tooltip: 'تحليل شارت جديد',
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Upload Area or Image Preview
            if (analyzer.selectedImageBytes == null)
              _buildUploadBox(context, analyzer, settings.openAiApiKey)
            else
              _buildImagePreview(analyzer),

            const SizedBox(height: 16),

            // Selectors for Timeframe & Category
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppTheme.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'إعدادات فحص الشارت:',
                    style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: analyzer.selectedCategory,
                          dropdownColor: AppTheme.surfaceLight,
                          decoration: InputDecoration(
                            labelText: 'فئة السوق',
                            labelStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: AppTheme.border),
                            ),
                          ),
                          items: ['Crypto', 'Forex', 'Commodity', 'Stocks'].map((cat) {
                            return DropdownMenuItem(value: cat, child: Text(cat, style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w700)));
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) analyzer.setCategory(val);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: analyzer.selectedTimeframe,
                          dropdownColor: AppTheme.surfaceLight,
                          decoration: InputDecoration(
                            labelText: 'الإطار الزمني',
                            labelStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: AppTheme.border),
                            ),
                          ),
                          items: const [
                            DropdownMenuItem(value: '1m-5m', child: Text('1m-5m (Scalping)', style: TextStyle(color: AppTheme.textPrimary, fontSize: 11.5, fontWeight: FontWeight.w700))),
                            DropdownMenuItem(value: '15m-1h', child: Text('15m-1h (Day Trading)', style: TextStyle(color: AppTheme.textPrimary, fontSize: 11.5, fontWeight: FontWeight.w700))),
                            DropdownMenuItem(value: '4h-1D', child: Text('4h-1D (Swing)', style: TextStyle(color: AppTheme.textPrimary, fontSize: 11.5, fontWeight: FontWeight.w700))),
                            DropdownMenuItem(value: '1D-1W', child: Text('1D-1W (Position)', style: TextStyle(color: AppTheme.textPrimary, fontSize: 11.5, fontWeight: FontWeight.w700))),
                          ],
                          onChanged: (val) {
                            if (val != null) analyzer.setTimeframe(val);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Analyze Action Button
            if (analyzer.selectedImageBytes != null && !analyzer.isAnalyzing)
              ElevatedButton.icon(
                onPressed: () => analyzer.analyzeChart(settings.openAiApiKey),
                icon: const Icon(Icons.bolt_rounded, color: Colors.black, size: 22),
                label: const Text('إعادة فحص الشارت بالذكاء الاصطناعي', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w800, fontSize: 14)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  elevation: 4,
                ),
              ),

            // Scanning / Analyzing Animation Card
            if (analyzer.isAnalyzing)
              Container(
                padding: const EdgeInsets.all(28),
                margin: const EdgeInsets.only(top: 16),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.primary.withValues(alpha: 0.4), width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.primary.withValues(alpha: 0.1),
                      blurRadius: 18,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Image.asset(
                      'assets/images/ic_ai_rebote.png',
                      width: 80,
                      height: 80,
                      errorBuilder: (_, __, ___) => const Icon(Icons.smart_toy_rounded, color: AppTheme.primary, size: 60),
                    ),
                    const SizedBox(height: 16),
                    const LinearProgressIndicator(
                      color: AppTheme.primary,
                      backgroundColor: AppTheme.surfaceLight,
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'جاري تحليل الشارت واكتشاف النماذج الفنية...',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'محرك الرؤية يفحص الدعوم، المقاومات، الشموع الارتدادية، ومسارات السيولة.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),

            // Structured Analysis Result
            if (analyzer.analysisResult != null && !analyzer.isAnalyzing) ...[
              const SizedBox(height: 16),
              _buildAnalysisResultCard(context, analyzer.analysisResult!, currency),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildUploadBox(BuildContext context, AiAnalyzeProvider analyzer, String apiKey) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.border, width: 1.5),
      ),
      child: Column(
        children: [
          Image.asset(
            'assets/images/ic_ai_rebote.png',
            width: 72,
            height: 72,
            errorBuilder: (_, __, ___) => Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.primary.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.document_scanner_rounded, color: AppTheme.primary, size: 36),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'ارفع لقطة شاشة للرسم البياني (Chart)',
            style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(height: 6),
          const Text(
            'يتعرف المحرك فورياً على نماذج الشارت (مثلثات، قيعان مزدوجة، رايات) ويحدد الصفقات بدقة.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 12.5),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => analyzer.pickImage(ImageSource.gallery, apiKey),
                  icon: const Icon(Icons.photo_library_rounded, color: Colors.black, size: 18),
                  label: const Text('المعرض', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w800)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => analyzer.pickImage(ImageSource.camera, apiKey),
                  icon: const Icon(Icons.camera_alt_rounded, color: AppTheme.textPrimary, size: 18),
                  label: const Text('الكاميرا', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppTheme.border),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildImagePreview(AiAnalyzeProvider analyzer) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: 220,
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppTheme.surfaceLight,
          border: Border.all(color: AppTheme.border),
        ),
        child: Image.memory(
          analyzer.selectedImageBytes!,
          fit: BoxFit.cover,
        ),
      ),
    );
  }

  Widget _buildAnalysisResultCard(BuildContext context, dynamic result, NumberFormat currency) {
    final primary = result.primarySignal;
    final counter = result.counterTrade;
    final isBuy = primary.isBuy;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Primary Signal Card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: isBuy ? AppTheme.primary.withValues(alpha: 0.12) : AppTheme.danger.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isBuy ? AppTheme.primary.withValues(alpha: 0.4) : AppTheme.danger.withValues(alpha: 0.4),
              width: 1.5,
            ),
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
                      color: isBuy ? AppTheme.primary : AppTheme.danger,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${primary.direction} (${primary.orderType})',
                      style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 13),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceLight,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'قوة النموذج: ${primary.favourability}%',
                      style: TextStyle(
                        color: isBuy ? AppTheme.primary : AppTheme.danger,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                primary.setupDescription,
                style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800, fontSize: 16),
              ),
              const SizedBox(height: 8),
              Text(
                primary.reasoning,
                style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13, height: 1.45),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // Target Boxes Grid
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppTheme.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('أهداف ومستويات الصفقة المحددة:', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800, fontSize: 14)),
              const SizedBox(height: 14),
              _buildTargetBox('نطاق الدخول (Entry Zone)', '${currency.format(primary.entryFrom)} - ${currency.format(primary.entryTo)}', AppTheme.primary),
              const SizedBox(height: 8),
              _buildTargetBox('وقف الخسارة (Stop Loss)', currency.format(primary.stopLoss), AppTheme.danger),
              const SizedBox(height: 8),
              for (int i = 0; i < primary.takeProfits.length; i++) ...[
                _buildTargetBox('الهدف ${i + 1} (Take Profit ${i + 1})', currency.format(primary.takeProfits[i]), AppTheme.primary),
                if (i < primary.takeProfits.length - 1) const SizedBox(height: 8),
              ],
            ],
          ),
        ),

        const SizedBox(height: 14),

        // Counter Trade Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.surfaceLight,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppTheme.warning.withValues(alpha: 0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('صفقة تحوطية معاكسة (Counter-Trade):', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800, fontSize: 13)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.warning.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'مخاطرة: ${counter.riskLevel}',
                      style: const TextStyle(color: AppTheme.warning, fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(counter.description, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12.5)),
              const SizedBox(height: 8),
              Text(
                'الدخول: ${currency.format(counter.entryFrom)} | وقف الخسارة: ${currency.format(counter.stopLoss)} | الهدف: ${currency.format(counter.takeProfit)}',
                style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 12.5, fontFamily: 'monospace'),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // Disclaimer
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.border),
          ),
          child: const Row(
            children: [
              Icon(Icons.info_outline_rounded, color: AppTheme.textMuted, size: 16),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'AI responses are for informational purpose only, not financial advice.',
                  style: TextStyle(color: AppTheme.textMuted, fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTargetBox(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600)),
          Text(
            value,
            style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 14, fontFamily: 'monospace'),
          ),
        ],
      ),
    );
  }
}
