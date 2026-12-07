enum ExecutionMode { paper, metaApi, mq5Bridge }

class BotConfig {
  final ExecutionMode mode;
  final bool isAutoEnabled;
  final bool acceptedLocalResponsibility;
  final String symbol;
  final String timeframe; // 1m | 3m | 5m | 15m
  final double lotSize;
  final int maxOpenPositions;
  final double maxDailyLossPercent;
  final bool moveToBreakevenAtTp1;
  final bool cancelOppositePending;
  final String metaApiToken;
  final String metaApiAccountId;
  final String metaApiBaseUrl;
  final String bridgeWebhookUrl;
  final bool useDynamicRiskSizing;
  final double riskPerTradePercent;
  final bool enableSessionFilter;
  final String sessionMode; // ALL | LONDON_NY | NY_OVERLAP
  final bool enableNewsShield;
  final bool sniperOnlyMode;

  const BotConfig({
    this.mode = ExecutionMode.paper,
    this.isAutoEnabled = false,
    this.acceptedLocalResponsibility = false,
    this.symbol = 'XAUUSD',
    this.timeframe = '5m',
    this.lotSize = 0.01,
    this.maxOpenPositions = 2,
    this.maxDailyLossPercent = 3.0,
    this.moveToBreakevenAtTp1 = true,
    this.cancelOppositePending = true,
    this.metaApiToken = '',
    this.metaApiAccountId = '',
    this.metaApiBaseUrl = 'https://mt-client-api-v1.london.agiliumtrade.ai',
    this.bridgeWebhookUrl = '',
    this.useDynamicRiskSizing = false,
    this.riskPerTradePercent = 1.0,
    this.enableSessionFilter = false,
    this.sessionMode = 'LONDON_NY',
    this.enableNewsShield = true,
    this.sniperOnlyMode = false,
  });

  BotConfig copyWith({
    ExecutionMode? mode,
    bool? isAutoEnabled,
    bool? acceptedLocalResponsibility,
    String? symbol,
    String? timeframe,
    double? lotSize,
    int? maxOpenPositions,
    double? maxDailyLossPercent,
    bool? moveToBreakevenAtTp1,
    bool? cancelOppositePending,
    String? metaApiToken,
    String? metaApiAccountId,
    String? metaApiBaseUrl,
    String? bridgeWebhookUrl,
    bool? useDynamicRiskSizing,
    double? riskPerTradePercent,
    bool? enableSessionFilter,
    String? sessionMode,
    bool? enableNewsShield,
    bool? sniperOnlyMode,
  }) {
    return BotConfig(
      mode: mode ?? this.mode,
      isAutoEnabled: isAutoEnabled ?? this.isAutoEnabled,
      acceptedLocalResponsibility:
          acceptedLocalResponsibility ?? this.acceptedLocalResponsibility,
      symbol: symbol ?? this.symbol,
      timeframe: timeframe ?? this.timeframe,
      lotSize: lotSize ?? this.lotSize,
      maxOpenPositions: maxOpenPositions ?? this.maxOpenPositions,
      maxDailyLossPercent: maxDailyLossPercent ?? this.maxDailyLossPercent,
      moveToBreakevenAtTp1: moveToBreakevenAtTp1 ?? this.moveToBreakevenAtTp1,
      cancelOppositePending:
          cancelOppositePending ?? this.cancelOppositePending,
      metaApiToken: metaApiToken ?? this.metaApiToken,
      metaApiAccountId: metaApiAccountId ?? this.metaApiAccountId,
      metaApiBaseUrl: metaApiBaseUrl ?? this.metaApiBaseUrl,
      bridgeWebhookUrl: bridgeWebhookUrl ?? this.bridgeWebhookUrl,
      useDynamicRiskSizing: useDynamicRiskSizing ?? this.useDynamicRiskSizing,
      riskPerTradePercent: riskPerTradePercent ?? this.riskPerTradePercent,
      enableSessionFilter: enableSessionFilter ?? this.enableSessionFilter,
      sessionMode: sessionMode ?? this.sessionMode,
      enableNewsShield: enableNewsShield ?? this.enableNewsShield,
      sniperOnlyMode: sniperOnlyMode ?? this.sniperOnlyMode,
    );
  }

