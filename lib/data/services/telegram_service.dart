import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class TelegramIncomingCommand {
  final int updateId;
  final String chatId;
  final String rawText;
  final String command; // lowercase e.g. '/start', '/status', '/scan'
  final List<String> args;
  final int dateSeconds;

  const TelegramIncomingCommand({
    required this.updateId,
    required this.chatId,
    required this.rawText,
    required this.command,
    required this.args,
    required this.dateSeconds,
  });
}

class TelegramPollBatch {
  final int? nextOffset;
  final List<TelegramIncomingCommand> commands;
  final bool ok;
  final String? error;

  const TelegramPollBatch({
    this.nextOffset,
    this.commands = const [],
    this.ok = true,
    this.error,
  });
}

class TelegramService {
  static const String tokenPrefKey = 'telegram_bot_token_v1';
  static const String chatIdPrefKey = 'telegram_chat_id_v1';
  static const String enabledPrefKey = 'telegram_alerts_enabled_v1';
  static const String commandsEnabledPrefKey = 'telegram_commands_enabled_v1';
  static const String lastUpdateIdPrefKey = 'telegram_last_update_id_v1';

  final http.Client _client = http.Client();

  static const List<Map<String, String>> botCommandsMenu = [
    {'command': 'start', 'description': 'عرض جميع الأوامر المتاحة للتحكم بالبوت'},
    {'command': 'status', 'description': 'الرصيد والسيولة وحالة الروبوت والربح اليومي'},
    {'command': 'positions', 'description': 'عرض الصفقات المفتوحة والأوامر المعلقة'},
    {'command': 'scan', 'description': 'تحليل فوري لزوج محدد (مثال: /scan XAUUSD 5m)'},
    {'command': 'scalp', 'description': 'مسح سكالبينج شامل للأزواج الخمسة'},
    {'command': 'guards', 'description': 'حالة جلسة السيولة ودرع الأخبار الاقتصادية'},
    {'command': 'execute', 'description': 'تحليل وتنفيذ صفقة فوراً إذا توفرت إشارة'},
    {'command': 'bot_on', 'description': 'تشغيل حلقة التداول التلقائي'},
    {'command': 'bot_off', 'description': 'إيقاف حلقة التداول التلقائي'},
    {'command': 'kill', 'description': 'طوارئ: إغلاق كل الصفقات وإيقاف البوت فوراً'},
    {'command': 'backup_brain', 'description': 'إرسال ملف ذاكرة التعلّم الذاتي (.json) للحفظ والمشاركة'},
    {'command': 'help', 'description': 'دليل أوامر التحكم عن بُعد'},
  ];

  static String buildStartCommandsText() {
    return '''
🤖 <b>مركز أوامر AI TRADEX — التحكم الكامل عن بُعد</b>

أهلاً بك! هذه جميع الأوامر المتاحة للتحكم بالتطبيق والمحفظة / MT5 من تليجرام مباشرة:

📊 <b>المراقبة والحساب:</b>
• /status — عرض الرصيد، السيولة، الربح اليومي، الإعدادات وحالة الاتصال
• /positions — تفاصيل كل الصفقات المفتوحة والأوامر المعلقة مع الأرباح العائمة
• /guards — فحص جلسة السوق الحالية (لندن/نيويورك) ودرع الأخبار الاقتصادية
• /backup_brain — إرسال ملف ذاكرة التعلّم الذاتي (.json) لحفظه أو مشاركته مع جهاز آخر

⚡ <b>التحليل والسكالبينج الفوري:</b>
• /scan — تحليل الزوج النشط حالياً في البوت
• /scan <code>XAUUSD 5m</code> — تحليل زوج وفريم محدد (أمثلة: <code>BTCUSDT 15m</code> أو <code>EURUSD 1m</code>)
• /scalp <code>5m</code> — مسح سكالبينج سريع للأزواج الخمسة مع SL و TP1-3

🎯 <b>التنفيذ والتحكم بالتداول التلقائي:</b>
• /execute — فحص الزوج النشط وتنفيذ صفقته فوراً إذا وُجدت إشارة صالحة
• /execute <code>BTCUSDT 15m</code> — تحليل وتنفيذ زوج وفريم محدد
• /bot_on — تشغيل دورة التداول التلقائي
• /bot_off — إيقاف دورة التداول التلقائي مؤقتاً
• /kill — 🚨 زر الطوارئ: إغلاق كل الصفقات وإلغاء المعلق وإيقاف البوت

ℹ️ <b>معلومة أمان:</b> البوت يقبل الأوامر حصراً من الـ <code>Chat ID</code> المعتمد في إعدادات تطبيقك، ويتطلب بقاء التطبيق مفتوحاً للرد وتنفيذ الأوامر محلياً.
''';
  }

