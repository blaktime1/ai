import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/execution_models.dart';

class Mt5ExecutionService {
  final http.Client _client = http.Client();

  /// Calculate realistic contract/pip value per 1.0 lot in USD
  static double contractSizeForSymbol(String symbol) {
    final s = symbol.toUpperCase().replaceAll('/', '');
    if (s.contains('XAU') || s.contains('GOLD')) return 100.0; // 100 oz per lot
    if (s.contains('XAG') || s.contains('SILVER')) return 5000.0;
    if (s.contains('EURUSD') || s.contains('GBPUSD') || s.contains('USDJPY')) {
      return 100000.0; // Standard Forex lot
    }
    return 1.0; // Crypto spot/futures per coin unit
  }

  /// Calculate floating PnL in USD for a position at [livePrice]
  static double calculateFloatingPnl({
    required String symbol,
    required String direction,
    required double entryPrice,
    required double livePrice,
    required double lotSize,
    bool isPartialClosed = false,
  }) {
    if (entryPrice <= 0 || livePrice <= 0) return 0.0;
    final effectiveLot = isPartialClosed ? (lotSize * 0.5) : lotSize;
    final contract = contractSizeForSymbol(symbol);
    final diff = direction.toUpperCase() == 'BUY'
        ? (livePrice - entryPrice)
        : (entryPrice - livePrice);
    final s = symbol.toUpperCase();
    if (s.contains('USDJPY') && livePrice > 0) {
      return (diff * contract * effectiveLot) / livePrice;
    }
    return diff * contract * effectiveLot;
  }

  /// Calculate dynamic position Lot Size based on account equity & Risk %
  static double calculateDynamicLotSize({
    required double equity,
    required double riskPercent,
    required String symbol,
    required double entryPrice,
    required double stopLoss,
    double fallbackLot = 0.01,
  }) {
    if (equity <= 0 || riskPercent <= 0 || entryPrice <= 0 || stopLoss <= 0) {
      return fallbackLot;
    }
    final slDist = (entryPrice - stopLoss).abs();
    if (slDist <= 0) return fallbackLot;

    final contract = contractSizeForSymbol(symbol);
    final riskUsd = equity * (riskPercent / 100.0);

    final s = symbol.toUpperCase();
    double lossPer1Lot = slDist * contract;
    if (s.contains('USDJPY') && entryPrice > 0) {
      lossPer1Lot = lossPer1Lot / entryPrice;
    }
    if (lossPer1Lot <= 0) return fallbackLot;

    final rawLot = riskUsd / lossPer1Lot;
    final stepped = (rawLot * 100.0).floorToDouble() / 100.0;
    return stepped.clamp(0.01, 50.0).toDouble();
  }

  /// Format symbol for MetaTrader 5 brokers
  static String toMt5Symbol(String symbol) {
    final clean = symbol.toUpperCase().replaceAll('/', '').trim();
    if (clean == 'BTCUSDT') return 'BTCUSD';
    if (clean == 'ETHUSDT') return 'ETHUSD';
    if (clean == 'SOLUSDT') return 'SOLUSD';
    return clean;
  }

  /// MetaApi: Fetch live MT5 Account Balance & Equity
  Future<AccountSnapshot> fetchMetaApiAccountInfo(BotConfig config) async {
    if (config.metaApiToken.trim().isEmpty || config.metaApiAccountId.trim().isEmpty) {
      return const AccountSnapshot(
        balance: 0.0,
        equity: 0.0,
        isConnected: false,
        statusMessage: 'أدخل MetaApi Token و Account ID في الإعدادات.',
      );
    }

    try {
      final base = config.metaApiBaseUrl.replaceAll(RegExp(r'/$'), '');
      final uri = Uri.parse(
        '$base/users/current/accounts/${config.metaApiAccountId.trim()}/account-information',
      );
      final response = await _client.get(
        uri,
        headers: {
          'auth-token': config.metaApiToken.trim(),
          'Accept': 'application/json',
        },
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return AccountSnapshot(
          balance: (data['balance'] as num?)?.toDouble() ?? 0.0,
          equity: (data['equity'] as num?)?.toDouble() ?? 0.0,
          currency: data['currency']?.toString() ?? 'USD',
          isConnected: true,
          statusMessage: 'متصل بحساب MT5 (${data['server'] ?? 'Broker'})',
        );
      }

      return AccountSnapshot(
        balance: 0.0,
        equity: 0.0,
        isConnected: false,
        statusMessage: 'فشل اتصال MetaApi (رمز ${response.statusCode})',
      );
    } catch (e) {
      return AccountSnapshot(
        balance: 0.0,
        equity: 0.0,
        isConnected: false,
        statusMessage: 'خطأ شبكة MetaApi: $e',
      );
    }
  }

