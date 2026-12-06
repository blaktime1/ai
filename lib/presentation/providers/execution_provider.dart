import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/models/ai_analysis_result.dart';
import '../../data/models/execution_models.dart';
import '../../data/services/ai_trading_service.dart';
import '../../data/services/market_data_service.dart';
import '../../data/services/mt5_execution_service.dart';

class ExecutionProvider extends ChangeNotifier {
  static const String _configKey = 'mt5_bot_config_v1';
  static const String _positionsKey = 'mt5_managed_positions_v1';
  static const String _balanceKey = 'mt5_paper_balance_v1';
  static const String _dailyPnlKey = 'mt5_daily_pnl_v1';
  static const String _logsKey = 'mt5_execution_logs_v1';

  final Mt5ExecutionService _mt5Service = Mt5ExecutionService();
  final MarketDataService _marketService = MarketDataService();
  final AiTradingService _aiService = AiTradingService();

  BotConfig _config = const BotConfig();
  double _paperBalance = 10000.0;
  double _dailyPnl = 0.0;
  AccountSnapshot _accountSnapshot = const AccountSnapshot();
  List<ManagedPosition> _positions = [];
  List<ExecutionLogEntry> _logs = [];
  bool _isBusy = false;
  Timer? _loopTimer;

  BotConfig get config => _config;
  double get paperBalance => _paperBalance;
  double get dailyPnl => _dailyPnl;
  AccountSnapshot get accountSnapshot => _accountSnapshot;
  List<ManagedPosition> get activePositions =>
      _positions.where((p) => p.isOpen || p.isPending).toList();
  List<ManagedPosition> get closedPositions =>
      _positions.where((p) => !p.isOpen && !p.isPending).toList().reversed.toList();
  List<ExecutionLogEntry> get logs => List.unmodifiable(_logs.reversed);
  bool get isBusy => _isBusy;

  double get floatingPnl => activePositions
      .where((p) => p.isOpen)
      .fold(0.0, (sum, p) => sum + p.unrealizedPnl);

  double get currentEquity => _config.mode == ExecutionMode.metaApi && _accountSnapshot.isConnected
      ? _accountSnapshot.equity
      : (_paperBalance + floatingPnl);

  ExecutionProvider() {
    _loadState();
  }