  /// Strictly parse an incoming Telegram update object and verify Chat ID authorization.
  static TelegramIncomingCommand? parseUpdate(
    Map<String, dynamic> update, {
    required String expectedChatId,
  }) {
    final msg = update['message'];
    if (msg is! Map<String, dynamic>) return null;

    final chat = msg['chat'];
    if (chat is! Map<String, dynamic>) return null;

    final chatId = chat['id']?.toString().trim() ?? '';
    final expected = expectedChatId.trim();
    if (expected.isEmpty || chatId != expected) {
      return null; // Reject unauthorized senders
    }

    final text = msg['text']?.toString().trim() ?? '';
    if (!text.startsWith('/')) return null;

    final tokens = text.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    if (tokens.isEmpty) return null;

    var cmd = tokens.first.toLowerCase();
    final atIdx = cmd.indexOf('@');
    if (atIdx > 0) {
      cmd = cmd.substring(0, atIdx);
    }

    final updateId = (update['update_id'] as num?)?.toInt() ?? 0;
    final dateSec = (msg['date'] as num?)?.toInt() ?? 0;

    return TelegramIncomingCommand(
      updateId: updateId,
      chatId: chatId,
      rawText: text,
      command: cmd,
      args: tokens.length > 1 ? tokens.sublist(1) : const [],
      dateSeconds: dateSec,
    );
  }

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

  /// Register the slash-command menu inside Telegram's native `/` autocomplete button
  Future<bool> syncBotCommands({required String botToken}) async {
    final token = botToken.trim();
    if (token.isEmpty) return false;
    try {
      final uri = Uri.parse('https://api.telegram.org/bot$token/setMyCommands');
      final response = await _client
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'commands': botCommandsMenu}),
          )
          .timeout(const Duration(seconds: 10));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Fetch authorized slash commands starting from [offset]
  Future<TelegramPollBatch> fetchPendingCommands({
    required String botToken,
    required String allowedChatId,
    int? offset,
  }) async {
    final token = botToken.trim();
    final chat = allowedChatId.trim();
    if (token.isEmpty || chat.isEmpty) {
      return const TelegramPollBatch(ok: false, error: 'Missing token/chatId');
    }

    try {
      final query = <String, String>{
        'timeout': '0',
        'allowed_updates': jsonEncode(['message']),
      };
      if (offset != null && offset > 0) {
        query['offset'] = offset.toString();
      }
      final uri = Uri.https('api.telegram.org', '/bot$token/getUpdates', query);
      final response = await _client.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        return TelegramPollBatch(
          ok: false,
          error: 'HTTP ${response.statusCode}',
        );
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['ok'] != true) {
        return TelegramPollBatch(
          ok: false,
          error: data['description']?.toString() ?? 'Telegram error',
        );
      }

      final results = (data['result'] as List<dynamic>?) ?? const [];
      int maxUpdateId = offset != null ? (offset - 1) : 0;
      final List<TelegramIncomingCommand> parsed = [];

      for (final item in results) {
        if (item is! Map<String, dynamic>) continue;
        final uid = (item['update_id'] as num?)?.toInt() ?? 0;
        if (uid > maxUpdateId) maxUpdateId = uid;

        final cmd = parseUpdate(item, expectedChatId: chat);
        if (cmd != null) {
          parsed.add(cmd);
        }
      }

      return TelegramPollBatch(
        ok: true,
        nextOffset: results.isNotEmpty ? (maxUpdateId + 1) : offset,
        commands: parsed,
      );
    } catch (e) {
      return TelegramPollBatch(ok: false, error: '$e');
    }
  }

  /// Upload a JSON Brain backup directly as a downloadable .json document in Telegram
  Future<Map<String, dynamic>> sendDocumentJson({
    required String botToken,
    required String chatId,
    required String filename,
    required String jsonContent,
    String caption = '🧠 نسخة ذاكرة التعلّم الذاتي (AI TRADEX)',
  }) async {
    final token = botToken.trim();
    final chat = chatId.trim();
    if (token.isEmpty || chat.isEmpty) {
      return {'ok': false, 'message': 'أدخل Bot Token و Chat ID أولاً.'};
    }

    try {
      final uri = Uri.parse('https://api.telegram.org/bot$token/sendDocument');
      final req = http.MultipartRequest('POST', uri)
        ..fields['chat_id'] = chat
        ..fields['caption'] = caption
        ..files.add(
          http.MultipartFile.fromBytes(
            'document',
            utf8.encode(jsonContent),
            filename: filename,
          ),
        );
      final streamed = await req.send().timeout(const Duration(seconds: 15));
      if (streamed.statusCode == 200) {
        return {'ok': true, 'message': '✅ تم إرسال ملف $filename إلى تليجرام بنجاح'};
      }
      return {
        'ok': false,
        'message': 'فشل إرسال الملف لتليجرام (${streamed.statusCode})',
      };
    } catch (e) {
      return {'ok': false, 'message': 'تعذر رفع الملف لتليجرام: $e'};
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
