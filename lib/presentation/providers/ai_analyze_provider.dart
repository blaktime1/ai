import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import '../../data/models/ai_analysis_result.dart';
import '../../data/services/ai_trading_service.dart';

class AiAnalyzeProvider extends ChangeNotifier {
  final AiTradingService _aiService = AiTradingService();
  final ImagePicker _picker = ImagePicker();

  Uint8List? _selectedImageBytes;
  AiAnalysisResult? _analysisResult;
  bool _isAnalyzing = false;
  String _selectedCategory = 'Crypto';
  String _selectedTimeframe = '15m-1h';
  String? _errorMessage;

  Uint8List? get selectedImageBytes => _selectedImageBytes;
  AiAnalysisResult? get analysisResult => _analysisResult;
  bool get isAnalyzing => _isAnalyzing;
  String get selectedCategory => _selectedCategory;
  String get selectedTimeframe => _selectedTimeframe;
  String? get errorMessage => _errorMessage;

  void setCategory(String cat) {
    _selectedCategory = cat;
    notifyListeners();
  }

  void setTimeframe(String tf) {
    _selectedTimeframe = tf;
    notifyListeners();
  }

  Future<void> pickImage(ImageSource source, String apiKey) async {
    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (file != null) {
        _selectedImageBytes = await file.readAsBytes();
        _errorMessage = null;
        notifyListeners();
        // Trigger analysis automatically
        await analyzeChart(apiKey);
      }
    } catch (e) {
      _errorMessage = "تعذر تحميل الصورة: $e";
      notifyListeners();
    }
  }

  Future<void> analyzeChart(String apiKey) async {
    if (_selectedImageBytes == null) return;

    _isAnalyzing = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _aiService.analyzeChartImage(
        imageBytes: _selectedImageBytes!,
        apiKey: apiKey,
        category: _selectedCategory,
        timeframe: _selectedTimeframe,
      );
      _analysisResult = result;
    } catch (e) {
      _errorMessage = "فشل التحليل: $e";
    } finally {
      _isAnalyzing = false;
      notifyListeners();
    }
  }

  void clear() {
    _selectedImageBytes = null;
    _analysisResult = null;
    _errorMessage = null;
    notifyListeners();
  }
}
