import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/models/ai_analysis_result.dart';
import '../../data/models/execution_models.dart';
import '../../data/services/adaptive_learning_service.dart';
import '../../data/services/ai_trading_service.dart';
import '../../data/services/binance_socket_service.dart';
import '../../data/services/market_data_service.dart';
import '../../data/services/mt5_execution_service.dart';
import '../../data/services/news_session_service.dart';
import '../../data/services/scalping_engine.dart';
import '../../data/services/telegram_service.dart';

class ExecutionProvider extends ChangeNotifier {
  static const String _configKey = 'mt5_bot_config_v1';
  static const String _positionsKey = 'mt5_managed_positions_v1';
  static const String _balanceKey = 'mt5_paper_balance_v1';
  static const String _dailyPnlKey = 'mt5_daily_pnl_v1';
  static const String _logsKey = 'mt5_execution_logs_v1';

  final Mt5ExecutionService _mt5Service = Mt5ExecutionService();
  final MarketDataService _marketService = MarketDataService();
  final AiTradingService _aiService = AiTradingService();
  final NewsSessionService _newsService = NewsSessionService();
  final TelegramService _telegramService = TelegramService();
  final BinanceSocketService _socketService = BinanceSocketService();

  BotConfig _config = const BotConfig();
  double _paperBalance = 10000.0;
  double _dailyPnl = 0.0;
  AccountSnapshot _accountSnapshot = const AccountSnapshot();
  NewsShieldStatus _newsShieldStatus = const NewsShieldStatus(
    isBlocked: false,
    sourceAvailable: true,
    statusMessage: 'درع الأخبار جاهز للفحص',
  );
  LiveTickSnapshot? _liveTick;
  List<ManagedPosition> _positions = [];
  List<ExecutionLogEntry> _logs = [];
  bool _isBusy = false;
  bool _isEvaluatingTick = false;
  bool _isPollingTelegram = false;
  int _lastTelegramUpdateId = 0;
  int _lastTickUiMs = 0;
  Timer? _loopTimer;
  Timer? _telegramPollTimer;
  StreamSubscription<LiveTickSnapshot>? _socketSub;

  BotConfig get config => _config;
  double get paperBalance => _paperBalance;
  double get dailyPnl => _dailyPnl;
  AccountSnapshot get accountSnapshot => _accountSnapshot;
  NewsShieldStatus get newsShieldStatus => _newsShieldStatus;
  LiveTickSnapshot? get liveTick => _liveTick;
  bool get isSocketStreaming => _liveTick?.isConnected ?? false;
  SessionStatus get currentSessionStatus => NewsSessionService.evaluateSession(
        DateTime.now().toUtc(),
        symbol: _config.symbol,
        sessionMode: _config.sessionMode,
        enabled: _config.enableSessionFilter,
      );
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

    _lastTelegramUpdateId = prefs.getInt(TelegramService.lastUpdateIdPrefKey) ?? 0;

    await refreshAccountSnapshot();
    if (_config.isAutoEnabled) {
      _startLoop();
    }
    await configureTelegramPolling();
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
    final prevSym = _config.symbol;
    final prevTf = _config.timeframe;
    _config = newConfig;
    await refreshAccountSnapshot();
    await _saveState();

