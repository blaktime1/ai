import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ai_analysis_result.dart';
import '../models/candle_data.dart';

class SniperSignalRecord {
  final String id;
  final String symbol;
  final String timeframe;
  final String direction; // BUY | SELL
  final String grade; // A+ | A | B
  final int confluenceCount;
  final double rvol;
  final String marketRegime;
  final double entryPrice;
  final double stopLoss;
  final double tp1;
  final double tp2;
  final double tp3;
  final int createdAtMs;
  final String status; // OPEN | WIN_TP1 | WIN_TP2 | LOSS
  final int? resolvedAtMs;
  final String strategySummary;
  final String marketStudy;

  const SniperSignalRecord({
    required this.id,
    required this.symbol,
    required this.timeframe,
    required this.direction,
    required this.grade,
    required this.confluenceCount,
    required this.rvol,
    required this.marketRegime,
    required this.entryPrice,
    required this.stopLoss,
    required this.tp1,
    required this.tp2,
    required this.tp3,
    required this.createdAtMs,
    this.status = 'OPEN',
    this.resolvedAtMs,
    this.strategySummary = '',
    this.marketStudy = '',
  });

  bool get isWin => status == 'WIN_TP1' || status == 'WIN_TP2';
  bool get isLoss => status == 'LOSS';
  bool get isOpen => status == 'OPEN';

  SniperSignalRecord copyWith({
    String? status,
    int? resolvedAtMs,
  }) {
    return SniperSignalRecord(
      id: id,
      symbol: symbol,
      timeframe: timeframe,
      direction: direction,
      grade: grade,
      confluenceCount: confluenceCount,
      rvol: rvol,
      marketRegime: marketRegime,
      entryPrice: entryPrice,
      stopLoss: stopLoss,
      tp1: tp1,
      tp2: tp2,
      tp3: tp3,
      createdAtMs: createdAtMs,
      status: status ?? this.status,
      resolvedAtMs: resolvedAtMs ?? this.resolvedAtMs,
      strategySummary: strategySummary,
      marketStudy: marketStudy,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'symbol': symbol,
        'timeframe': timeframe,
        'direction': direction,
        'grade': grade,
        'confluenceCount': confluenceCount,
        'rvol': rvol,
        'marketRegime': marketRegime,
        'entryPrice': entryPrice,
        'stopLoss': stopLoss,
        'tp1': tp1,
        'tp2': tp2,
        'tp3': tp3,
        'createdAtMs': createdAtMs,
        'status': status,
        'resolvedAtMs': resolvedAtMs,
        'strategySummary': strategySummary,
        'marketStudy': marketStudy,
      };

  factory SniperSignalRecord.fromJson(Map<String, dynamic> json) {
    return SniperSignalRecord(
      id: json['id']?.toString() ?? '',
      symbol: json['symbol']?.toString() ?? '',
      timeframe: json['timeframe']?.toString() ?? '5m',
      direction: json['direction']?.toString() ?? 'BUY',
      grade: json['grade']?.toString() ?? 'A',
      confluenceCount: (json['confluenceCount'] as num?)?.toInt() ?? 0,
      rvol: (json['rvol'] as num?)?.toDouble() ?? 1.0,
      marketRegime: json['marketRegime']?.toString() ?? '',
      entryPrice: (json['entryPrice'] as num?)?.toDouble() ?? 0.0,
      stopLoss: (json['stopLoss'] as num?)?.toDouble() ?? 0.0,
      tp1: (json['tp1'] as num?)?.toDouble() ?? 0.0,
      tp2: (json['tp2'] as num?)?.toDouble() ?? 0.0,
      tp3: (json['tp3'] as num?)?.toDouble() ?? 0.0,
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? 0,
      status: json['status']?.toString() ?? 'OPEN',
      resolvedAtMs: (json['resolvedAtMs'] as num?)?.toInt(),
      strategySummary: json['strategySummary']?.toString() ?? '',
      marketStudy: json['marketStudy']?.toString() ?? '',
    );
  }
}

class SniperJournalService {
  static const String _storageKey = 'sniper_journal_v1';
  static List<SniperSignalRecord> _memory = [];
  static bool _loaded = false;

  Future<SharedPreferences?> _getPrefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  Future<List<SniperSignalRecord>> getRecords() async {
    if (_loaded) return List.unmodifiable(_memory.reversed);
    final prefs = await _getPrefs();
    final raw = prefs?.getString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List<dynamic>;
        _memory = list
            .map((e) => SniperSignalRecord.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {
        _memory = [];
      }
    }
    _loaded = true;
    return List.unmodifiable(_memory.reversed);
  }

  Future<void> _persist() async {
    if (_memory.length > 80) {
      _memory = _memory.sublist(_memory.length - 80);
    }
    _loaded = true;
    final prefs = await _getPrefs();
    await prefs?.setString(
      _storageKey,
      jsonEncode(_memory.map((e) => e.toJson()).toList()),
    );
  }