  Map<String, dynamic> toJson() => {
        'mode': mode.name,
        'isAutoEnabled': isAutoEnabled,
        'acceptedLocalResponsibility': acceptedLocalResponsibility,
        'symbol': symbol,
        'timeframe': timeframe,
        'lotSize': lotSize,
        'maxOpenPositions': maxOpenPositions,
        'maxDailyLossPercent': maxDailyLossPercent,
        'moveToBreakevenAtTp1': moveToBreakevenAtTp1,
        'cancelOppositePending': cancelOppositePending,
        'metaApiToken': metaApiToken,
        'metaApiAccountId': metaApiAccountId,
        'metaApiBaseUrl': metaApiBaseUrl,
        'bridgeWebhookUrl': bridgeWebhookUrl,
        'useDynamicRiskSizing': useDynamicRiskSizing,
        'riskPerTradePercent': riskPerTradePercent,
        'enableSessionFilter': enableSessionFilter,
        'sessionMode': sessionMode,
        'enableNewsShield': enableNewsShield,
        'sniperOnlyMode': sniperOnlyMode,
      };

  factory BotConfig.fromJson(Map<String, dynamic> json) {
    final modeStr = json['mode']?.toString() ?? 'paper';
    final parsedMode = ExecutionMode.values.firstWhere(
      (e) => e.name == modeStr,
      orElse: () => ExecutionMode.paper,
    );
    return BotConfig(
      mode: parsedMode,
      isAutoEnabled: json['isAutoEnabled'] == true,
      acceptedLocalResponsibility: json['acceptedLocalResponsibility'] == true,
      symbol: json['symbol']?.toString() ?? 'XAUUSD',
      timeframe: json['timeframe']?.toString() ?? '5m',
      lotSize: (json['lotSize'] as num?)?.toDouble() ?? 0.01,
      maxOpenPositions: (json['maxOpenPositions'] as num?)?.toInt() ?? 2,
      maxDailyLossPercent:
          (json['maxDailyLossPercent'] as num?)?.toDouble() ?? 3.0,
      moveToBreakevenAtTp1: json['moveToBreakevenAtTp1'] ?? true,
      cancelOppositePending: json['cancelOppositePending'] ?? true,
      metaApiToken: json['metaApiToken']?.toString() ?? '',
      metaApiAccountId: json['metaApiAccountId']?.toString() ?? '',
      metaApiBaseUrl: json['metaApiBaseUrl']?.toString() ??
          'https://mt-client-api-v1.london.agiliumtrade.ai',
      bridgeWebhookUrl: json['bridgeWebhookUrl']?.toString() ?? '',
      useDynamicRiskSizing: json['useDynamicRiskSizing'] == true,
      riskPerTradePercent:
          (json['riskPerTradePercent'] as num?)?.toDouble() ?? 1.0,
      enableSessionFilter: json['enableSessionFilter'] == true,
      sessionMode: json['sessionMode']?.toString() ?? 'LONDON_NY',
      enableNewsShield: json['enableNewsShield'] ?? true,
      sniperOnlyMode: json['sniperOnlyMode'] == true,
    );
  }
}

class ManagedPosition {
  final String id;
  final String symbol;
  final String direction; // BUY | SELL
  final String orderType; // MARKET | LIMIT
  final double lotSize;
  final double entryPrice;
  final double stopLoss;
  final double takeProfit1;
  final double takeProfit2;
  final double currentPrice;
  final double unrealizedPnl;
  final double realizedPnl;
  final String status; // PENDING | OPEN | CLOSED | CANCELLED
  final bool movedToBreakeven;
  final bool partialClosed;
  final int openedAtMs;
  final int? closedAtMs;
  final String closeReason;
  final String? externalTicketId;

  const ManagedPosition({
    required this.id,
    required this.symbol,
    required this.direction,
    required this.orderType,
    required this.lotSize,
    required this.entryPrice,
    required this.stopLoss,
    required this.takeProfit1,
    required this.takeProfit2,
    required this.currentPrice,
    this.unrealizedPnl = 0.0,
    this.realizedPnl = 0.0,
    this.status = 'OPEN',
    this.movedToBreakeven = false,
    this.partialClosed = false,
    required this.openedAtMs,
    this.closedAtMs,
    this.closeReason = '',
    this.externalTicketId,
  });

  bool get isBuy => direction.toUpperCase() == 'BUY';
  bool get isOpen => status == 'OPEN';
  bool get isPending => status == 'PENDING';

