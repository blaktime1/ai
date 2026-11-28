import 'package:flutter/foundation.dart';
import '../../data/models/chat_message.dart';
import '../../data/services/ai_trading_service.dart';

class AiChatProvider extends ChangeNotifier {
  final AiTradingService _aiService = AiTradingService();
  final List<ChatMessage> _messages = [];
  bool _isSending = false;

  List<ChatMessage> get messages => _messages;
  bool get isSending => _isSending;

  AiChatProvider() {
    // Welcome message
    _messages.add(ChatMessage(
      id: 'welcome',
      role: 'assistant',
      content: 'مرحباً بك! أنا مساعد التداول الذكي الخاص بك. يمكنك سؤالي عن تحليل النماذج الفنية، استراتيجيات إدارة المخاطر، قراءة الشموع اليابانية، أو وضع أهداف وقف الخسارة وجني الأرباح.',
      timestamp: DateTime.now(),
    ));
  }

  Future<void> sendMessage(String text, String apiKey) async {
    if (text.trim().isEmpty || _isSending) return;

    final userMsg = ChatMessage(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      role: 'user',
      content: text,
      timestamp: DateTime.now(),
    );

    _messages.add(userMsg);
    _isSending = true;
    notifyListeners();

    try {
      final reply = await _aiService.sendChatMessage(
        history: _messages,
        newMessage: text,
        apiKey: apiKey,
      );

      final assistantMsg = ChatMessage(
        id: (DateTime.now().millisecondsSinceEpoch + 1).toString(),
        role: 'assistant',
        content: reply,
        timestamp: DateTime.now(),
      );
      _messages.add(assistantMsg);
    } catch (e) {
      _messages.add(ChatMessage(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        role: 'assistant',
        content: 'حدث خطأ أثناء محاولة الاتصال: $e',
        timestamp: DateTime.now(),
      ));
    } finally {
      _isSending = false;
      notifyListeners();
    }
  }

  void clearHistory() {
    _messages.clear();
    _messages.add(ChatMessage(
      id: 'welcome',
      role: 'assistant',
      content: 'تم بدء محادثة جديدة. كيف يمكنني مساعدتك في صفقاتك اليوم؟',
      timestamp: DateTime.now(),
    ));
    notifyListeners();
  }
}
