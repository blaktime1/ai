import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/candle_data.dart';
import '../models/learning_models.dart';

class BrainImportResult {
  final bool ok;
  final String message;
  final int importedProfiles;
  final int importedTrades;

  const BrainImportResult({
    required this.ok,
    required this.message,
    this.importedProfiles = 0,
    this.importedTrades = 0,
  });
}

class LearningResolutionOutcome {
  final AdaptiveWeights updatedWeights;
  final int newlyResolvedCount;
  final int newlyWon;
  final int newlyLost;

  const LearningResolutionOutcome({
    required this.updatedWeights,
    required this.newlyResolvedCount,
    required this.newlyWon,
    required this.newlyLost,
  });
}

class AdaptiveLearningService {
  static const String _weightsKeyPrefix = 'adaptive_weights_v1_';
  static const String _journalKey = 'adaptive_trade_journal_v1';
  static const String brainSchema = 'ai_tradex_brain_v1';

  // In-memory cache & fallback (ensures fast reads and testability even without platform channel)
  static final Map<String, AdaptiveWeights> _memoryWeights = {};
  static List<RecordedTradePrediction> _memoryJournal = [];
  static bool _journalLoaded = false;
  static Map<String, AdaptiveWeights>? _assetSeedCache;

  /// Synchronous built-in baseline priors so fresh installs never start uncalibrated
  static AdaptiveWeights _builtInPriorFor(String profileKey) {
    if (_assetSeedCache != null && _assetSeedCache!.containsKey(profileKey)) {
      return _assetSeedCache![profileKey]!;
    }
    switch (profileKey) {
      case 'XAUUSD:scalp_5m':
        return const AdaptiveWeights(
          trendMtfWeight: 1.38,
          smcStructureWeight: 1.32,
          momentumWeight: 0.90,
          volumeFlowWeight: 1.18,
          liquiditySweepWeight: 1.35,
          macroWeight: 1.15,
          learnedNotes: [
            '🏛️ معرفة مدمجة للذهب 5m: أولوية لاصطياد السيولة وتوافق DXY وتجنب التذبذب العرضي.',
          ],
        );
      case 'XAUUSD:scalp_1m':
        return const AdaptiveWeights(
          trendMtfWeight: 1.35,
          smcStructureWeight: 1.25,
          momentumWeight: 0.85,
          volumeFlowWeight: 1.25,
          liquiditySweepWeight: 1.40,
          macroWeight: 1.10,
          learnedNotes: [
            '⚡ معرفة مدمجة للذهب 1m: تشديد فلتر السبريد والتركيز على ارتدادات VWAP وقت جلسة لندن/نيويورك.',
          ],
        );
      case 'XAUUSD:15m':
        return const AdaptiveWeights(
          trendMtfWeight: 1.30,
          smcStructureWeight: 1.28,
          momentumWeight: 0.92,
          volumeFlowWeight: 1.10,
          liquiditySweepWeight: 1.25,
          macroWeight: 1.12,
          learnedNotes: [
            '📊 معرفة مدمجة للذهب 15m: احترام كتل الأوامر Order Blocks وعلاقة الذهب العكسية مع الدولار.',
          ],
        );
      case 'BTCUSDT:scalp_5m':
        return const AdaptiveWeights(
          trendMtfWeight: 1.32,
          smcStructureWeight: 1.18,
          momentumWeight: 1.05,
          volumeFlowWeight: 1.28,
          liquiditySweepWeight: 1.25,
          macroWeight: 0.70,
          learnedNotes: [
            '₿ معرفة مدمجة للبيتكوين 5m: الاعتماد على عدم توازن دفتر الأوامر والـ Bollinger Squeeze.',
          ],
        );
      case 'BTCUSDT:15m':
        return const AdaptiveWeights(
          trendMtfWeight: 1.30,
          smcStructureWeight: 1.22,
          momentumWeight: 1.02,
          volumeFlowWeight: 1.24,
          liquiditySweepWeight: 1.20,
          macroWeight: 0.75,
          learnedNotes: [
            '₿ معرفة مدمجة للبيتكوين 15m: متابعة توافق 1H/4H وجدران السيولة.',
          ],
        );
      case 'EURUSD:scalp_5m':
        return const AdaptiveWeights(
          trendMtfWeight: 1.34,
          smcStructureWeight: 1.24,
          momentumWeight: 0.88,
          volumeFlowWeight: 1.05,
          liquiditySweepWeight: 1.30,
          macroWeight: 1.28,
          learnedNotes: [
            '💶 معرفة مدمجة لليورو 5m: حساسية عالية لاتجاه مؤشر الدولار DXY وجلسة لندن.',
          ],
        );
      default:
        return const AdaptiveWeights();
    }
  }

