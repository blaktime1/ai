import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class TelegramService {
  static const String tokenPrefKey = 'telegram_bot_token_v1';
  static const String chatIdPrefKey = 'telegram_chat_id_v1';
  static const String enabledPrefKey = 'telegram_alerts_enabled_v1';

  final http.Client _client = http.Client();

  Future<Map<String, dynamic>> sendMessage({
    required String botToken,
    required String chatId,
    required String text,
  }) async {
    final token = botToken.trim();
    final chat = chatId.trim();
    if (token.isEmpty || chat.isEmpty) {
      return {'ok': false, 'message': 'أدخل Bot Token و Chat ID أولاً.'};
    }

    try {
      final uri = Uri.parse('https://api.telegram.org/bot$token/sendMessage');
      final response = await _client
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'chat_id': chat,
              'text': text,
              'parse_mode': 'HTML',
              'disable_web_page_preview': true,
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        return {'ok': true, 'message': 'تم إرسال تنبيه تليجرام بنجاح ✅'};
      }
      return {
        'ok': false,
        'message': 'خطأ تليجرام (${response.statusCode}): تأكد من التوكن و Chat ID وبدء المحادثة مع البوت.',
      };
    } catch (e) {
      return {'ok': false, 'message': 'تعذر الاتصال بخادم تليجرام: $e'};
    }
  }

  /// Non-blocking alert dispatcher reading saved settings from SharedPreferences
  Future<bool> notifyIfEnabled(String text) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final enabled = prefs.getBool(enabledPrefKey) ?? false;
      if (!enabled) return false;
      final token = prefs.getString(tokenPrefKey) ?? '';
      final chatId = prefs.getString(chatIdPrefKey) ?? '';
      if (token.trim().isEmpty || chatId.trim().isEmpty) return false;

      final res = await sendMessage(
        botToken: token,
        chatId: chatId,
        text: text,
      );
      return res['ok'] == true;
    } catch (_) {
      return false;
    }
  }
}
