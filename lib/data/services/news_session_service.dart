import 'dart:convert';
import 'package:http/http.dart' as http;

class EconomicNewsEvent {
  final String title;
  final String country;
  final String impact; // High | Medium | Low
  final DateTime dateUtc;

  const EconomicNewsEvent({
    required this.title,
    required this.country,
    required this.impact,
    required this.dateUtc,
  });
}

class SessionStatus {
  final String sessionName;
  final String description;
  final bool isKillzoneActive;
  final bool isAllowed;
  final int utcHour;

  const SessionStatus({
    required this.sessionName,
    required this.description,
    required this.isKillzoneActive,
    required this.isAllowed,
    required this.utcHour,
  });
}

class NewsShieldStatus {
  final bool isBlocked;
  final bool sourceAvailable;
  final String statusMessage;
  final EconomicNewsEvent? activeOrUpcomingEvent;
  final int? minutesAway;

  const NewsShieldStatus({
    required this.isBlocked,
    required this.sourceAvailable,
    required this.statusMessage,
    this.activeOrUpcomingEvent,
    this.minutesAway,
  });
}

class NewsSessionService {
  final http.Client _client = http.Client();

  static List<EconomicNewsEvent> _cachedEvents = [];
  static DateTime? _lastFetchUtc;

  /// Evaluate active global trading session & Killzone permissions
  static SessionStatus evaluateSession(
    DateTime nowUtc, {
    required String symbol,
    required String sessionMode, // ALL | LONDON_NY | NY_OVERLAP
    required bool enabled,
  }) {
    final hour = nowUtc.toUtc().hour;
    final cleanSym = symbol.toUpperCase();
    final isCrypto = cleanSym.contains('BTC') ||
        cleanSym.contains('ETH') ||
        cleanSym.contains('SOL') ||
        cleanSym.contains('USDT');

    String sessionName;
    if (hour >= 12 && hour < 17) {
      sessionName = 'ذروة تداخل لندن ونيويورك 🔥';
    } else if (hour >= 7 && hour < 12) {
      sessionName = 'جلسة لندن الأوروبية 🇬🇧';
    } else if (hour >= 17 && hour < 21) {
      sessionName = 'جلسة نيويورك الأمريكية 🇺🇸';
    } else if (hour >= 0 && hour < 7) {
      sessionName = 'الجلسة الآسيوية 🇯🇵';
    } else {
      sessionName = 'ساعات السيولة الهادئة (Rollover)';
    }

    final bool inLondonNy = hour >= 7 && hour < 21;
    final bool inNyOverlap = hour >= 12 && hour < 17;

    bool allowed = true;
    String desc = 'مسموح بالتنفيذ ($sessionName)';

    if (enabled && sessionMode != 'ALL') {
      if (sessionMode == 'NY_OVERLAP') {
        allowed = inNyOverlap;
        if (!allowed) {
          desc = 'متوقف مؤقتاً: فلتر الجلسة مضبوط على ذروة لندن/نيويورك فقط (12:00 - 17:00 UTC)';
        }
      } else if (sessionMode == 'LONDON_NY') {
        // Crypto stays optional, Gold/FX strictly filtered during Asian/Rollover dead hours
        allowed = isCrypto ? inLondonNy : inLondonNy;
        if (!allowed) {
          desc = 'متوقف مؤقتاً: خارج ساعات سيولة لندن/نيويورك (07:00 - 21:00 UTC)';
        }
      }
    }

    return SessionStatus(
      sessionName: sessionName,
      description: desc,
      isKillzoneActive: inLondonNy,
      isAllowed: allowed,
      utcHour: hour,
    );
  }