    if (!wasRunning && _config.isAutoEnabled) {
      _startLoop();
    } else if (wasRunning && !_config.isAutoEnabled) {
      _stopLoop();
    } else if (wasRunning &&
        _config.isAutoEnabled &&
        (prevSym != _config.symbol || prevTf != _config.timeframe)) {
      await _startSocketStream();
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

  Future<void> refreshEnvironmentGuards() async {
    _newsShieldStatus = await _newsService.checkEconomicNewsShield(
      enabled: _config.enableNewsShield,
    );
    notifyListeners();
  }

  void _dispatchTelegram(String htmlMessage) {
    unawaited(_telegramService.notifyIfEnabled(htmlMessage));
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
    _startSocketStream();
  }

  void _stopLoop() {
    _loopTimer?.cancel();
    _loopTimer = null;
    _stopSocketStream();
  }

  Future<void> _startSocketStream() async {
    await _stopSocketStream();
    if (!BinanceSocketService.supportsLiveSocket(_config.symbol)) return;

    _socketSub = _socketService.stream.listen((tick) async {
      _liveTick = tick;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final shouldUpdatePos =
          tick.lastPrice > 0 && !_isEvaluatingTick && (nowMs - _lastTickUiMs >= 800);

      if (shouldUpdatePos && activePositions.isNotEmpty) {
        _isEvaluatingTick = true;
        _lastTickUiMs = nowMs;
        try {
          await evaluatePositionsAtPrice(tick.symbol, tick.lastPrice);
          notifyListeners();
        } finally {
          _isEvaluatingTick = false;
        }
      } else if (nowMs - _lastTickUiMs >= 1500) {
        _lastTickUiMs = nowMs;
        notifyListeners();
      }

      if (tick.candleJustClosed && _config.isAutoEnabled && !_isBusy) {
        unawaited(runCycleNow());
      }
    });

    await _socketService.connect(
      _config.symbol,
      interval: _config.timeframe,
    );
  }

  Future<void> _stopSocketStream() async {
    await _socketSub?.cancel();
    _socketSub = null;
    await _socketService.disconnect();
    _liveTick = null;
  }

  /// Apply an external or simulated live tick directly (also used in tests)
  Future<void> onLiveTick(LiveTickSnapshot tick) async {
    _liveTick = tick;
    if (tick.lastPrice > 0) {
      await evaluatePositionsAtPrice(tick.symbol, tick.lastPrice);
    }
    notifyListeners();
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
        final effectiveCandles = List.of(bundle.primaryCandles);
        final liveCandle = _liveTick?.liveCandle;
        if (_liveTick != null &&
            _liveTick!.symbol == _config.symbol.toUpperCase() &&
            liveCandle != null) {
          if (effectiveCandles.last.openTime == liveCandle.openTime) {
            effectiveCandles[effectiveCandles.length - 1] = liveCandle;
          } else if (liveCandle.openTime > effectiveCandles.last.openTime) {
            effectiveCandles.add(liveCandle);
          }
        }
        final effectiveFlow = (_liveTick != null &&
                _liveTick!.symbol == _config.symbol.toUpperCase())
            ? _liveTick!.toOrderFlowSnapshot(base: bundle.orderFlow)
            : bundle.orderFlow;

        final livePrice = effectiveCandles.last.close;
        await evaluatePositionsAtPrice(_config.symbol, livePrice);

        // 3. Analyze market with Sniper 6-Strategy Mode or Standard Quant/Scalping Engine
        final analysis = _config.sniperOnlyMode
            ? await ScalpingEngine().analyzeSniper(
                symbol: _config.symbol,
                timeframe: _config.timeframe,
                candles: effectiveCandles,
                anchor15mCandles: bundle.htf1hCandles,
                anchor1hCandles: bundle.htf4hCandles,
                orderFlow: effectiveFlow,
                dataSourceWarning: bundle.dataSourceWarning,
                strictAPlusOnly: true,
              )
            : await _aiService.performDeepChartAnalysis(
                symbol: _config.symbol,
                timeframe: _config.timeframe,
                liveCandles: effectiveCandles,
                htf1hCandles: bundle.htf1hCandles,
                htf4hCandles: bundle.htf4hCandles,
                htf1dCandles: bundle.htf1dCandles,
                orderFlow: effectiveFlow,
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

        // Open new trade if auto-enabled, signal actionable, under max limit, no duplicate, & session/news clear
        if (_config.isAutoEnabled && !signal.isWait) {
          final sess = currentSessionStatus;
          _newsShieldStatus = await _newsService.checkEconomicNewsShield(
            enabled: _config.enableNewsShield,
          );

          if (!sess.isAllowed) {
            _addLog('INFO', '🕒 تم تأجيل فتح صفقة على ${_config.symbol}: ${sess.description}');
          } else if (_newsShieldStatus.isBlocked) {
            _addLog('ALERT', _newsShieldStatus.statusMessage);
            _dispatchTelegram('🛡️ <b>درع الأخبار (${_config.symbol})</b>\n${_newsShieldStatus.statusMessage}');
          } else {
            final currentOpen = activePositions.length;
            final alreadyHasSame = activePositions.any(
              (p) => p.symbol == _config.symbol && p.direction == signal.direction,
            );
            if (currentOpen < _config.maxOpenPositions && !alreadyHasSame) {
              await executeSignal(analysis);
            }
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
        _dispatchTelegram(
          '🛑 <b>إغلاق صفقة (${pos.symbol})</b>\nالسبب: ${pos.movedToBreakeven ? "نقطة الدخول Breakeven" : "ضرب وقف الخسارة SL"}\nالصافي: <b>${finalPnl.toStringAsFixed(2)}\$</b>',
        );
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
        _dispatchTelegram(
          '🎯 <b>هدف كامل TP2 (${pos.symbol})</b>\nالاتجاه: ${pos.direction}\nالربح الإجمالي: <b>+${finalPnl.toStringAsFixed(2)}\$</b>',
        );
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
        _dispatchTelegram(
          '💰 <b>تحقق TP1 (${pos.symbol})</b>\nتم إغلاق 50% بربح <b>+${halfProfit.toStringAsFixed(2)}\$</b> ونقل وقف الخسارة إلى نقطة الدخول (${newSl.toStringAsFixed(2)}).',
        );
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
    final double effectiveLot = _config.useDynamicRiskSizing
        ? Mt5ExecutionService.calculateDynamicLotSize(
            equity: currentEquity > 0 ? currentEquity : _paperBalance,
            riskPercent: _config.riskPerTradePercent,
            symbol: analysis.symbol,
            entryPrice: entryPrice,
            stopLoss: p.stopLoss,
            fallbackLot: _config.lotSize,
          )
        : _config.lotSize;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    String? extTicket;

    if (_config.mode == ExecutionMode.metaApi) {
      final res = await _mt5Service.sendMetaApiTrade(
        config: _config,
        symbol: analysis.symbol,
        direction: p.direction,
        orderType: isLimit ? 'LIMIT' : 'MARKET',
        volume: effectiveLot,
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
          '${p.direction}|${Mt5ExecutionService.toMt5Symbol(analysis.symbol)}|$effectiveLot|${p.stopLoss.toStringAsFixed(3)}|${p.takeProfits[0].toStringAsFixed(3)}';
      final res = await _mt5Service.sendBridgeCommand(
        config: _config,
        command: {
          'action': p.direction,
          'symbol': Mt5ExecutionService.toMt5Symbol(analysis.symbol),
          'lot': effectiveLot,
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
      lotSize: effectiveLot,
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
    final lotLabel = _config.useDynamicRiskSizing
        ? 'Lot $effectiveLot (مخاطرة ${_config.riskPerTradePercent}%)'
        : 'Lot $effectiveLot';
    _addLog(
      'TRADE',
      '⚡ تنفيذ ${p.direction} ${analysis.symbol} ($lotLabel) @ ${entryPrice.toStringAsFixed(2)} | SL: ${p.stopLoss.toStringAsFixed(2)} | TP1: ${p.takeProfits[0].toStringAsFixed(2)}',
    );
    _dispatchTelegram(
      '⚡ <b>تم تنفيذ صفقة جديدة (${_config.mode.name.toUpperCase()})</b>\n'
      'الزوج: <b>${analysis.symbol}</b> | الاتجاه: <b>${p.direction}</b>\n'
      'الحجم: <code>$lotLabel</code>\n'
      'الدخول: <code>${entryPrice.toStringAsFixed(2)}</code>\n'
      'SL: <code>${p.stopLoss.toStringAsFixed(2)}</code> | TP1: <code>${p.takeProfits[0].toStringAsFixed(2)}</code>',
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
    _dispatchTelegram('🚨 <b>تفعيل زر الطوارئ Kill Switch</b>\nتم إيقاف البوت وإغلاق جميع المراكز المفتوحة والأوامر المعلقة.');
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

  String _fmtPrice(double value, String symbol) {
    if (value == 0) return '0.00';
    final clean = symbol.toUpperCase();
    if (clean.contains('EUR') || clean.contains('GBP') || value.abs() < 10) {
      return value.toStringAsFixed(5);
    }
    return value.toStringAsFixed(2);
  }

  /// Start or stop the 5-second Telegram remote command polling loop
  Future<void> configureTelegramPolling() async {
    _telegramPollTimer?.cancel();
    _telegramPollTimer = null;

    final prefs = await _getPrefs();
    if (prefs == null) return;
    final enabled = prefs.getBool(TelegramService.enabledPrefKey) ?? false;
    final commandsEnabled =
        prefs.getBool(TelegramService.commandsEnabledPrefKey) ?? true;
    final token = (prefs.getString(TelegramService.tokenPrefKey) ?? '').trim();
    final chatId = (prefs.getString(TelegramService.chatIdPrefKey) ?? '').trim();

    if (!enabled || !commandsEnabled || token.isEmpty || chatId.isEmpty) {
      return;
    }

    _telegramPollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      pollTelegramCommandsNow();
    });
  }

  /// Poll Telegram for pending authorized slash commands and reply immediately
  Future<int> pollTelegramCommandsNow() async {
    if (_isPollingTelegram) return 0;
    _isPollingTelegram = true;
    int executedCount = 0;

    try {
      final prefs = await _getPrefs();
      if (prefs == null) return 0;

      final enabled = prefs.getBool(TelegramService.enabledPrefKey) ?? false;
      final commandsEnabled =
          prefs.getBool(TelegramService.commandsEnabledPrefKey) ?? true;
      final token = (prefs.getString(TelegramService.tokenPrefKey) ?? '').trim();
      final chatId = (prefs.getString(TelegramService.chatIdPrefKey) ?? '').trim();

      if (!enabled || !commandsEnabled || token.isEmpty || chatId.isEmpty) {
        return 0;
      }

      final storedOffset =
          prefs.getInt(TelegramService.lastUpdateIdPrefKey) ?? _lastTelegramUpdateId;
      final batch = await _telegramService.fetchPendingCommands(
        botToken: token,
        allowedChatId: chatId,
        offset: storedOffset > 0 ? storedOffset + 1 : null,
      );

      if (!batch.ok) return 0;

      if (batch.nextOffset != null && batch.nextOffset! > 0) {
        final maxSeen = batch.nextOffset! - 1;
        if (maxSeen > _lastTelegramUpdateId) {
          _lastTelegramUpdateId = maxSeen;
          await prefs.setInt(TelegramService.lastUpdateIdPrefKey, maxSeen);
        }
      }

      // On cold start (no previous saved offset), ignore stale commands older than 5 minutes
      final int nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      for (final cmd in batch.commands) {
        if (storedOffset == 0 && cmd.dateSeconds > 0 && (nowSec - cmd.dateSeconds) > 300) {
          continue;
        }
        final reply = await handleTelegramCommand(cmd);
        await _telegramService.sendMessage(
          botToken: token,
          chatId: chatId,
          text: reply,
        );
        executedCount++;
      }
    } catch (_) {
    } finally {
      _isPollingTelegram = false;
    }
    return executedCount;
  }

  /// Execute one parsed authorized Telegram command and return formatted HTML reply
  Future<String> handleTelegramCommand(TelegramIncomingCommand cmd) async {
    _addLog('TELEGRAM', '📩 أمر تليجرام: ${cmd.rawText}');
    await _saveState();
    notifyListeners();

    switch (cmd.command) {
      case '/start':
      case '/help':
        return TelegramService.buildStartCommandsText();

      case '/status':
        final sess = currentSessionStatus;
        final openCnt = activePositions.where((p) => p.isOpen).length;
        final pendingCnt = activePositions.where((p) => p.isPending).length;
        final lotDesc = _config.useDynamicRiskSizing
            ? 'آلي (${_config.riskPerTradePercent.toStringAsFixed(1)}% مخاطرة)'
            : 'ثابت (${_config.lotSize})';
        return '📊 <b>حالة النظام والروبوت</b>\n'
            '• الوضع: <code>${_config.mode.name.toUpperCase()}</code> | التلقائي: <b>${_config.isAutoEnabled ? "يعمل ✅" : "متوقف ⏸️"}</b>\n'
            '• الرصيد: <code>\$${_accountSnapshot.balance.toStringAsFixed(2)}</code> | السيولة: <code>\$${currentEquity.toStringAsFixed(2)}</code>\n'
            '• الربح/الخسارة اليومية: <code>${_dailyPnl >= 0 ? "+" : ""}\$${_dailyPnl.toStringAsFixed(2)}</code>\n'
            '• الزوج النشط: <b>${_config.symbol}</b> (<code>${_config.timeframe}</code>) | اللوت: $lotDesc\n'
            '• المراكز: $openCnt مفتوحة | $pendingCnt معلقة (الحد ${_config.maxOpenPositions})\n'
            '• الجلسة: ${sess.sessionName}\n'
            '• الأخبار: ${_newsShieldStatus.statusMessage}';

      case '/positions':
        final active = activePositions;
        if (active.isEmpty) {
          return '📭 لا توجد صفقات مفتوحة أو أوامر معلقة حالياً.';
        }
        final buf = StringBuffer('📋 <b>المراكز النشطة (${active.length}):</b>\n\n');
        for (final pos in active) {
          buf.writeln(
            '• <b>${pos.symbol}</b> — <b>${pos.direction}</b> (${pos.status}) | Lot <code>${pos.lotSize}</code>\n'
            '  الدخول: <code>${_fmtPrice(pos.entryPrice, pos.symbol)}</code> | SL: <code>${_fmtPrice(pos.stopLoss, pos.symbol)}</code> | TP1: <code>${_fmtPrice(pos.takeProfit1, pos.symbol)}</code>\n'
            '  الربح العائم: <b>${pos.unrealizedPnl >= 0 ? "+" : ""}\$${pos.unrealizedPnl.toStringAsFixed(2)}</b>${pos.movedToBreakeven ? " (Breakeven 🛡️)" : ""}',
          );
        }
        return buf.toString();

      case '/guards':
      case '/news':
        await refreshEnvironmentGuards();
        final sess = currentSessionStatus;
        return '🛡️ <b>فحص الجلسات ودرع الأخبار</b>\n'
            '• الجلسة الحالية: ${sess.sessionName} (${sess.utcHour.toString().padLeft(2, '0')}:00 UTC)\n'
            '• فلتر الجلسات: ${_config.enableSessionFilter ? "${_config.sessionMode} — ${sess.isAllowed ? "مسموح ✅" : "ممنوع ❌"}" : "معطّل (كل الأوقات)"}\n'
            '• درع الأخبار: ${_newsShieldStatus.statusMessage}';

      case '/scan':
      case '/analyze':
        final sym = cmd.args.isNotEmpty
            ? cmd.args[0].toUpperCase().replaceAll('/', '').trim()
            : _config.symbol;
        final tf = cmd.args.length > 1
            ? cmd.args[1].toLowerCase().trim()
            : _config.timeframe;
        final bundle = await _marketService.fetchMarketBundle(sym, primaryInterval: tf);
        if (bundle.primaryCandles.isEmpty) {
          return '⚠️ تعذر جلب الشموع الحية للزوج <b>$sym</b> ($tf). تحقق من رمز الزوج والاتصال.';
        }
        final analysis = await _aiService.performDeepChartAnalysis(
          symbol: sym,
          timeframe: tf,
          liveCandles: bundle.primaryCandles,
          htf1hCandles: bundle.htf1hCandles,
          htf4hCandles: bundle.htf4hCandles,
          htf1dCandles: bundle.htf1dCandles,
          orderFlow: bundle.orderFlow,
          dataSourceWarning: bundle.dataSourceWarning,
          apiKey: '',
        );
        final p = analysis.primarySignal;
        final tp1 = p.takeProfits.isNotEmpty ? _fmtPrice(p.takeProfits[0], sym) : '-';
        final tp2 = p.takeProfits.length > 1 ? _fmtPrice(p.takeProfits[1], sym) : '-';
        final tp3 = p.takeProfits.length > 2 ? _fmtPrice(p.takeProfits[2], sym) : '-';
        return '🔍 <b>تحليل $sym ($tf)</b>\n'
            '• القرار: <b>${p.direction}</b> (ثقة <b>${p.favourability}%</b>)\n'
            '• السعر الحالي: <code>${_fmtPrice(analysis.currentPrice, sym)}</code>\n'
            '• الدخول: <code>${_fmtPrice(p.entryFrom, sym)}</code> - <code>${_fmtPrice(p.entryTo, sym)}</code>\n'
            '• وقف الخسارة SL: <code>${_fmtPrice(p.stopLoss, sym)}</code>\n'
            '• الأهداف: TP1=<code>$tp1</code> | TP2=<code>$tp2</code> | TP3=<code>$tp3</code>\n'
            '💡 ${p.setupDescription}\n'
            '📌 ${p.reasoning.split('\n').first}';

      case '/scalp':
        var tf = cmd.args.isNotEmpty ? cmd.args[0].toLowerCase().trim() : _config.timeframe;
        if (tf != '1m' && tf != '3m' && tf != '5m') tf = '5m';
        const pairs = ['XAUUSD', 'BTCUSDT', 'ETHUSDT', 'SOLUSDT', 'EURUSD'];
        final buf = StringBuffer('⚡ <b>ماسح السكالبينج ($tf):</b>\n\n');
        for (final sym in pairs) {
          final bundle = await _marketService.fetchMarketBundle(sym, primaryInterval: tf);
          if (bundle.primaryCandles.isEmpty) {
            buf.writeln('• $sym: تعذر جلب البيانات');
            continue;
          }
          final analysis = await _aiService.performDeepChartAnalysis(
            symbol: sym,
            timeframe: tf,
            liveCandles: bundle.primaryCandles,
            htf1hCandles: bundle.htf1hCandles,
            htf4hCandles: bundle.htf4hCandles,
            orderFlow: bundle.orderFlow,
            apiKey: '',
          );
          final p = analysis.primarySignal;
          final tp1 = p.takeProfits.isNotEmpty ? _fmtPrice(p.takeProfits[0], sym) : '-';
          buf.writeln(
            '• <b>$sym</b>: <b>${p.direction}</b> (${p.favourability}%) | دخول <code>${_fmtPrice(p.entryFrom, sym)}</code> | SL <code>${_fmtPrice(p.stopLoss, sym)}</code> | TP1 <code>$tp1</code>',
          );
        }
        return buf.toString();

      case '/execute':
      case '/trade':
        final sym = cmd.args.isNotEmpty
            ? cmd.args[0].toUpperCase().replaceAll('/', '').trim()
            : _config.symbol;
        final tf = cmd.args.length > 1
            ? cmd.args[1].toLowerCase().trim()
            : _config.timeframe;
        await refreshEnvironmentGuards();
        final sess = NewsSessionService.evaluateSession(
          DateTime.now().toUtc(),
          symbol: sym,
          sessionMode: _config.sessionMode,
          enabled: _config.enableSessionFilter,
        );
        if (!sess.isAllowed) {
          return '🕒 تم رفض التنفيذ لـ <b>$sym</b>: ${sess.description}';
        }
        if (_newsShieldStatus.isBlocked) {
          return '🛡️ تم رفض التنفيذ لـ <b>$sym</b> بسبب درع الأخبار:\n${_newsShieldStatus.statusMessage}';
        }
        if (activePositions.length >= _config.maxOpenPositions) {
          return '⚠️ وصلت للحد الأقصى للصفقات المفتوحة (${_config.maxOpenPositions}). أغلق مركزاً أو أرسل /positions.';
        }
        final bundle = await _marketService.fetchMarketBundle(sym, primaryInterval: tf);
        if (bundle.primaryCandles.isEmpty) {
          return '⚠️ تعذر جلب بيانات السوق الحية للزوج <b>$sym</b>.';
        }
        final analysis = await _aiService.performDeepChartAnalysis(
          symbol: sym,
          timeframe: tf,
          liveCandles: bundle.primaryCandles,
          htf1hCandles: bundle.htf1hCandles,
          htf4hCandles: bundle.htf4hCandles,
          htf1dCandles: bundle.htf1dCandles,
          orderFlow: bundle.orderFlow,
          apiKey: '',
        );
        if (analysis.primarySignal.isWait) {
          return '⏳ حالة <b>$sym ($tf)</b> الآن <b>WAIT</b> ولا ينصح بالدخول:\n${analysis.primarySignal.reasoning.split('\n').first}';
        }
        final ok = await executeSignal(analysis);
        return ok
            ? '✅ تم إرسال أمر التنفيذ لـ <b>$sym ($tf)</b> (${analysis.primarySignal.direction}) بنجاح.'
            : '⚠️ فشل تنفيذ صفقة <b>$sym</b>. راجع سجل الأخطاء عبر /status.';

      case '/bot_on':
        if (!_config.acceptedLocalResponsibility) {
          return '⚠️ لا يمكن تشغيل التداول التلقائي قبل تفعيل إقرار المسؤولية المحلية من داخل التطبيق أولاً.';
        }
        await toggleAutoBot(true);
        return '🚀 تم تشغيل التداول التلقائي على <b>${_config.symbol}</b> (<code>${_config.timeframe}</code>) بنجاح.';

      case '/bot_off':
        await toggleAutoBot(false);
        return '⏸️ تم إيقاف التداول التلقائي بناءً على أمرك.';

      case '/kill':
      case '/close_all':
        await killSwitchAll();
        return '🚨 تم تنفيذ <b>Kill Switch</b>: إيقاف البوت التلقائي وإغلاق/إلغاء جميع الصفقات.';

      case '/backup_brain':
        final learner = AdaptiveLearningService();
        final brainJson = await learner.exportBrainJson();
        final summary = await learner.getBrainSummary();
        final prefs = await _getPrefs();
        final token = (prefs?.getString(TelegramService.tokenPrefKey) ?? '').trim();
        final chatId = (prefs?.getString(TelegramService.chatIdPrefKey) ?? '').trim();
        if (token.isNotEmpty && chatId.isNotEmpty) {
          await _telegramService.sendDocumentJson(
            botToken: token,
            chatId: chatId,
            filename: 'ai_tradex_brain.json',
            jsonContent: brainJson,
            caption: '🧠 نسخة ذاكرة التعلّم الذاتي (${summary['profilesCount']} ملفات | ${summary['resolvedCount']} صفقة مقيمة)',
          );
        }
        return '🧠 تم تجهيز وإرسال ملف الذاكرة (<code>ai_tradex_brain.json</code>):\n• الملفات المحفوظة: ${summary['profilesCount']}\n• الصفقات المقيمة: ${summary['resolvedCount']} (${summary['wins']} ربح / ${summary['losses']} خسارة)';

      default:
        return '❓ أمر غير معروف: <code>${cmd.command}</code>\nأرسل /start لعرض جميع الأوامر المتاحة.';
    }
  }

  @override
  void dispose() {
    _stopLoop();
    _telegramPollTimer?.cancel();
    _socketSub?.cancel();
    _socketService.dispose();
    super.dispose();
  }
}
