import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/candle_data.dart';
import '../models/learning_models.dart';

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

  // In-memory cache & fallback (ensures fast reads and testability even without platform channel)
  static final Map<String, AdaptiveWeights> _memoryWeights = {};
  static List<RecordedTradePrediction> _memoryJournal = [];
  static bool _journalLoaded = false;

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

    const defaultWeights = AdaptiveWeights();
    _memoryWeights[key] = defaultWeights;
    return defaultWeights;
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

  /// Helper for unit testing to clear in-memory caches cleanly
  static void resetInMemoryForTest() {
    _memoryWeights.clear();
    _memoryJournal.clear();
    _journalLoaded = false;
  }
}