  /// MetaApi: Execute Order on MT5 with Broker-Side SL & TP
  Future<Map<String, dynamic>> sendMetaApiTrade({
    required BotConfig config,
    required String symbol,
    required String direction, // BUY | SELL
    required String orderType, // MARKET | LIMIT
    required double volume,
    required double entryPrice,
    required double stopLoss,
    required double takeProfit,
  }) async {
    final base = config.metaApiBaseUrl.replaceAll(RegExp(r'/$'), '');
    final uri = Uri.parse(
      '$base/users/current/accounts/${config.metaApiAccountId.trim()}/trade',
    );

    final isBuy = direction.toUpperCase() == 'BUY';
    final isLimit = orderType.toUpperCase().contains('LIMIT');
    final actionType = isLimit
        ? (isBuy ? 'ORDER_TYPE_BUY_LIMIT' : 'ORDER_TYPE_SELL_LIMIT')
        : (isBuy ? 'ORDER_TYPE_BUY' : 'ORDER_TYPE_SELL');

    final payload = <String, dynamic>{
      'actionType': actionType,
      'symbol': toMt5Symbol(symbol),
      'volume': volume,
      'stopLoss': double.parse(stopLoss.toStringAsFixed(3)),
      'takeProfit': double.parse(takeProfit.toStringAsFixed(3)),
      'comment': 'AI_TRADEX_SCALP',
    };
    if (isLimit) {
      payload['openPrice'] = double.parse(entryPrice.toStringAsFixed(3));
    }

    try {
      final response = await _client
          .post(
            uri,
            headers: {
              'auth-token': config.metaApiToken.trim(),
              'Content-Type': 'application/json',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 12));

      final body = response.body.isNotEmpty ? jsonDecode(response.body) : {};
      if (response.statusCode == 200 || response.statusCode == 201) {
        return {
          'ok': true,
          'ticket': body['positionId']?.toString() ?? body['orderId']?.toString(),
          'message': 'تم تنفيذ الأمر على MT5 بنجاح',
        };
      }
      return {
        'ok': false,
        'message': 'رفض MT5 الأمر (${response.statusCode}): ${body['message'] ?? response.body}',
      };
    } catch (e) {
      return {'ok': false, 'message': 'فشل إرسال الأمر لـ MT5: $e'};
    }
  }