  /// Preload bundled asset brain seed once (non-fatal in pure unit tests)
  static Future<void> ensureBundledSeedLoaded() async {
    if (_assetSeedCache != null) return;
    try {
      final raw = await rootBundle.loadString('assets/quant_brain_seed.json');
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final wMap = (decoded['weights'] as Map<String, dynamic>?) ?? {};
      final parsed = <String, AdaptiveWeights>{};
      wMap.forEach((k, v) {
        if (v is Map<String, dynamic>) {
          parsed[k] = AdaptiveWeights.fromJson(v);
        }
      });
      _assetSeedCache = parsed;
    } catch (_) {
      _assetSeedCache = {};
    }
  }

  String _profileKey(String symbol, String timeframe) {
    final cleanSym = symbol.toUpperCase().replaceAll('/', '').trim();
    final cleanTf = timeframe.toLowerCase().trim();
    return '$cleanSym:$cleanTf';
  }

  Future<SharedPreferences?> _getPrefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  Future<AdaptiveWeights> getWeights(String symbol, String timeframe) async {
    await ensureBundledSeedLoaded();
    final key = _profileKey(symbol, timeframe);
    if (_memoryWeights.containsKey(key)) {
      return _memoryWeights[key]!;
    }

    final prefs = await _getPrefs();
    final raw = prefs?.getString('$_weightsKeyPrefix$key');
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final w = AdaptiveWeights.fromJson(decoded);
        _memoryWeights[key] = w;
        return w;
      } catch (_) {}
    }

    final starterWeights = _builtInPriorFor(key);
    _memoryWeights[key] = starterWeights;
    return starterWeights;
  }

  Future<void> saveWeights(String symbol, String timeframe, AdaptiveWeights weights) async {
    final key = _profileKey(symbol, timeframe);
    _memoryWeights[key] = weights;
    final prefs = await _getPrefs();
    await prefs?.setString('$_weightsKeyPrefix$key', jsonEncode(weights.toJson()));
  }

  Future<List<RecordedTradePrediction>> getJournal() async {
    if (_journalLoaded) return List.unmodifiable(_memoryJournal);
    final prefs = await _getPrefs();
    final raw = prefs?.getString(_journalKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List<dynamic>;
        _memoryJournal = list
            .map((e) => RecordedTradePrediction.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {
        _memoryJournal = [];
      }
    }
    _journalLoaded = true;
    return List.unmodifiable(_memoryJournal);
  }

  Future<void> _saveJournal(List<RecordedTradePrediction> journal) async {
    // Keep last 80 records max
    final trimmed = journal.length > 80 ? journal.sublist(journal.length - 80) : journal;
    _memoryJournal = List.from(trimmed);
    _journalLoaded = true;
    final prefs = await _getPrefs();
    await prefs?.setString(_journalKey, jsonEncode(trimmed.map((e) => e.toJson()).toList()));
  }

  /// Auto-evaluate pending OPEN predictions for [symbol] against newly fetched market candles
  /// and update the AdaptiveWeights from Wins and Losses!
  Future<LearningResolutionOutcome> autoResolvePendingTrades({
    required String symbol,
    required String timeframe,
    required List<CandleData> liveCandles,
  }) async {
    final cleanSym = symbol.toUpperCase().replaceAll('/', '').trim();
    AdaptiveWeights weights = await getWeights(cleanSym, timeframe);
    if (liveCandles.isEmpty) {
      return LearningResolutionOutcome(
        updatedWeights: weights,
        newlyResolvedCount: 0,
        newlyWon: 0,
        newlyLost: 0,
      );
    }

    final journal = List<RecordedTradePrediction>.from(await getJournal());
    int resolvedCount = 0;
    int wonCount = 0;
    int lostCount = 0;
    bool changed = false;

    for (int idx = 0; idx < journal.length; idx++) {
      final pred = journal[idx];
      if (pred.status != 'OPEN') continue;
      if (pred.symbol.toUpperCase().replaceAll('/', '').trim() != cleanSym) continue;

      // Scan candles occurring at or after prediction creation time
      final subsequentCandles = liveCandles.where((c) => c.openTime >= pred.createdAtMs).toList();
      if (subsequentCandles.isEmpty) continue;

      final isBuy = pred.direction.toUpperCase() == 'BUY';
      String? outcomeStatus;
      String? failNote;

      for (final c in subsequentCandles) {
        if (isBuy) {
          if (c.low <= pred.stopLoss) {
            outcomeStatus = 'LOSS';
            failNote = 'تم ضرب وقف الخسارة (${pred.stopLoss.toStringAsFixed(2)}) لصفقة شراء سابقة.';
            break;
          } else if (c.high >= pred.takeProfit1) {
            outcomeStatus = 'WIN';
            break;
          }
        } else {
          if (c.high >= pred.stopLoss) {
            outcomeStatus = 'LOSS';
            failNote = 'تم ضرب وقف الخسارة (${pred.stopLoss.toStringAsFixed(2)}) لصفقة بيع سابقة.';
            break;
          } else if (c.low <= pred.takeProfit1) {
            outcomeStatus = 'WIN';
            break;
          }
        }
      }

      if (outcomeStatus != null) {
        changed = true;
        resolvedCount++;
        final isWin = outcomeStatus == 'WIN';
        if (isWin) {
          wonCount++;
        } else {
          lostCount++;
        }

        journal[idx] = pred.copyWith(
          status: outcomeStatus,
          resolvedAtMs: DateTime.now().millisecondsSinceEpoch,
          failureReason: failNote,
        );

        // Apply Online Multiplicative Weight Adaptation for this symbol+timeframe
        final targetWeights = await getWeights(cleanSym, pred.timeframe);
        final updated = _reinforceWeights(
          current: targetWeights,
          prediction: pred,
          isWin: isWin,
        );
        await saveWeights(cleanSym, pred.timeframe, updated);

        if (pred.timeframe.toLowerCase().trim() == timeframe.toLowerCase().trim()) {
          weights = updated;
        }
      }
    }

    if (changed) {
      await _saveJournal(journal);
      weights = await getWeights(cleanSym, timeframe);
    }

    return LearningResolutionOutcome(
      updatedWeights: weights,
      newlyResolvedCount: resolvedCount,
      newlyWon: wonCount,
      newlyLost: lostCount,
    );
  }

  AdaptiveWeights _reinforceWeights({
    required AdaptiveWeights current,
    required RecordedTradePrediction prediction,
    required bool isWin,
  }) {
    final isBuy = prediction.direction.toUpperCase() == 'BUY';
    final scores = prediction.factorScores;

    double adjust(double oldWeight, String factorKey) {
      final fScore = scores[factorKey] ?? 0.0;
      if (fScore.abs() < 0.08) return oldWeight; // Factor was neutral, leave untouched

      final agreedWithTrade = (isBuy && fScore > 0) || (!isBuy && fScore < 0);
      double next = oldWeight;

      if (isWin) {
        next = agreedWithTrade ? oldWeight * 1.09 : oldWeight * 0.96;
      } else {
        // Penalize factors that misled us, reward factors that warned against the bad trade
        next = agreedWithTrade ? oldWeight * 0.84 : oldWeight * 1.07;
      }
      return next.clamp(0.30, 2.50);
    }

    final newTrendW = adjust(current.trendMtfWeight, 'trendMtf');
    final newSmcW = adjust(current.smcStructureWeight, 'smcStructure');
    final newMomW = adjust(current.momentumWeight, 'momentum');
    final newVolW = adjust(current.volumeFlowWeight, 'volumeFlow');
    final newSweepW = adjust(current.liquiditySweepWeight, 'liquiditySweep');
    final newMacroW = adjust(current.macroWeight, 'macro');

    // Identify strongest contributing factor for the lesson note
    String strongestFactor = 'trendMtf';
    double maxAbs = 0.0;
    scores.forEach((k, v) {
      final agreed = (isBuy && v > 0) || (!isBuy && v < 0);
      if (agreed && v.abs() > maxAbs) {
        maxAbs = v.abs();
        strongestFactor = k;
      }
    });

    final factorLabel = _arabicFactorName(strongestFactor);
    final note = isWin
        ? '✅ نجاح ${prediction.direction} @ ${prediction.entryPrice.toStringAsFixed(2)}: تعزيز وزن ($factorLabel).'
        : '⚠️ خطأ ${prediction.direction} @ ${prediction.entryPrice.toStringAsFixed(2)}: خفض وزن ($factorLabel) لتفادي تكرار الخسارة.';

    final updatedNotes = [note, ...current.learnedNotes];
    if (updatedNotes.length > 8) {
      updatedNotes.removeRange(8, updatedNotes.length);
    }

    return current.copyWith(
      trendMtfWeight: newTrendW,
      smcStructureWeight: newSmcW,
      momentumWeight: newMomW,
      volumeFlowWeight: newVolW,
      liquiditySweepWeight: newSweepW,
      macroWeight: newMacroW,
      totalTrades: current.totalTrades + 1,
      wins: current.wins + (isWin ? 1 : 0),
      losses: current.losses + (isWin ? 0 : 1),
      learnedNotes: updatedNotes,
    );
  }

  String _arabicFactorName(String key) {
    switch (key) {
      case 'trendMtf':
        return 'توافق الأطر الزمنية';
      case 'smcStructure':
        return 'كتل الأوامر والهيكل SMC';
      case 'momentum':
        return 'الزخم RSI/MACD';
      case 'volumeFlow':
        return 'السيولة ودفتر الأوامر';
      case 'liquiditySweep':
        return 'مصائد السيولة';
      case 'macro':
        return 'مؤشر الدولار DXY';
      default:
        return key;
    }
  }

  /// Record a new BUY/SELL prediction so the app can evaluate it against real candles later
  Future<void> recordPrediction({
    required String symbol,
    required String timeframe,
    required String direction,
    required double entryPrice,
    required double stopLoss,
    required double takeProfit1,
    required double takeProfit2,
    required Map<String, double> factorScores,
    int? customTimestampMs,
  }) async {
    final upperDir = direction.toUpperCase();
    if (upperDir != 'BUY' && upperDir != 'SELL') return; // Never record WAIT as an active trade

    final cleanSym = symbol.toUpperCase().replaceAll('/', '').trim();
    final nowMs = customTimestampMs ?? DateTime.now().millisecondsSinceEpoch;
    final journal = List<RecordedTradePrediction>.from(await getJournal());

    // Prevent duplicate open predictions for the same symbol & timeframe within 30 minutes
    final hasRecentDuplicate = journal.any((p) =>
        p.symbol == cleanSym &&
        p.timeframe == timeframe &&
        p.status == 'OPEN' &&
        (nowMs - p.createdAtMs).abs() < 30 * 60 * 1000);

    if (hasRecentDuplicate) return;

    journal.add(RecordedTradePrediction(
      id: '${cleanSym}_${timeframe}_$nowMs',
      symbol: cleanSym,
      timeframe: timeframe,
      direction: upperDir,
      entryPrice: entryPrice,
      stopLoss: stopLoss,
      takeProfit1: takeProfit1,
      takeProfit2: takeProfit2,
      createdAtMs: nowMs,
      factorScores: factorScores,
      status: 'OPEN',
    ));

    await _saveJournal(journal);
  }

  /// Build adaptive memory context string to inject into GPT-4o / Gemini prompts
  Future<String> buildAdaptiveMemoryPrompt(String symbol, String timeframe) async {
    final w = await getWeights(symbol, timeframe);
    if (w.totalTrades == 0) {
      return 'سجل التعلم الذاتي لهذا الزوج ($symbol - $timeframe): لا توجد صفقات مقيمة سابقة بعد (مرحلة التأسيس الأولي).';
    }

    final notesStr = w.learnedNotes.take(3).join('\n- ');
    return '''
🧠 ذاكرة التعلم الذاتي للنظام على ($symbol - $timeframe):
- الصفقات المحققة ذاتياً: ${w.totalTrades} (نجاح: ${w.wins} | فشل: ${w.losses} | نسبة النجاح: ${w.winRate.toStringAsFixed(1)}%)
- الأوزان الحالية بعد التعديل التلقائي: توافق الأطر=${w.trendMtfWeight.toStringAsFixed(2)}, SMC=${w.smcStructureWeight.toStringAsFixed(2)}, الزخم=${w.momentumWeight.toStringAsFixed(2)}, السيولة=${w.volumeFlowWeight.toStringAsFixed(2)}, المصائد=${w.liquiditySweepWeight.toStringAsFixed(2)}
- أحدث الدروس المستفادة من السوق الحقيقي:
- $notesStr
''';
  }

  /// Export complete learned weights & trade journal to a shareable JSON Brain file
  Future<String> exportBrainJson({bool pretty = true}) async {
    await ensureBundledSeedLoaded();
    final journal = await getJournal();
    final Map<String, AdaptiveWeights> collected = {};

    // Seed baseline profiles + in-memory learned weights
    if (_assetSeedCache != null) {
      collected.addAll(_assetSeedCache!);
    }
    collected.addAll(_memoryWeights);

    // Pull all persisted weight profiles from SharedPreferences
    final prefs = await _getPrefs();
    if (prefs != null) {
      for (final fullKey in prefs.getKeys()) {
        if (fullKey.startsWith(_weightsKeyPrefix)) {
          final profileKey = fullKey.substring(_weightsKeyPrefix.length);
          final raw = prefs.getString(fullKey);
          if (raw != null && raw.isNotEmpty) {
            try {
              collected[profileKey] = AdaptiveWeights.fromJson(
                jsonDecode(raw) as Map<String, dynamic>,
              );
            } catch (_) {}
          }
        }
      }
    }

    final int totalResolved =
        journal.where((j) => j.status == 'WIN' || j.status == 'LOSS').length;

    final payload = {
      'schema': brainSchema,
      'version': 1,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'totalResolvedTrades': totalResolved,
      'weights': collected.map((k, v) => MapEntry(k, v.toJson())),
      'journal': journal.map((e) => e.toJson()).toList(),
    };

    return pretty
        ? const JsonEncoder.withIndent('  ').convert(payload)
        : jsonEncode(payload);
  }

  /// Import & restore (or smart-merge) a shared JSON Brain file
  Future<BrainImportResult> importBrainJson(
    String rawJson, {
    bool merge = true,
  }) async {
    try {
      final decoded = jsonDecode(rawJson.trim());
      if (decoded is! Map<String, dynamic>) {
        return const BrainImportResult(
          ok: false,
          message: 'صيغة الملف غير صالحة (يجب أن يكون كائن JSON).',
        );
      }
      if (decoded['schema'] != brainSchema && !decoded.containsKey('weights')) {
        return const BrainImportResult(
          ok: false,
          message: 'هذا الملف لا يخص ذاكرة AI TRADEX (schema غير مطابق).',
        );
      }

      final prefs = await _getPrefs();
      final rawWeightsMap = (decoded['weights'] as Map<String, dynamic>?) ?? {};
      final rawJournal = (decoded['journal'] as List<dynamic>?) ?? const [];

      if (!merge) {
        _memoryWeights.clear();
        _memoryJournal = [];
        if (prefs != null) {
          for (final k in prefs.getKeys().toList()) {
            if (k.startsWith(_weightsKeyPrefix)) {
              await prefs.remove(k);
            }
          }
        }
      }

      int profileCount = 0;
      for (final entry in rawWeightsMap.entries) {
        if (entry.value is! Map<String, dynamic>) continue;
        final importedW = AdaptiveWeights.fromJson(entry.value as Map<String, dynamic>);
        final parts = entry.key.split(':');
        if (parts.length != 2) continue;

        final sym = parts[0];
        final tf = parts[1];

        if (merge) {
          final existing = await getWeights(sym, tf);
          final totalA = max(1, existing.totalTrades);
          final totalB = max(1, importedW.totalTrades);
          double blend(double a, double b) =>
              (((a * totalA) + (b * totalB)) / (totalA + totalB)).clamp(0.30, 2.50);

          final mergedNotes = <String>{
            ...importedW.learnedNotes,
            ...existing.learnedNotes,
          }.take(8).toList();

          final merged = AdaptiveWeights(
            trendMtfWeight: blend(existing.trendMtfWeight, importedW.trendMtfWeight),
            smcStructureWeight: blend(existing.smcStructureWeight, importedW.smcStructureWeight),
            momentumWeight: blend(existing.momentumWeight, importedW.momentumWeight),
            volumeFlowWeight: blend(existing.volumeFlowWeight, importedW.volumeFlowWeight),
            liquiditySweepWeight: blend(existing.liquiditySweepWeight, importedW.liquiditySweepWeight),
            macroWeight: blend(existing.macroWeight, importedW.macroWeight),
            totalTrades: existing.totalTrades + importedW.totalTrades,
            wins: existing.wins + importedW.wins,
            losses: existing.losses + importedW.losses,
            learnedNotes: mergedNotes,
          );
          await saveWeights(sym, tf, merged);
        } else {
          await saveWeights(sym, tf, importedW);
        }
        profileCount++;
      }

      final existingJournal = merge
          ? List<RecordedTradePrediction>.from(await getJournal())
          : <RecordedTradePrediction>[];
      final existingIds = existingJournal.map((e) => e.id).toSet();
      int addedTrades = 0;

      for (final item in rawJournal) {
        if (item is! Map<String, dynamic>) continue;
        final pred = RecordedTradePrediction.fromJson(item);
        if (!existingIds.contains(pred.id)) {
          existingJournal.add(pred);
          existingIds.add(pred.id);
          addedTrades++;
        }
      }

      existingJournal.sort((a, b) => a.createdAtMs.compareTo(b.createdAtMs));
      await _saveJournal(existingJournal);

      return BrainImportResult(
        ok: true,
        message: merge
            ? '✅ تم دمج $profileCount ملف أوزان و$addedTrades صفقة خبرة بنجاح.'
            : '✅ تم استعادة $profileCount ملف أوزان و$addedTrades صفقة بالكامل.',
        importedProfiles: profileCount,
        importedTrades: addedTrades,
      );
    } catch (e) {
      return BrainImportResult(
        ok: false,
        message: 'تعذر قراءة ملف الذكاء: $e',
      );
    }
  }

  /// Live summary stats of stored + seeded knowledge
  Future<Map<String, dynamic>> getBrainSummary() async {
    final journal = await getJournal();
    final raw = await exportBrainJson(pretty: false);
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final weightsCount = (decoded['weights'] as Map<String, dynamic>?)?.length ?? 0;
    final resolved = journal.where((j) => j.status == 'WIN' || j.status == 'LOSS').toList();
    final wins = resolved.where((j) => j.status == 'WIN').length;
    return {
      'profilesCount': weightsCount,
      'journalCount': journal.length,
      'resolvedCount': resolved.length,
      'wins': wins,
      'losses': resolved.length - wins,
    };
  }

  /// Helper for unit testing to clear in-memory caches cleanly
  static void resetInMemoryForTest() {
    _memoryWeights.clear();
    _memoryJournal.clear();
    _journalLoaded = false;
    _assetSeedCache = {};
  }
}