  /// Record a Sniper BUY/SELL setup (deduplicated per symbol+timeframe within 15 mins)
  Future<void> recordAnalysis(
    AiAnalysisResult result, {
    int? customTimestampMs,
  }) async {
    final p = result.primarySignal;
    if (p.isWait) return;

    await getRecords();
    final details = result.scalpDetails;
    final cleanSym = result.symbol.toUpperCase().replaceAll('/', '').trim();
    final tf = details?.timeframe ?? '5m';
    final nowMs = customTimestampMs ?? DateTime.now().millisecondsSinceEpoch;

    final duplicate = _memory.any(
      (r) =>
          r.symbol == cleanSym &&
          r.timeframe == tf &&
          r.direction == p.direction &&
          r.status == 'OPEN' &&
          (nowMs - r.createdAtMs).abs() < 15 * 60 * 1000,
    );
    if (duplicate) return;

    final rec = SniperSignalRecord(
      id: 'SNP_${cleanSym}_${tf}_$nowMs',
      symbol: cleanSym,
      timeframe: tf,
      direction: p.direction,
      grade: (details?.sniperGrade.isNotEmpty == true) ? details!.sniperGrade : 'A',
      confluenceCount: details?.confluenceCount ?? 2,
      rvol: details?.rvol ?? 1.0,
      marketRegime: details?.marketRegime ?? '',
      entryPrice: p.entryFrom,
      stopLoss: p.stopLoss,
      tp1: p.takeProfits.isNotEmpty ? p.takeProfits[0] : p.entryFrom,
      tp2: p.takeProfits.length > 1 ? p.takeProfits[1] : p.entryFrom,
      tp3: p.takeProfits.length > 2 ? p.takeProfits[2] : p.entryFrom,
      createdAtMs: nowMs,
      strategySummary: p.setupDescription,
      marketStudy: details?.marketStudy ?? '',
    );

    _memory.add(rec);
    await _persist();
  }

  /// Evaluate OPEN Sniper records against newer market candles
  Future<int> autoEvaluateOpenRecords(
    String symbol,
    List<CandleData> liveCandles,
  ) async {
    if (liveCandles.isEmpty) return 0;
    await getRecords();
    final cleanSym = symbol.toUpperCase().replaceAll('/', '').trim();
    int resolved = 0;

    for (int i = 0; i < _memory.length; i++) {
      final rec = _memory[i];
      if (!rec.isOpen || rec.symbol != cleanSym) continue;

      final after = liveCandles.where((c) => c.openTime >= rec.createdAtMs).toList();
      if (after.isEmpty) continue;

      final isBuy = rec.direction.toUpperCase() == 'BUY';
      bool hitTp1 = false;
      String? finalStatus;

      for (final c in after) {
        if (isBuy) {
          if (c.low <= rec.stopLoss) {
            finalStatus = hitTp1 ? 'WIN_TP1' : 'LOSS';
            break;
          }
          if (c.high >= rec.tp2) {
            finalStatus = 'WIN_TP2';
            break;
          }
          if (c.high >= rec.tp1) {
            hitTp1 = true;
          }
        } else {
          if (c.high >= rec.stopLoss) {
            finalStatus = hitTp1 ? 'WIN_TP1' : 'LOSS';
            break;
          }
          if (c.low <= rec.tp2) {
            finalStatus = 'WIN_TP2';
            break;
          }
          if (c.low <= rec.tp1) {
            hitTp1 = true;
          }
        }
      }

      if (finalStatus != null) {
        _memory[i] = rec.copyWith(
          status: finalStatus,
          resolvedAtMs: DateTime.now().millisecondsSinceEpoch,
        );
        resolved++;
      }
    }

    if (resolved > 0) {
      await _persist();
    }
    return resolved;
  }

  Future<Map<String, dynamic>> getStats() async {
    await getRecords();
    final total = _memory.length;
    final openCnt = _memory.where((r) => r.isOpen).length;
    final wins = _memory.where((r) => r.isWin).length;
    final losses = _memory.where((r) => r.isLoss).length;
    final decided = wins + losses;
    final winRate = decided > 0 ? (wins / decided) * 100.0 : 0.0;
    final aPlusCount = _memory.where((r) => r.grade == 'A+').length;

    return {
      'total': total,
      'open': openCnt,
      'wins': wins,
      'losses': losses,
      'winRate': winRate,
      'aPlusCount': aPlusCount,
    };
  }

  Future<void> clearAll() async {
    _memory.clear();
    _loaded = true;
    final prefs = await _getPrefs();
    await prefs?.remove(_storageKey);
  }

  static void resetInMemoryForTest() {
    _memory.clear();
    _loaded = false;
  }
}