  /// MetaApi: Modify Position SL/TP (e.g. Move SL to Breakeven)
  Future<bool> modifyMetaApiPosition({
    required BotConfig config,
    required String positionId,
    required double newStopLoss,
    required double takeProfit,
  }) async {
    try {
      final base = config.metaApiBaseUrl.replaceAll(RegExp(r'/$'), '');
      final uri = Uri.parse(
        '$base/users/current/accounts/${config.metaApiAccountId.trim()}/trade',
      );
      final response = await _client
          .post(
            uri,
            headers: {
              'auth-token': config.metaApiToken.trim(),
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'actionType': 'POSITION_MODIFY',
              'positionId': positionId,
              'stopLoss': double.parse(newStopLoss.toStringAsFixed(3)),
              'takeProfit': double.parse(takeProfit.toStringAsFixed(3)),
            }),
          )
          .timeout(const Duration(seconds: 10));
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  /// MetaApi: Close an Open Position or Cancel Pending Order
  Future<bool> closeOrCancelMetaApi({
    required BotConfig config,
    required String externalId,
    required bool isPending,
  }) async {
    try {
      final base = config.metaApiBaseUrl.replaceAll(RegExp(r'/$'), '');
      final uri = Uri.parse(
        '$base/users/current/accounts/${config.metaApiAccountId.trim()}/trade',
      );
      final payload = isPending
          ? {'actionType': 'ORDER_CANCEL', 'orderId': externalId}
          : {'actionType': 'POSITION_CLOSE_ID', 'positionId': externalId};

      final response = await _client
          .post(
            uri,
            headers: {
              'auth-token': config.metaApiToken.trim(),
              'Content-Type': 'application/json',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 10));
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  /// Dispatch command to user's custom MT5 Desktop EA Bridge HTTP endpoint
  Future<Map<String, dynamic>> sendBridgeCommand({
    required BotConfig config,
    required Map<String, dynamic> command,
  }) async {
    if (config.bridgeWebhookUrl.trim().isEmpty) {
      return {'ok': false, 'message': 'لم يتم إدخال رابط الجسر (Bridge URL).'};
    }
    try {
      final response = await _client
          .post(
            Uri.parse(config.bridgeWebhookUrl.trim()),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(command),
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return {'ok': true, 'message': 'تم إرسال الأمر إلى جسر MT5 بنجاح'};
      }
      return {'ok': false, 'message': 'استجابة الجسر: ${response.statusCode}'};
    } catch (e) {
      return {'ok': false, 'message': 'تعذر الاتصال بجسر MT5: $e'};
    }
  }

  /// Complete Ready-to-Use MQL5 Expert Advisor Code for Free Local/Relay MT5 Execution
  static const String mql5BridgeCode = r'''//+------------------------------------------------------------------+
//|                                          AI_Tradex_Bridge.mq5    |
//|         Free HTTP Command Receiver for AI TRADEX TRADING         |
//+------------------------------------------------------------------+
#property strict
#include <Trade\Trade.mqh>
CTrade trade;

input string InpCommandUrl = "http://127.0.0.1:8787/next-command";
input int    InpPollSeconds = 2;
input int    InpMagicNumber = 202612;

int OnInit() {
   trade.SetExpertMagicNumber(InpMagicNumber);
   EventSetTimer(InpPollSeconds);
   Print("AI Tradex MT5 Bridge Initialized.");
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason) {
   EventKillTimer();
}

void OnTimer() {
   char post[], result[];
   string headers;
   int res = WebRequest("GET", InpCommandUrl, "", 3000, post, result, headers);
   if(res != 200) return;

   string payload = CharArrayToString(result);
   if(StringLen(payload) < 5) return;

   // Expected format: ACTION|SYMBOL|LOT|SL|TP
   string parts[];
   int count = StringSplit(payload, '|', parts);
   if(count < 2) return;

   string action = parts[0];
   string sym    = parts[1];

   if(action == "BUY" && count >= 5) {
      double lot = StringToDouble(parts[2]);
      double sl  = StringToDouble(parts[3]);
      double tp  = StringToDouble(parts[4]);
      trade.Buy(lot, sym, 0, sl, tp, "AI_TRADEX");
   }
   else if(action == "SELL" && count >= 5) {
      double lot = StringToDouble(parts[2]);
      double sl  = StringToDouble(parts[3]);
      double tp  = StringToDouble(parts[4]);
      trade.Sell(lot, sym, 0, sl, tp, "AI_TRADEX");
   }
   else if(action == "CLOSE_ALL") {
      for(int i = PositionsTotal() - 1; i >= 0; i--) {
         ulong ticket = PositionGetTicket(i);
         if(PositionSelectByTicket(ticket)) trade.PositionClose(ticket);
      }
      for(int j = OrdersTotal() - 1; j >= 0; j--) {
         ulong oTicket = OrderGetTicket(j);
         trade.OrderDelete(oTicket);
      }
   }
}
//+------------------------------------------------------------------+''';
}
