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
        title: const Text('تحليل الشارت بالذكاء الاصطناعي'),
        actions: [
          if (analyzer.selectedImageBytes != null)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () => analyzer.clear(),
              tooltip: 'مسح الصورة والتحليل',
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Upload Area / Image Preview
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
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'خيارات الشارت:',
                    style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: analyzer.selectedCategory,
                          dropdownColor: AppTheme.surfaceLight,
                          decoration: InputDecoration(
                            labelText: 'النوع',
                            labelStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: AppTheme.border),
                            ),
                          ),
                          items: ['Crypto', 'Forex', 'Commodity', 'Stocks'].map((cat) {
                            return DropdownMenuItem(value: cat, child: Text(cat, style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13)));
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) analyzer.setCategory(val);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: analyzer.selectedTimeframe,
                          dropdownColor: AppTheme.surfaceLight,
                          decoration: InputDecoration(
                            labelText: 'الإطار الزمني',
                            labelStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: AppTheme.border),
                            ),
                          ),
                          items: ['1m-5m', '15m-1h', '1h', '4h', '1D'].map((tf) {
                            return DropdownMenuItem(value: tf, child: Text(tf, style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13)));
                          }).toList(),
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
                icon: const Icon(Icons.auto_awesome_rounded, color: Colors.black),
                label: const Text('إعادة التحليل الآن', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w700)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),

            // Loading Indicator
            if (analyzer.isAnalyzing)
              Container(
                padding: const EdgeInsets.all(24),
                margin: const EdgeInsets.only(top: 20),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.primary.withOpacity(0.3)),
                ),
                child: const Column(
                  children: [
                    CircularProgressIndicator(color: AppTheme.primary),
                    SizedBox(height: 16),
                    Text(
                      'جاري معالجة الشارت بنموذج الذكاء الاصطناعي (gpt-4o-mini Vision)...',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'التعرف على النماذج الفنية، مستويات الدعم والمقاومة، وتحديد أهداف الدخول والخروج.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ),

            // Analysis Result Presentation
            if (analyzer.analysisResult != null && !analyzer.isAnalyzing) ...[
              const SizedBox(height: 20),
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
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.border, width: 1.5),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.primary.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.add_photo_alternate_rounded, color: AppTheme.primary, size: 36),
          ),
          const SizedBox(height: 14),
          const Text(
            'ارفع لقطة شاشة للرسم البياني (Chart)',
            style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 6),
          const Text(
            'يقوم محرك الرؤية الحاسوبية بفحص الشموع والنماذج وحساب أهداف الدخول ووقف الخسارة بدقة.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => analyzer.pickImage(ImageSource.gallery, apiKey),
                  icon: const Icon(Icons.photo_library_rounded, color: AppTheme.primary, size: 18),
                  label: const Text('المعرض', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppTheme.border),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => analyzer.pickImage(ImageSource.camera, apiKey),
                  icon: const Icon(Icons.camera_alt_rounded, color: AppTheme.primary, size: 18),
                  label: const Text('الكاميرا', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600)),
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
      borderRadius: BorderRadius.circular(16),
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
        // Main Recommendation Badge
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: isBuy ? AppTheme.primary.withOpacity(0.12) : AppTheme.danger.withOpacity(0.12),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isBuy ? AppTheme.primary.withOpacity(0.4) : AppTheme.danger.withOpacity(0.4),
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
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: isBuy ? AppTheme.primary : AppTheme.danger,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${primary.direction} (${primary.orderType})',
                      style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 13),
                    ),
                  ),
                  Row(
                    children: [
                      const Text('نسبة التوافق: ', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                      Text('${primary.favourability}%', style: TextStyle(color: isBuy ? AppTheme.primary : AppTheme.danger, fontWeight: FontWeight.w800, fontSize: 14)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                primary.setupDescription,
                style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 16),
              ),
              const SizedBox(height: 8),
              Text(
                primary.reasoning,
                style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13, height: 1.4),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // Key Trade Levels (Entry, SL, TP)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('مستويات الصفقة المحددة:', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 12),
              _buildLevelRow('منطقة الدخول (Entry Zone):', '${currency.format(primary.entryFrom)} - ${currency.format(primary.entryTo)}', AppTheme.primary),
              const Divider(color: AppTheme.border, height: 16),
              _buildLevelRow('وقف الخسارة (Stop Loss):', currency.format(primary.stopLoss), AppTheme.danger),
              const Divider(color: AppTheme.border, height: 16),
              for (int i = 0; i < primary.takeProfits.length; i++) ...[
                _buildLevelRow('هدف الربح ${i + 1} (TP ${i + 1}):', currency.format(primary.takeProfits[i]), AppTheme.primary),
                if (i < primary.takeProfits.length - 1) const Divider(color: AppTheme.border, height: 16),
              ],
            ],
          ),
        ),

        const SizedBox(height: 14),

        // Counter Trade Card (الصفقة التحوطية المعاكسة)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.surfaceLight,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('صفقة تحوطية معاكسة (Counter-Trade):', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 13)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.warning.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'مخاطرة: ${counter.riskLevel}',
                      style: const TextStyle(color: AppTheme.warning, fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(counter.description, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12.5)),
              const SizedBox(height: 8),
              Text(
                'الدخول: ${currency.format(counter.entryFrom)} | وقف الخسارة: ${currency.format(counter.stopLoss)} | الهدف: ${currency.format(counter.takeProfit)}',
                style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600, fontSize: 12, fontFamily: 'monospace'),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // AI Recommendation
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.accent.withOpacity(0.1),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.accent.withOpacity(0.3)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.tips_and_updates_rounded, color: AppTheme.accent, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  result.aiRecommendation,
                  style: const TextStyle(color: AppTheme.textPrimary, fontSize: 12.5, height: 1.4),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLevelRow(String title, String value, Color color) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(title, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12.5)),
        Text(
          value,
          style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13.5, fontFamily: 'monospace'),
        ),
      ],
    );
  }
}
