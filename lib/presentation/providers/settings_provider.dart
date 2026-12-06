import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/services/telegram_service.dart';

class SettingsProvider extends ChangeNotifier {
  String _openAiApiKey = '';
  bool _notificationsEnabled = true;
  String _defaultRiskLevel = 'Medium';
  final Set<String> _favoriteSymbols = {'BTCUSDT', 'ETHUSDT', 'GC=F'};
  String _telegramBotToken = '';
  String _telegramChatId = '';
  bool _telegramEnabled = false;
  bool _telegramCommandsEnabled = true;

  String get openAiApiKey => _openAiApiKey;
  bool get hasApiKey => _openAiApiKey.trim().isNotEmpty;
  bool get notificationsEnabled => _notificationsEnabled;
  String get defaultRiskLevel => _defaultRiskLevel;
  Set<String> get favoriteSymbols => _favoriteSymbols;
  String get telegramBotToken => _telegramBotToken;
  String get telegramChatId => _telegramChatId;
  bool get telegramEnabled => _telegramEnabled;
  bool get telegramCommandsEnabled => _telegramCommandsEnabled;

  SettingsProvider() {
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    _openAiApiKey = prefs.getString('openai_api_key') ?? '';
    _notificationsEnabled = prefs.getBool('notifications_enabled') ?? true;
    _defaultRiskLevel = prefs.getString('default_risk_level') ?? 'Medium';
    _telegramBotToken = prefs.getString(TelegramService.tokenPrefKey) ?? '';
    _telegramChatId = prefs.getString(TelegramService.chatIdPrefKey) ?? '';
    _telegramEnabled = prefs.getBool(TelegramService.enabledPrefKey) ?? false;
    _telegramCommandsEnabled =
        prefs.getBool(TelegramService.commandsEnabledPrefKey) ?? true;
    final favList = prefs.getStringList('favorite_symbols');
    if (favList != null) {
      _favoriteSymbols.clear();
      _favoriteSymbols.addAll(favList);
    }
    notifyListeners();
  }

  Future<void> setApiKey(String key) async {
    _openAiApiKey = key.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('openai_api_key', _openAiApiKey);
    notifyListeners();
  }

  Future<void> setTelegramConfig({
    required String botToken,
    required String chatId,
    required bool enabled,
    bool commandsEnabled = true,
  }) async {
    _telegramBotToken = botToken.trim();
    _telegramChatId = chatId.trim();
    _telegramEnabled = enabled;
    _telegramCommandsEnabled = commandsEnabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(TelegramService.tokenPrefKey, _telegramBotToken);
    await prefs.setString(TelegramService.chatIdPrefKey, _telegramChatId);
    await prefs.setBool(TelegramService.enabledPrefKey, _telegramEnabled);
    await prefs.setBool(
      TelegramService.commandsEnabledPrefKey,
      _telegramCommandsEnabled,
    );
    notifyListeners();
  }

  Future<void> toggleFavorite(String symbol) async {
    if (_favoriteSymbols.contains(symbol)) {
      _favoriteSymbols.remove(symbol);
    } else {
      _favoriteSymbols.add(symbol);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('favorite_symbols', _favoriteSymbols.toList());
    notifyListeners();
  }

  bool isFavorite(String symbol) => _favoriteSymbols.contains(symbol);
}