  Future<SharedPreferences?> _getPrefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadState() async {
    final prefs = await _getPrefs();
    if (prefs == null) return;

    final rawCfg = prefs.getString(_configKey);
    if (rawCfg != null) {
      try {
        _config = BotConfig.fromJson(jsonDecode(rawCfg) as Map<String, dynamic>);
      } catch (_) {}
    }

    _paperBalance = prefs.getDouble(_balanceKey) ?? 10000.0;
    _dailyPnl = prefs.getDouble(_dailyPnlKey) ?? 0.0;

    final rawPos = prefs.getString(_positionsKey);
    if (rawPos != null) {
      try {
        final list = jsonDecode(rawPos) as List<dynamic>;
        _positions = list
            .map((e) => ManagedPosition.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    final rawLogs = prefs.getString(_logsKey);
    if (rawLogs != null) {
      try {
        final list = jsonDecode(rawLogs) as List<dynamic>;
        _logs = list
            .map((e) => ExecutionLogEntry.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    await refreshAccountSnapshot();
    if (_config.isAutoEnabled) {
      _startLoop();
    }
    notifyListeners();
  }

  Future<void> _saveState() async {
    final prefs = await _getPrefs();
    if (prefs == null) return;
    await prefs.setString(_configKey, jsonEncode(_config.toJson()));
    await prefs.setDouble(_balanceKey, _paperBalance);
    await prefs.setDouble(_dailyPnlKey, _dailyPnl);

    final trimmedPos = _positions.length > 60
        ? _positions.sublist(_positions.length - 60)
        : _positions;
    _positions = trimmedPos;
    await prefs.setString(
      _positionsKey,
      jsonEncode(trimmedPos.map((e) => e.toJson()).toList()),
    );

    final trimmedLogs = _logs.length > 60 ? _logs.sublist(_logs.length - 60) : _logs;
    _logs = trimmedLogs;
    await prefs.setString(
      _logsKey,
      jsonEncode(trimmedLogs.map((e) => e.toJson()).toList()),
    );
  }

  void _addLog(String type, String message) {
    _logs.add(ExecutionLogEntry(
      timestampMs: DateTime.now().millisecondsSinceEpoch,
      type: type,
      message: message,
    ));
  }

  Future<void> updateConfig(BotConfig newConfig) async {
    final wasRunning = _config.isAutoEnabled;
    _config = newConfig;
    await refreshAccountSnapshot();
    await _saveState();

    if (!wasRunning && _config.isAutoEnabled) {
      _startLoop();
    } else if (wasRunning && !_config.isAutoEnabled) {
      _stopLoop();
    }
    notifyListeners();
  }

  Future<void> refreshAccountSnapshot() async {
    if (_config.mode == ExecutionMode.metaApi) {
      _accountSnapshot = await _mt5Service.fetchMetaApiAccountInfo(_config);
    } else if (_config.mode == ExecutionMode.mq5Bridge) {
      _accountSnapshot = AccountSnapshot(
        balance: _paperBalance,
        equity: _paperBalance + floatingPnl,
        dailyPnl: _dailyPnl,
        isConnected: _config.bridgeWebhookUrl.trim().isNotEmpty,
        statusMessage: _config.bridgeWebhookUrl.trim().isNotEmpty
            ? 'جاهز للإرسال لجسر MT5 (.mq5)'
            : 'أدخل رابط الجسر المحلي/السحابي لإرسال الأوامر لـ MT5',
      );
    } else {
      _accountSnapshot = AccountSnapshot(
        balance: _paperBalance,
        equity: _paperBalance + floatingPnl,
        dailyPnl: _dailyPnl,
        isConnected: true,
        statusMessage: 'محفظة محاكاة MT5 المحلية نشطة',
      );
    }
    notifyListeners();
  }

  Future<void> toggleAutoBot(bool enable) async {
    if (enable && !_config.acceptedLocalResponsibility) {
      _addLog('ALERT', 'يجب الموافقة على إقرار التشغيل المحلي قبل تفعيل التداول التلقائي.');
      await _saveState();
      notifyListeners();
      return;
    }

    _config = _config.copyWith(isAutoEnabled: enable);
    if (enable) {
      _addLog('INFO', '🚀 تشغيل البوت التلقائي على ${_config.symbol} (${_config.timeframe}) - وضع ${_config.mode.name}.');
      _startLoop();
      runCycleNow();
    } else {
      _addLog('INFO', '⏸️ تم إيقاف حلقة التداول التلقائي.');
      _stopLoop();
    }
    await _saveState();
    notifyListeners();
  }

  void _startLoop() {
    _loopTimer?.cancel();
    _loopTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      runCycleNow();
    });
  }

  void _stopLoop() {
    _loopTimer?.cancel();
    _loopTimer = null;
  }

  /// Single execution & management cycle
  Future<void> runCycleNow({String apiKey = ''}) async {
    if (_isBusy) return;
    _isBusy = true;
    notifyListeners();

    try {
      // 1. Check Daily Drawdown Limit
      final maxLossAmt = _paperBalance * (_config.maxDailyLossPercent / 100.0);
      if (_dailyPnl <= -maxLossAmt && _config.isAutoEnabled) {
        _config = _config.copyWith(isAutoEnabled: false);
        _stopLoop();
        _addLog('ALERT', '🛑 تم تفعيل قفل الأمان: تجاوز الحد الأقصى للخسارة اليومية (${_config.maxDailyLossPercent}%).');
        await _saveState();
        _isBusy = false;
        notifyListeners();
        return;
      }

      // 2. Fetch live bundle for active bot symbol
      final bundle = await _marketService.fetchMarketBundle(
        _config.symbol,
        primaryInterval: _config.timeframe,
      );

      if (bundle.primaryCandles.isNotEmpty) {
        final livePrice = bundle.primaryCandles.last.close;
        await evaluatePositionsAtPrice(_config.symbol, livePrice);

        // 3. Analyze market with Scalping/Quant Engine
        final analysis = await _aiService.performDeepChartAnalysis(
          symbol: _config.symbol,
          timeframe: _config.timeframe,
          liveCandles: bundle.primaryCandles,
          htf1hCandles: bundle.htf1hCandles,
          htf4hCandles: bundle.htf4hCandles,
          htf1dCandles: bundle.htf1dCandles,
          orderFlow: bundle.orderFlow,
          dataSourceWarning: bundle.dataSourceWarning,
          apiKey: apiKey,
        );

        final signal = analysis.primarySignal;

        // Cancel opposite pending orders if configured
        if (_config.cancelOppositePending && !signal.isWait) {
          for (final pos in activePositions.where((p) =>
              p.isPending && p.symbol == _config.symbol && p.direction != signal.direction)) {
            await closeOrCancelPosition(pos.id, reason: 'إلغاء أمر معلق بسبب انعكاس الإشارة');
          }
        }

        // Open new trade if auto-enabled, signal actionable, under max limit, and no duplicate
        if (_config.isAutoEnabled && !signal.isWait) {
          final currentOpen = activePositions.length;
          final alreadyHasSame = activePositions.any(
            (p) => p.symbol == _config.symbol && p.direction == signal.direction,
          );
          if (currentOpen < _config.maxOpenPositions && !alreadyHasSame) {
            await executeSignal(analysis);
          }
        }
      }
    } catch (e) {
      _addLog('ERROR', 'خطأ في دورة التنفيذ: $e');
    } finally {
      _isBusy = false;
      await refreshAccountSnapshot();
      await _saveState();
      notifyListeners();
    }
  }

  /// Evaluate active & pending positions against live price (Breakeven, Partial TP1, TP2, SL, Stale Pending)
  Future<void> evaluatePositionsAtPrice(String symbol, double livePrice) async {
    if (livePrice <= 0) return;
    final cleanTarget = symbol.toUpperCase().replaceAll('/', '');
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    for (int i = 0; i < _positions.length; i++) {
      final pos = _positions[i];
      if (pos.symbol.toUpperCase().replaceAll('/', '') != cleanTarget) continue;
      if (!pos.isOpen && !pos.isPending) continue;

      if (pos.isPending) {
        // Expire pending order older than 45 mins
        if (nowMs - pos.openedAtMs > 45 * 60 * 1000) {
          await closeOrCancelPosition(pos.id, reason: 'إلغاء تلقائي لانتهاء مدة الأمر المعلق');
          continue;
        }
        final touched = pos.isBuy
            ? livePrice <= pos.entryPrice
            : livePrice >= pos.entryPrice;
        if (touched) {
          _positions[i] = pos.copyWith(status: 'OPEN', currentPrice: livePrice);
          _addLog('TRADE', '✅ تفعّل الأمر المعلق ${pos.direction} ${pos.symbol} @ ${livePrice.toStringAsFixed(2)}');
        }
        continue;
      }

      // Open Position Management
      final floating = Mt5ExecutionService.calculateFloatingPnl(
        symbol: pos.symbol,
        direction: pos.direction,
        entryPrice: pos.entryPrice,
        livePrice: livePrice,
        lotSize: pos.lotSize,
        isPartialClosed: pos.partialClosed,
      );

      // 1. Check Stop Loss
      final hitSl = pos.isBuy ? livePrice <= pos.stopLoss : livePrice >= pos.stopLoss;
      if (hitSl) {
        final finalPnl = pos.realizedPnl + floating;
        _paperBalance += floating;
        _dailyPnl += floating;
        _positions[i] = pos.copyWith(
          currentPrice: livePrice,
          unrealizedPnl: 0.0,
          realizedPnl: finalPnl,
          status: 'CLOSED',
          closedAtMs: nowMs,
          closeReason: pos.movedToBreakeven ? 'إغلاق على نقطة الدخول (Breakeven)' : 'ضرب وقف الخسارة (SL)',
        );
        _addLog('MANAGE', '🛑 أُغلقت ${pos.direction} ${pos.symbol} عند الوقف (${livePrice.toStringAsFixed(2)}) | الصافي: ${finalPnl.toStringAsFixed(2)}\$');
        continue;
      }

      // 2. Check Final Target TP2
      final hitTp2 = pos.isBuy ? livePrice >= pos.takeProfit2 : livePrice <= pos.takeProfit2;
      if (hitTp2) {
        final finalPnl = pos.realizedPnl + floating;
        _paperBalance += floating;
        _dailyPnl += floating;
        _positions[i] = pos.copyWith(
          currentPrice: livePrice,
          unrealizedPnl: 0.0,
          realizedPnl: finalPnl,
          status: 'CLOSED',
          closedAtMs: nowMs,
          closeReason: 'تحقق الهدف الثاني الكامل (TP2) 🎯',
        );
        _addLog('TRADE', '🎯 هدف كامل TP2! إغلاق ${pos.direction} ${pos.symbol} بربح إجمالي +${finalPnl.toStringAsFixed(2)}\$');
        continue;
      }

      // 3. Check TP1 -> Partial Close 50% + Move SL to Breakeven
      final hitTp1 = pos.isBuy ? livePrice >= pos.takeProfit1 : livePrice <= pos.takeProfit1;
      if (hitTp1 && !pos.partialClosed) {
        final halfProfit = floating * 0.5;
        _paperBalance += halfProfit;
        _dailyPnl += halfProfit;
        double newSl = pos.stopLoss;
        bool movedBe = pos.movedToBreakeven;

        if (_config.moveToBreakevenAtTp1) {
          newSl = pos.entryPrice;
          movedBe = true;
          if (_config.mode == ExecutionMode.metaApi && pos.externalTicketId != null) {
            await _mt5Service.modifyMetaApiPosition(
              config: _config,
              positionId: pos.externalTicketId!,
              newStopLoss: newSl,
              takeProfit: pos.takeProfit2,
            );
          }
        }

        _positions[i] = pos.copyWith(
          currentPrice: livePrice,
          stopLoss: newSl,
          movedToBreakeven: movedBe,
          partialClosed: true,
          realizedPnl: pos.realizedPnl + halfProfit,
          unrealizedPnl: floating * 0.5,
        );
        _addLog('MANAGE', '💰 تحقق TP1 لـ ${pos.symbol}: جني 50% (+${halfProfit.toStringAsFixed(2)}\$) ونقل الوقف لنقطة الدخول.');
        continue;
      }

      _positions[i] = pos.copyWith(
        currentPrice: livePrice,
        unrealizedPnl: floating,
      );
    }
  }

  /// Execute an analyzed AI/Scalp signal in the selected mode (Paper / MetaApi / Bridge)
  Future<bool> executeSignal(AiAnalysisResult analysis) async {
    final p = analysis.primarySignal;
    if (p.isWait) {
      _addLog('ALERT', 'تم تجاهل التنفيذ لأن حالة السوق WAIT (${analysis.symbol}).');
      await _saveState();
      notifyListeners();
      return false;
    }

    final livePrice = analysis.currentPrice > 0 ? analysis.currentPrice : p.entryFrom;
    final isLimit = p.orderType.toUpperCase().contains('LIMIT');
    final entryPrice = isLimit ? p.entryFrom : livePrice;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    String? extTicket;

    if (_config.mode == ExecutionMode.metaApi) {
      final res = await _mt5Service.sendMetaApiTrade(
        config: _config,
        symbol: analysis.symbol,
        direction: p.direction,
        orderType: isLimit ? 'LIMIT' : 'MARKET',
        volume: _config.lotSize,
        entryPrice: entryPrice,
        stopLoss: p.stopLoss,
        takeProfit: p.takeProfits.length > 1 ? p.takeProfits[1] : p.takeProfits[0],
      );
      if (res['ok'] != true) {
        _addLog('ERROR', res['message']?.toString() ?? 'فشل التنفيذ على MetaApi');
        await _saveState();
        notifyListeners();
        return false;
      }
      extTicket = res['ticket']?.toString();
    } else if (_config.mode == ExecutionMode.mq5Bridge) {
      final pipePayload =
          '${p.direction}|${Mt5ExecutionService.toMt5Symbol(analysis.symbol)}|${_config.lotSize}|${p.stopLoss.toStringAsFixed(3)}|${p.takeProfits[0].toStringAsFixed(3)}';
      final res = await _mt5Service.sendBridgeCommand(
        config: _config,
        command: {
          'action': p.direction,
          'symbol': Mt5ExecutionService.toMt5Symbol(analysis.symbol),
          'lot': _config.lotSize,
          'sl': p.stopLoss,
          'tp1': p.takeProfits[0],
          'tp2': p.takeProfits.length > 1 ? p.takeProfits[1] : p.takeProfits[0],
          'pipePayload': pipePayload,
        },
      );
      if (res['ok'] != true) {
        _addLog('ERROR', res['message']?.toString() ?? 'فشل إرسال الأمر للجسر');
        await _saveState();
        notifyListeners();
        return false;
      }
    }

    final pos = ManagedPosition(
      id: '${analysis.symbol}_$nowMs',
      symbol: analysis.symbol,
      direction: p.direction,
      orderType: isLimit ? 'LIMIT' : 'MARKET',
      lotSize: _config.lotSize,
      entryPrice: entryPrice,
      stopLoss: p.stopLoss,
      takeProfit1: p.takeProfits[0],
      takeProfit2: p.takeProfits.length > 1 ? p.takeProfits[1] : p.takeProfits[0],
      currentPrice: livePrice,
      status: isLimit ? 'PENDING' : 'OPEN',
      openedAtMs: nowMs,
      externalTicketId: extTicket,
    );

    _positions.add(pos);
    _addLog(
      'TRADE',
      '⚡ تنفيذ ${p.direction} ${analysis.symbol} (Lot ${_config.lotSize}) @ ${entryPrice.toStringAsFixed(2)} | SL: ${p.stopLoss.toStringAsFixed(2)} | TP1: ${p.takeProfits[0].toStringAsFixed(2)}',
    );
    await _saveState();
    notifyListeners();
    return true;
  }

  /// Close an active position or cancel a pending order manually/programmatically
  Future<void> closeOrCancelPosition(String positionId, {String reason = 'إغلاق يدوي'}) async {
    final idx = _positions.indexWhere((p) => p.id == positionId);
    if (idx == -1) return;

    final pos = _positions[idx];
    if (_config.mode == ExecutionMode.metaApi && pos.externalTicketId != null) {
      await _mt5Service.closeOrCancelMetaApi(
        config: _config,
        externalId: pos.externalTicketId!,
        isPending: pos.isPending,
      );
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (pos.isPending) {
      _positions[idx] = pos.copyWith(
        status: 'CANCELLED',
        closedAtMs: nowMs,
        closeReason: reason,
      );
      _addLog('CANCEL', '✖️ إلغاء الأمر المعلق ${pos.direction} ${pos.symbol}: $reason');
    } else {
      final pnl = pos.unrealizedPnl;
      _paperBalance += pnl;
      _dailyPnl += pnl;
      _positions[idx] = pos.copyWith(
        status: 'CLOSED',
        realizedPnl: pos.realizedPnl + pnl,
        unrealizedPnl: 0.0,
        closedAtMs: nowMs,
        closeReason: reason,
      );
      _addLog('MANAGE', '🔒 $reason: ${pos.direction} ${pos.symbol} (${pnl >= 0 ? "+" : ""}${pnl.toStringAsFixed(2)}\$)');
    }

    await _saveState();
    await refreshAccountSnapshot();
    notifyListeners();
  }

  /// Emergency Kill Switch: immediately close all open trades, cancel pending orders, and stop auto-bot
  Future<void> killSwitchAll() async {
    _config = _config.copyWith(isAutoEnabled: false);
    _stopLoop();

    if (_config.mode == ExecutionMode.mq5Bridge && _config.bridgeWebhookUrl.trim().isNotEmpty) {
      await _mt5Service.sendBridgeCommand(
        config: _config,
        command: {'action': 'CLOSE_ALL', 'pipePayload': 'CLOSE_ALL|ALL'},
      );
    }

    for (final pos in activePositions) {
      await closeOrCancelPosition(pos.id, reason: 'إغلاق طوارئ (Kill Switch)');
    }

    _addLog('ALERT', '🚨 تم تفعيل زر الإيقاف الطارئ وإغلاق وإلغاء جميع المراكز.');
    await _saveState();
    notifyListeners();
  }

  Future<void> resetPaperAccount() async {
    _paperBalance = 10000.0;
    _dailyPnl = 0.0;
    _positions.clear();
    _logs.clear();
    _addLog('INFO', '🔄 تم تصفير محفظة المحاكاة إلى 10,000.00\$ USD.');
    await _saveState();
    await refreshAccountSnapshot();
    notifyListeners();
  }

  @override
  void dispose() {
    _stopLoop();
    super.dispose();
  }
}