  ManagedPosition copyWith({
    double? entryPrice,
    double? stopLoss,
    double? takeProfit1,
    double? takeProfit2,
    double? currentPrice,
    double? unrealizedPnl,
    double? realizedPnl,
    String? status,
    bool? movedToBreakeven,
    bool? partialClosed,
    int? closedAtMs,
    String? closeReason,
    String? externalTicketId,
  }) {
    return ManagedPosition(
      id: id,
      symbol: symbol,
      direction: direction,
      orderType: orderType,
      lotSize: lotSize,
      entryPrice: entryPrice ?? this.entryPrice,
      stopLoss: stopLoss ?? this.stopLoss,
      takeProfit1: takeProfit1 ?? this.takeProfit1,
      takeProfit2: takeProfit2 ?? this.takeProfit2,
      currentPrice: currentPrice ?? this.currentPrice,
      unrealizedPnl: unrealizedPnl ?? this.unrealizedPnl,
      realizedPnl: realizedPnl ?? this.realizedPnl,
      status: status ?? this.status,
      movedToBreakeven: movedToBreakeven ?? this.movedToBreakeven,
      partialClosed: partialClosed ?? this.partialClosed,
      openedAtMs: openedAtMs,
      closedAtMs: closedAtMs ?? this.closedAtMs,
      closeReason: closeReason ?? this.closeReason,
      externalTicketId: externalTicketId ?? this.externalTicketId,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'symbol': symbol,
        'direction': direction,
        'orderType': orderType,
        'lotSize': lotSize,
        'entryPrice': entryPrice,
        'stopLoss': stopLoss,
        'takeProfit1': takeProfit1,
        'takeProfit2': takeProfit2,
        'currentPrice': currentPrice,
        'unrealizedPnl': unrealizedPnl,
        'realizedPnl': realizedPnl,
        'status': status,
        'movedToBreakeven': movedToBreakeven,
        'partialClosed': partialClosed,
        'openedAtMs': openedAtMs,
        'closedAtMs': closedAtMs,
        'closeReason': closeReason,
        'externalTicketId': externalTicketId,
      };

  factory ManagedPosition.fromJson(Map<String, dynamic> json) {
    return ManagedPosition(
      id: json['id']?.toString() ?? '',
      symbol: json['symbol']?.toString() ?? '',
      direction: json['direction']?.toString() ?? 'BUY',
      orderType: json['orderType']?.toString() ?? 'MARKET',
      lotSize: (json['lotSize'] as num?)?.toDouble() ?? 0.01,
      entryPrice: (json['entryPrice'] as num?)?.toDouble() ?? 0.0,
      stopLoss: (json['stopLoss'] as num?)?.toDouble() ?? 0.0,
      takeProfit1: (json['takeProfit1'] as num?)?.toDouble() ?? 0.0,
      takeProfit2: (json['takeProfit2'] as num?)?.toDouble() ?? 0.0,
      currentPrice: (json['currentPrice'] as num?)?.toDouble() ?? 0.0,
      unrealizedPnl: (json['unrealizedPnl'] as num?)?.toDouble() ?? 0.0,
      realizedPnl: (json['realizedPnl'] as num?)?.toDouble() ?? 0.0,
      status: json['status']?.toString() ?? 'OPEN',
      movedToBreakeven: json['movedToBreakeven'] == true,
      partialClosed: json['partialClosed'] == true,
      openedAtMs: (json['openedAtMs'] as num?)?.toInt() ?? 0,
      closedAtMs: (json['closedAtMs'] as num?)?.toInt(),
      closeReason: json['closeReason']?.toString() ?? '',
      externalTicketId: json['externalTicketId']?.toString(),
    );
  }
}

class ExecutionLogEntry {
  final int timestampMs;
  final String type; // INFO | TRADE | MANAGE | CANCEL | ALERT | ERROR
  final String message;

  const ExecutionLogEntry({
    required this.timestampMs,
    required this.type,
    required this.message,
  });

  Map<String, dynamic> toJson() => {
        'timestampMs': timestampMs,
        'type': type,
        'message': message,
      };

  factory ExecutionLogEntry.fromJson(Map<String, dynamic> json) {
    return ExecutionLogEntry(
      timestampMs: (json['timestampMs'] as num?)?.toInt() ?? 0,
      type: json['type']?.toString() ?? 'INFO',
      message: json['message']?.toString() ?? '',
    );
  }
}

class AccountSnapshot {
  final double balance;
  final double equity;
  final double dailyPnl;
  final String currency;
  final bool isConnected;
  final String statusMessage;

  const AccountSnapshot({
    this.balance = 10000.0,
    this.equity = 10000.0,
    this.dailyPnl = 0.0,
    this.currency = 'USD',
    this.isConnected = true,
    this.statusMessage = 'محاكاة MT5 المحلية نشطة',
  });
}