  /// Evaluate a list of events deterministically around [nowUtc]
  static NewsShieldStatus evaluateEvents({
    required List<EconomicNewsEvent> events,
    required DateTime nowUtc,
    required bool enabled,
    int windowMinutes = 30,
    bool sourceAvailable = true,
  }) {
    if (!enabled) {
      return const NewsShieldStatus(
        isBlocked: false,
        sourceAvailable: true,
        statusMessage: 'درع الأخبار معطّل يدوياً.',
      );
    }

    final utc = nowUtc.toUtc();
    EconomicNewsEvent? closestUpcoming;
    int closestUpcomingDiff = 999999;

    for (final ev in events) {
      if (ev.impact.toLowerCase() != 'high') continue;
      final c = ev.country.toUpperCase();
      // USD/EUR/All strongly move XAUUSD, EURUSD, and Crypto
      if (c != 'USD' && c != 'EUR' && c != 'ALL') continue;

      final diffMinutes = ev.dateUtc.difference(utc).inMinutes;
      if (diffMinutes.abs() <= windowMinutes) {
        return NewsShieldStatus(
          isBlocked: true,
          sourceAvailable: sourceAvailable,
          statusMessage:
              '🛡️ درع الأخبار مفعّل: خبر قوي (${ev.country}) "${ev.title}" خلال ${diffMinutes == 0 ? "الآن" : "${diffMinutes.abs()} دقيقة"} — تم تعليق الصفقات الجديدة.',
          activeOrUpcomingEvent: ev,
          minutesAway: diffMinutes,
        );
      }

      if (diffMinutes > 0 && diffMinutes < closestUpcomingDiff) {
        closestUpcomingDiff = diffMinutes;
        closestUpcoming = ev;
      }
    }

    if (closestUpcoming != null && closestUpcomingDiff <= 180) {
      return NewsShieldStatus(
        isBlocked: false,
        sourceAvailable: sourceAvailable,
        statusMessage:
            '✅ آمن حالياً | القادم: (${closestUpcoming.country}) "${closestUpcoming.title}" بعد $closestUpcomingDiff د',
        activeOrUpcomingEvent: closestUpcoming,
        minutesAway: closestUpcomingDiff,
      );
    }

    return NewsShieldStatus(
      isBlocked: false,
      sourceAvailable: sourceAvailable,
      statusMessage: sourceAvailable
          ? '✅ لا توجد أخبار قوية مؤثرة خلال النافذة الحالية.'
          : 'ℹ️ درع الأخبار جاهز (وضع عدم الاتصال/تقييد المصدر).',
    );
  }

  /// Fetch weekly high-impact economic calendar (with 15m cache & non-blocking fallback)
  Future<NewsShieldStatus> checkEconomicNewsShield({
    required bool enabled,
    DateTime? nowUtc,
  }) async {
    final targetTime = (nowUtc ?? DateTime.now()).toUtc();
    if (!enabled) {
      return evaluateEvents(
        events: const [],
        nowUtc: targetTime,
        enabled: false,
      );
    }

    bool sourceOk = true;
    final shouldRefresh = _lastFetchUtc == null ||
        targetTime.difference(_lastFetchUtc!).inMinutes >= 15;

    if (shouldRefresh) {
      try {
        final uri = Uri.parse(
          'https://nfs.faireconomy.media/ff_calendar_thisweek.json',
        );
        final response = await _client.get(uri).timeout(const Duration(seconds: 6));
        if (response.statusCode == 200) {
          final rawList = jsonDecode(response.body) as List<dynamic>;
          final parsed = <EconomicNewsEvent>[];
          for (final item in rawList) {
            if (item is! Map<String, dynamic>) continue;
            final dateStr = item['date']?.toString() ?? '';
            final dt = DateTime.tryParse(dateStr)?.toUtc();
            if (dt == null) continue;
            parsed.add(EconomicNewsEvent(
              title: item['title']?.toString() ?? 'Economic Event',
              country: item['country']?.toString() ?? 'USD',
              impact: item['impact']?.toString() ?? 'Low',
              dateUtc: dt,
            ));
          }
          _cachedEvents = parsed;
          _lastFetchUtc = targetTime;
        } else {
          sourceOk = _cachedEvents.isNotEmpty;
        }
      } catch (_) {
        sourceOk = _cachedEvents.isNotEmpty;
      }
    }

    return evaluateEvents(
      events: _cachedEvents,
      nowUtc: targetTime,
      enabled: enabled,
      sourceAvailable: sourceOk,
    );
  }
}
