import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../../core/constants/api_constants.dart';
import '../models/ai_analysis_result.dart';
import '../models/trade_signal.dart';
import '../models/candle_data.dart';
import '../models/chat_message.dart';
import '../models/learning_models.dart';
import 'technical_analysis_engine.dart';
import 'adaptive_learning_service.dart';
import 'scalping_engine.dart';

class AiTradingService {
  final http.Client _client = http.Client();
  final AdaptiveLearningService _learningService = AdaptiveLearningService();
  final ScalpingEngine _scalpingEngine = ScalpingEngine();

  bool _isScalpingTimeframe(String tf) {
    final clean = tf.toLowerCase().trim();
    return clean == '1m' || clean == '3m' || clean == '5m';
  }

  /// Comprehensive Live Chart Technical Analysis with Multi-Timeframe, Order Flow,
  /// Walk-Forward Micro-Backtest, and On-Device Self-Learning from Past Mistakes.
  Future<AiAnalysisResult> performDeepChartAnalysis({
    required String symbol,
    required String timeframe,
    required List<CandleData> liveCandles,
    List<CandleData> htf1hCandles = const [],
    List<CandleData> htf4hCandles = const [],
    List<CandleData> htf1dCandles = const [],
    OrderFlowSnapshot orderFlow = const OrderFlowSnapshot(),
    String? dataSourceWarning,
    Uint8List? chartImageBytes,
    required String apiKey,
    String preferredProvider = 'openai',
    bool recordOutcome = true,
  }) async {
    // Route micro-timeframes (1m, 3m, 5m) directly to the dedicated Scalping Engine
    if (_isScalpingTimeframe(timeframe)) {
      return await _scalpingEngine.analyzeScalp(
        symbol: symbol,
        timeframe: timeframe.toLowerCase().trim(),
        candles: liveCandles,
        anchor15mCandles: htf1hCandles,
        anchor1hCandles: htf4hCandles,
        orderFlow: orderFlow,
        dataSourceWarning: dataSourceWarning,
        recordOutcome: recordOutcome,
      );
    }

    // 1. Auto-resolve past OPEN trades on this symbol against actual subsequent market candles
    final learningOutcome = await _learningService.autoResolvePendingTrades(
      symbol: symbol,
      timeframe: timeframe,
      liveCandles: liveCandles,
    );
    final weights = learningOutcome.updatedWeights;

    // 2. Evaluate Multi-Timeframe Alignment
    final mtfContext = TechnicalAnalysisEngine.evaluateMtf(
      primary: liveCandles,
      h1: htf1hCandles,
      h4: htf4hCandles,
      d1: htf1dCandles,
    );

    // 3. Run Walk-Forward Micro-Backtest on historical candles using current adaptive weights
    final backtest = TechnicalAnalysisEngine.runMicroBacktest(
      liveCandles,
      weights: weights,
    );

    // 4. Calculate full institutional indicators + SMC + OrderFlow + Weighted Decision
    final indicators = TechnicalAnalysisEngine.calculate(
      liveCandles,
      weights: weights,
      mtfContext: mtfContext,
      orderFlow: orderFlow,
      backtest: backtest,
    );

    final adaptiveMemory = await _learningService.buildAdaptiveMemoryPrompt(symbol, timeframe);
    final indicatorSummary = _buildRichQuantPrompt(
      indicators: indicators,
      mtf: mtfContext,
      orderFlow: orderFlow,
      backtest: backtest,
      adaptiveMemory: adaptiveMemory,
    );

    AiAnalysisResult result;

    // 5. If API Key is present, call OpenAI GPT-4o or Gemini Pro with the verified Quant Facts + Adaptive Memory
    if (apiKey.trim().isNotEmpty) {
      AiAnalysisResult? cloudResult;
      if (preferredProvider == 'gemini' || apiKey.startsWith('AIza')) {
        try {
          cloudResult = await _callGeminiDeepAnalysis(
            symbol,
            timeframe,
            indicators,
            indicatorSummary,
            chartImageBytes,
            apiKey,
            backtest: backtest,
            mtfContext: mtfContext,
            orderFlow: orderFlow,
            adaptiveWeights: weights,
            newlyResolvedCount: learningOutcome.newlyResolvedCount,
            dataSourceWarning: dataSourceWarning,
          );
        } catch (_) {}
      } else {
        try {
          cloudResult = await _callOpenAiDeepAnalysis(
            symbol,
            timeframe,
            indicators,
            indicatorSummary,
            chartImageBytes,
            apiKey,
            backtest: backtest,
            mtfContext: mtfContext,
            orderFlow: orderFlow,
            adaptiveWeights: weights,
            newlyResolvedCount: learningOutcome.newlyResolvedCount,
            dataSourceWarning: dataSourceWarning,
          );
        } catch (_) {}
      }
      result = cloudResult ??
          _generateDeterministicAnalysis(
            symbol,
            timeframe,
            indicators,
            liveCandles,
            backtest: backtest,
            mtfContext: mtfContext,
            orderFlow: orderFlow,
            adaptiveWeights: weights,
            newlyResolvedCount: learningOutcome.newlyResolvedCount,
            dataSourceWarning: dataSourceWarning,
          );
    } else {
      // 6. On-Device Quantitative Self-Learning Engine
      result = _generateDeterministicAnalysis(
        symbol,
        timeframe,
        indicators,
        liveCandles,
        backtest: backtest,
        mtfContext: mtfContext,
        orderFlow: orderFlow,
        adaptiveWeights: weights,
        newlyResolvedCount: learningOutcome.newlyResolvedCount,
        dataSourceWarning: dataSourceWarning,
      );
    }

    // 7. Record actionable BUY/SELL predictions into the local Self-Learning Journal
    if (recordOutcome && !result.primarySignal.isWait && liveCandles.isNotEmpty) {
      await _learningService.recordPrediction(
        symbol: symbol,
        timeframe: timeframe,
        direction: result.primarySignal.direction,
        entryPrice: result.primarySignal.entryFrom,
        stopLoss: result.primarySignal.stopLoss,
        takeProfit1: result.primarySignal.takeProfits.isNotEmpty
            ? result.primarySignal.takeProfits[0]
            : result.primarySignal.entryFrom,
        takeProfit2: result.primarySignal.takeProfits.length > 1
            ? result.primarySignal.takeProfits[1]
            : result.primarySignal.entryFrom,
        factorScores: indicators.factorScores,
      );
    }

    return result;
  }

  String _buildRichQuantPrompt({
    required TechnicalIndicators indicators,
    required MultiTimeframeContext mtf,
    required OrderFlowSnapshot orderFlow,
    required BacktestSummary backtest,
    required String adaptiveMemory,
  }) {
    final flowStr = orderFlow.hasCryptoOrderFlow
        ? 'OrderBook Imbalance: ${(orderFlow.bidAskImbalance * 100).toStringAsFixed(1)}% | Bid Wall: ${orderFlow.topBidWall} | Ask Wall: ${orderFlow.topAskWall} | Funding: ${orderFlow.fundingRate ?? "N/A"}'
        : (orderFlow.hasDxyContext
            ? 'DXY Dollar Index Trend: ${orderFlow.dxyTrend} (${orderFlow.dxyChangePct.toStringAsFixed(2)}%)'
            : 'OrderFlow: Price-Action Volume Mode');

    return '''
${indicators.toPromptSummary()}
🔄 توافق الأطر الزمنية الكبرى (MTF): ${mtf.summary} (Score: ${(mtf.alignmentScore * 100).toStringAsFixed(0)}%)
💧 تدفق السيولة والماكرو: $flowStr
📈 الاختبار التاريخي التلقائي على آخر ${backtest.sampleCandles} شمعة: الإشارات=${backtest.totalSignals} | نجح=${backtest.wins} | خسر=${backtest.losses} | WinRate=${backtest.winRate.toStringAsFixed(1)}% | ProfitFactor=${backtest.profitFactor.toStringAsFixed(2)}

$adaptiveMemory
''';
  }

  /// Visual Chart Screenshot Analysis (Screenshot Hub)
  Future<AiAnalysisResult> analyzeChartImage({
    required Uint8List imageBytes,
    required String apiKey,
    String category = 'Crypto',
    String timeframe = '15m-1h',
    List<CandleData> liveCandles = const [],
  }) async {
    final guessedSymbol = category == 'Forex'
        ? 'EURUSD'
        : (category.contains('Commodities') || category.contains('Gold') ? 'XAUUSD' : 'BTCUSDT');

    final weights = await _learningService.getWeights(guessedSymbol, timeframe);
    final ind = TechnicalAnalysisEngine.calculate(liveCandles, weights: weights);

    if (apiKey.trim().isNotEmpty) {
      final summary = liveCandles.isNotEmpty
          ? ind.toPromptSummary()
          : 'Analyze the uploaded trading chart screenshot visually in extreme precision.';
      if (apiKey.startsWith('AIza')) {
        try {
          return await _callGeminiDeepAnalysis(
            guessedSymbol,
            timeframe,
            ind,
            summary,
            imageBytes,
            apiKey,
            adaptiveWeights: weights,
          );
        } catch (_) {}
      } else {
        try {
          return await _callOpenAiDeepAnalysis(
            guessedSymbol,
            timeframe,
            ind,
            summary,
            imageBytes,
            apiKey,
            adaptiveWeights: weights,
          );
        } catch (_) {}
      }
    }

    if (liveCandles.isEmpty) {
      return AiAnalysisResult(
        symbol: guessedSymbol,
        indicators: ind,
        adaptiveWeights: weights,
        currentPrice: 0.0,
        primarySignal: PrimarySignal(
          direction: 'WAIT',
          orderType: 'WAIT_API_KEY',
          entryFrom: 0.0,
          entryTo: 0.0,
          stopLoss: 0.0,
          takeProfits: [0.0, 0.0, 0.0],
          setupDescription: 'تحليل لقطات الشاشة يتطلب مفتاح GPT-4o / Gemini أو استخدام التحليل المباشر للشارت',
          favourability: 0,
          reasoning:
              'لا نقوم بتخمين أسعار وهمية من الصور بدون نموذج رؤية حاسوبية (Vision AI). لتحليل الصور الحقيقي، أضف مفتاح Gemini المجاني أو OpenAI في الإعدادات، أو استخدم شاشة «الرسوم البيانية» للتحليل الكمي اللحظي المباشر.',
          generalAnalysis: 'تحقق من الإعدادات أو انتقل إلى تبويب «الرسوم البيانية» لتحليل $guessedSymbol بالبيانات الحية.',
        ),
        counterTrade: CounterTrade(
          direction: 'WAIT',
          orderType: 'NONE',
          entryFrom: 0.0,
          entryTo: 0.0,
          stopLoss: 0.0,
          takeProfit: 0.0,
          riskLevel: 'LOW',
          description: 'في انتظار ربط نموذج الرؤية الحاسوبية أو بيانات السوق المباشرة.',
        ),
        aiRecommendation: 'أضف مفتاح Gemini / OpenAI في الإعدادات لتفعيل قراءة الصور بالرؤية الحاسوبية.',
      );
    }

    return _generateDeterministicAnalysis(
      guessedSymbol,
      timeframe,
      ind,
      liveCandles,
      adaptiveWeights: weights,
    );
  }

  /// Call OpenAI GPT-4o with Full Vision, Quant Metrics & Adaptive Memory
  Future<AiAnalysisResult> _callOpenAiDeepAnalysis(
    String symbol,
    String timeframe,
    TechnicalIndicators indicators,
    String indicatorSummary,
    Uint8List? chartImageBytes,
    String apiKey, {
    BacktestSummary? backtest,
    MultiTimeframeContext? mtfContext,
    OrderFlowSnapshot? orderFlow,
    AdaptiveWeights? adaptiveWeights,
    int newlyResolvedCount = 0,
    String? dataSourceWarning,
  }) async {
    const systemPrompt = '''
You are an elite institutional algorithmic trading auditor.
You MUST ground every price level strictly in the provided mathematical indicators, Order Blocks, VWAP/VPOC, MTF context, and adaptive mistake memory.
If the market is ranging/choppy (ADX < 18) or MTF severely conflicts without a sweep, output direction "WAIT".
Output strictly JSON matching the required schema without markdown syntax.
''';

    final userText = '''
Asset Symbol: $symbol
Timeframe: $timeframe
Current Real-Time Price: ${indicators.currentPrice}

$indicatorSummary

Perform an exhaustive institutional audit:
1. Validate or veto the quantitative bias (BUY, SELL, or WAIT).
2. Set precise Entry Zone grounded in Order Blocks / FVG / VPOC.
3. Calculate Stop Loss beyond structural invalidation using ATR.
4. Provide 3 Take Profit targets (TP1, TP2, TP3).
5. Provide a Counter-Trade hedge setup.
6. Write all descriptions, reasoning, and recommendations in sharp professional Arabic.
''';

    final List<Map<String, dynamic>> userContent = [
      {"type": "text", "text": userText}
    ];

    if (chartImageBytes != null) {
      userContent.add({
        "type": "image_url",
        "image_url": {
          "url": "data:image/jpeg;base64,${base64Encode(chartImageBytes)}",
          "detail": "high"
        }
      });
    }

    final payload = {
      "model": "gpt-4o",
      "temperature": 0.15,
      "max_tokens": 1100,
      "response_format": {
        "type": "json_schema",
        "json_schema": {
          "name": "institutional_chart_analysis",
          "strict": true,
          "schema": {
            "type": "object",
            "properties": {
              "symbol": {"type": "string"},
              "primarySignal": {
                "type": "object",
                "properties": {
                  "direction": {"type": "string", "enum": ["BUY", "SELL", "WAIT"]},
                  "orderType": {"type": "string", "enum": ["MARKET_BUY", "MARKET_SELL", "BUY_LIMIT", "SELL_LIMIT", "WAIT_CONFIRMATION"]},
                  "entryZone": {
                    "type": "object",
                    "properties": {"from": {"type": "number"}, "to": {"type": "number"}},
                    "required": ["from", "to"],
                    "additionalProperties": false
                  },
                  "stopLoss": {"type": "number"},
                  "takeProfits": {
                    "type": "array",
                    "items": {"type": "number"},
                    "minItems": 3,
                    "maxItems": 3
                  },
                  "setupDescription": {"type": "string"},
                  "favourability": {"type": "integer"},
                  "reasoning": {"type": "string"},
                  "generalAnalysis": {"type": "string"}
                },
                "required": ["direction", "orderType", "entryZone", "stopLoss", "takeProfits", "setupDescription", "favourability", "reasoning", "generalAnalysis"],
                "additionalProperties": false
              },
              "counterTrade": {
                "type": "object",
                "properties": {
                  "direction": {"type": "string", "enum": ["BUY", "SELL", "WAIT"]},
                  "orderType": {"type": "string", "enum": ["MARKET_BUY", "MARKET_SELL", "BUY_LIMIT", "SELL_LIMIT", "NONE"]},
                  "entryZone": {
                    "type": "object",
                    "properties": {"from": {"type": "number"}, "to": {"type": "number"}},
                    "required": ["from", "to"],
                    "additionalProperties": false
                  },
                  "stopLoss": {"type": "number"},
                  "takeProfit": {"type": "number"},
                  "riskLevel": {"type": "string", "enum": ["LOW", "MODERATE", "HIGH"]},
                  "description": {"type": "string"}
                },
                "required": ["direction", "orderType", "entryZone", "stopLoss", "takeProfit", "riskLevel", "description"],
                "additionalProperties": false
              },
              "aiRecommendation": {
                "type": "object",
                "properties": {"text": {"type": "string"}},
                "required": ["text"],
                "additionalProperties": false
              }
            },
            "required": ["symbol", "primarySignal", "counterTrade", "aiRecommendation"],
            "additionalProperties": false
          }
        }
      },
      "messages": [
        {"role": "system", "content": systemPrompt},
        {"role": "user", "content": userContent}
      ]
    };

    final response = await _client
        .post(
          Uri.parse(ApiConstants.openAiCompletions),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final rawContent = data['choices'][0]['message']['content'];
      final parsed = jsonDecode(rawContent);
      return AiAnalysisResult.fromJson(
        parsed,
        indicators: indicators,
        currentPrice: indicators.currentPrice,
        backtest: backtest,
        mtfContext: mtfContext,
        orderFlow: orderFlow,
        adaptiveWeights: adaptiveWeights,
        newlyResolvedCount: newlyResolvedCount,
        dataSourceWarning: dataSourceWarning,
      );
    }

    return _generateDeterministicAnalysis(
      symbol,
      timeframe,
      indicators,
      [],
      backtest: backtest,
      mtfContext: mtfContext,
      orderFlow: orderFlow,
      adaptiveWeights: adaptiveWeights,
      newlyResolvedCount: newlyResolvedCount,
      dataSourceWarning: dataSourceWarning,
    );
  }

  /// Call Google Gemini Pro with Quant Facts & Adaptive Memory
  Future<AiAnalysisResult> _callGeminiDeepAnalysis(
    String symbol,
    String timeframe,
    TechnicalIndicators indicators,
    String indicatorSummary,
    Uint8List? chartImageBytes,
    String apiKey, {
    BacktestSummary? backtest,
    MultiTimeframeContext? mtfContext,
    OrderFlowSnapshot? orderFlow,
    AdaptiveWeights? adaptiveWeights,
    int newlyResolvedCount = 0,
    String? dataSourceWarning,
  }) async {
    final url =
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-pro:generateContent?key=$apiKey';

    final prompt = '''
You are an institutional algorithmic trading auditor. Analyze $symbol ($timeframe).
Current Price: ${indicators.currentPrice}
$indicatorSummary

Respond ONLY in valid JSON matching this schema:
{
  "symbol": "$symbol",
  "primarySignal": {
    "direction": "BUY" or "SELL" or "WAIT",
    "orderType": "MARKET_BUY" or "MARKET_SELL" or "BUY_LIMIT" or "SELL_LIMIT" or "WAIT_CONFIRMATION",
    "entryZone": {"from": number, "to": number},
    "stopLoss": number,
    "takeProfits": [number, number, number],
    "setupDescription": string in Arabic,
    "favourability": integer (0-100),
    "reasoning": string in Arabic,
    "generalAnalysis": string in Arabic
  },
  "counterTrade": {
    "direction": "BUY" or "SELL" or "WAIT",
    "orderType": "MARKET_BUY" or "MARKET_SELL" or "NONE",
    "entryZone": {"from": number, "to": number},
    "stopLoss": number,
    "takeProfit": number,
    "riskLevel": "LOW" or "MODERATE" or "HIGH",
    "description": string in Arabic
  },
  "aiRecommendation": {
    "text": string in Arabic
  }
}
''';

    final List<Map<String, dynamic>> parts = [
      {"text": prompt}
    ];

    if (chartImageBytes != null) {
      parts.add({
        "inline_data": {
          "mime_type": "image/jpeg",
          "data": base64Encode(chartImageBytes)
        }
      });
    }

    final payload = {
      "contents": [
        {"parts": parts}
      ],
      "generationConfig": {
        "temperature": 0.15,
        "response_mime_type": "application/json"
      }
    };

    final response = await _client
        .post(
          Uri.parse(url),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final rawText = data['candidates'][0]['content']['parts'][0]['text'];
      final cleanJson = rawText.replaceAll('```json', '').replaceAll('```', '').trim();
      final parsed = jsonDecode(cleanJson);
      return AiAnalysisResult.fromJson(
        parsed,
        indicators: indicators,
        currentPrice: indicators.currentPrice,
        backtest: backtest,
        mtfContext: mtfContext,
        orderFlow: orderFlow,
        adaptiveWeights: adaptiveWeights,
        newlyResolvedCount: newlyResolvedCount,
        dataSourceWarning: dataSourceWarning,
      );
    }

    return _generateDeterministicAnalysis(
      symbol,
      timeframe,
      indicators,
      [],
      backtest: backtest,
      mtfContext: mtfContext,
      orderFlow: orderFlow,
      adaptiveWeights: adaptiveWeights,
      newlyResolvedCount: newlyResolvedCount,
      dataSourceWarning: dataSourceWarning,
    );
  }

  /// High-Precision Mathematical Quantitative Analysis (On-Device Self-Learning Core)
  AiAnalysisResult _generateDeterministicAnalysis(
    String symbol,
    String timeframe,
    TechnicalIndicators ind,
    List<CandleData> candles, {
    BacktestSummary? backtest,
    MultiTimeframeContext? mtfContext,
    OrderFlowSnapshot? orderFlow,
    AdaptiveWeights? adaptiveWeights,
    int newlyResolvedCount = 0,
    String? dataSourceWarning,
  }) {
    final price = ind.currentPrice;
    if (price <= 0) {
      return AiAnalysisResult(
        symbol: symbol,
        indicators: ind,
        currentPrice: 0.0,
        backtest: backtest,
        mtfContext: mtfContext,
        orderFlow: orderFlow,
        adaptiveWeights: adaptiveWeights,
        newlyResolvedCount: newlyResolvedCount,
        dataSourceWarning: dataSourceWarning ?? 'تعذر جلب بيانات الشموع الحية لهذا الأصل حالياً.',
        primarySignal: PrimarySignal(
          direction: 'WAIT',
          orderType: 'WAIT_DATA',
          entryFrom: 0.0,
          entryTo: 0.0,
          stopLoss: 0.0,
          takeProfits: [0.0, 0.0, 0.0],
          setupDescription: 'لا توجد بيانات حية كافية لتوليد صفقة حقيقية',
          favourability: 0,
          reasoning: 'يرفض المحرك الكمي إصدار توصيات مبنية على افتراضات عند انقطاع مزود الأسعار.',
          generalAnalysis: 'تحقق من الاتصال بالإنترنت أو اختر زوجاً من Binance للحصول على تدفق لحظي.',
        ),
        counterTrade: CounterTrade(
          direction: 'WAIT',
          orderType: 'NONE',
          entryFrom: 0.0,
          entryTo: 0.0,
          stopLoss: 0.0,
          takeProfit: 0.0,
          riskLevel: 'LOW',
          description: 'لا يوجد تحوط بدون بيانات سعرية حقيقية.',
        ),
        aiRecommendation: 'انتظر استعادة تدفق البيانات قبل اتخاذ أي قرار مالي.',
      );
    }

    // Handle WAIT decision explicitly (Choppy Market / MTF Conflict / Poor Backtest)
    if (ind.recommendedDecision == 'WAIT') {
      return AiAnalysisResult(
        symbol: symbol,
        indicators: ind,
        currentPrice: price,
        backtest: backtest,
        mtfContext: mtfContext,
        orderFlow: orderFlow,
        adaptiveWeights: adaptiveWeights,
        newlyResolvedCount: newlyResolvedCount,
        dataSourceWarning: dataSourceWarning,
        primarySignal: PrimarySignal(
          direction: 'WAIT',
          orderType: 'WAIT_CONFIRMATION',
          entryFrom: ind.support1,
          entryTo: ind.resistance1,
          stopLoss: ind.support2,
          takeProfits: [ind.resistance1, ind.resistance2, ind.resistance2 + ind.atr],
          setupDescription: 'وضع حماية رأس المال (WAIT) — السوق لا يوفر أفضلية إحصائية الآن',
          favourability: ind.confidenceScore,
          reasoning:
              '${ind.waitReason}\n\n• المقاومة المنتظر اختراقها للشراء: ${ind.resistance1.toStringAsFixed(2)}\n• الدعم المنتظر كسره للبيع: ${ind.support1.toStringAsFixed(2)}\n• نقطة تمركز السيولة (VPOC): ${ind.vpoc.toStringAsFixed(2)}',
          generalAnalysis:
              'قوة الاتجاه ADX=${ind.adx.toStringAsFixed(1)}، توافق الأطر الكبرى: ${mtfContext?.summary ?? "غير متاح"}. تفادي الدخول العشوائي في الأسواق العرضية هو ما يميز الخوارزمية الاحترافية.',
        ),
        counterTrade: CounterTrade(
          direction: 'WAIT',
          orderType: 'NONE',
          entryFrom: ind.resistance1,
          entryTo: ind.support1,
          stopLoss: ind.vpoc,
          takeProfit: ind.resistance2,
          riskLevel: 'LOW',
          description: 'انتظر إغلاق شمعة كاملة خارج النطاق [${ind.support1.toStringAsFixed(2)} - ${ind.resistance1.toStringAsFixed(2)}] مع ارتفاع حجم التداول.',
        ),
        aiRecommendation:
            'التوصية الصارمة: البقاء خارج السوق الآن (Cash is a Position) حتى تأكيد كسر الهيكل أو استعادة قوة الاتجاه ADX > 20.',
      );
    }

    final isBullish = ind.recommendedDecision == 'BUY';

    // Anchor entry around Valid Order Block or VWAP/Price pullbacks
    double entryFrom;
    double entryTo;
    if (isBullish) {
      if (ind.hasValidOrderBlock && ind.orderBlockHigh <= price && (price - ind.orderBlockHigh) <= ind.atr * 2.0) {
        entryFrom = ind.orderBlockLow;
        entryTo = min(price, ind.orderBlockHigh);
      } else {
        entryFrom = price - (ind.atr * 0.35);
        entryTo = price;
      }
    } else {
      if (ind.hasValidOrderBlock && ind.orderBlockLow >= price && (ind.orderBlockLow - price) <= ind.atr * 2.0) {
        entryFrom = max(price, ind.orderBlockLow);
        entryTo = ind.orderBlockHigh;
      } else {
        entryFrom = price;
        entryTo = price + (ind.atr * 0.35);
      }
    }

    final rawSl = isBullish
        ? min(ind.support1, entryFrom) - (ind.atr * 0.9)
        : max(ind.resistance1, entryTo) + (ind.atr * 0.9);
    final minRisk = max(ind.atr * 1.1, price * 0.0025);
    final stopLoss = isBullish
        ? min(rawSl, price - minRisk)
        : max(rawSl, price + minRisk);

    final risk = (price - stopLoss).abs();
    final tp1 = isBullish ? (price + (risk * 1.5)) : (price - (risk * 1.5));
    final tp2 = isBullish ? (price + (risk * 2.4)) : (price - (risk * 2.4));
    final tp3 = isBullish ? (price + (risk * 3.8)) : (price - (risk * 3.8));

    final counterEntry = isBullish ? (stopLoss - (ind.atr * 0.15)) : (stopLoss + (ind.atr * 0.15));
    final counterSL = isBullish ? (stopLoss + (ind.atr * 0.85)) : (stopLoss - (ind.atr * 0.85));
    final counterTP = isBullish ? (price - (risk * 2.5)) : (price + (risk * 2.5));

    final score = ind.confidenceScore;

    final setupName = isBullish
        ? (ind.liquiditySweep == 'BULLISH_SWEEP'
            ? 'كنس سيولة صاعد + ارتداد مؤسسي (${ind.structureBreak})'
            : 'توافق هيكلي صاعد (${ind.hasValidOrderBlock ? ind.orderBlockType : ind.dominantCandlePattern})')
        : (ind.liquiditySweep == 'BEARISH_SWEEP'
            ? 'كنس سيولة هابط + تصريف مؤسسي (${ind.structureBreak})'
            : 'توافق هيكلي هابط (${ind.hasValidOrderBlock ? ind.orderBlockType : ind.dominantCandlePattern})');

    final mtfNote = mtfContext != null ? 'توافق الأطر (${mtfContext.summary})' : '';
    final btNote = (backtest != null && backtest.totalSignals > 0)
        ? 'نسبة النجاح في الاختبار التاريخي لآخر ${backtest.sampleCandles} شمعة بلغت ${backtest.winRate.toStringAsFixed(1)}% (معامل ربح ${backtest.profitFactor.toStringAsFixed(2)}).'
        : '';

    final reasoningText = isBullish
        ? 'محرك الأوزان التكيفي رجّح الشراء بصافي تصويت ${(ind.netWeightedScore * 100).toStringAsFixed(1)}%. $mtfNote. السعر (${price.toStringAsFixed(2)}) يتفاعل مع منطقة الطلب [${ind.orderBlockLow.toStringAsFixed(2)} - ${ind.orderBlockHigh.toStringAsFixed(2)}] ونقطة تمركز الحجم VPOC (${ind.vpoc.toStringAsFixed(2)}). مؤشر Wilder RSI عند ${ind.rsi.toStringAsFixed(1)} و ADX عند ${ind.adx.toStringAsFixed(1)}. $btNote'
        : 'محرك الأوزان التكيفي رجّح البيع بصافي تصويت ${(ind.netWeightedScore * 100).toStringAsFixed(1)}%. $mtfNote. السعر (${price.toStringAsFixed(2)}) يواجه ضغط عرض مؤسسي قرب [${ind.orderBlockLow.toStringAsFixed(2)} - ${ind.orderBlockHigh.toStringAsFixed(2)}] تحت VWAP (${ind.vwap.toStringAsFixed(2)}). مؤشر Wilder RSI عند ${ind.rsi.toStringAsFixed(1)} و ADX عند ${ind.adx.toStringAsFixed(1)}. $btNote';

    final learnedCount = adaptiveWeights?.totalTrades ?? 0;
    final generalAnalysisText =
        'البنية على إطار ($timeframe): ${ind.trendDirection}. تغير الحجم: ${ind.volumeChange.toStringAsFixed(1)}%. سجل التعلّم الذاتي المحلي قيّم $learnedCount صفقة سابقة على هذا الزوج بنسبة نجاح ${adaptiveWeights?.winRate.toStringAsFixed(1) ?? "0.0"}%.';

    return AiAnalysisResult(
      symbol: symbol,
      indicators: ind,
      currentPrice: price,
      backtest: backtest,
      mtfContext: mtfContext,
      orderFlow: orderFlow,
      adaptiveWeights: adaptiveWeights,
      newlyResolvedCount: newlyResolvedCount,
      dataSourceWarning: dataSourceWarning,
      primarySignal: PrimarySignal(
        direction: isBullish ? 'BUY' : 'SELL',
        orderType: isBullish ? 'BUY_LIMIT' : 'SELL_LIMIT',
        entryFrom: entryFrom,
        entryTo: entryTo,
        stopLoss: stopLoss,
        takeProfits: [tp1, tp2, tp3],
        setupDescription: setupName,
        favourability: score,
        reasoning: reasoningText,
        generalAnalysis: generalAnalysisText,
      ),
      counterTrade: CounterTrade(
        direction: isBullish ? 'SELL' : 'BUY',
        orderType: isBullish ? 'SELL_STOP' : 'BUY_STOP',
        entryFrom: counterEntry,
        entryTo: counterEntry,
        stopLoss: counterSL,
        takeProfit: counterTP,
        riskLevel: 'MODERATE',
        description:
            'صفقة تحوطية تلقائية تُفعّل فقط عند كسر وإغلاق شمعة خلف مستوى الإلغاء (${stopLoss.toStringAsFixed(2)}).',
      ),
      aiRecommendation:
          'درجة الثقة الموزونة $score% | نسبة المخاطرة للعائد 1:2.4. التزم بمخاطرة لا تتعدى 1.5% من المحفظة وانقل الوقف لنقطة الدخول عند ملامسة TP1.',
    );
  }

  /// Automated Signals Scanner using Deep Candles, Adaptive Weights & Micro-Backtest
  Future<TradeSignal> generateSignalFromCandles({
    required String symbol,
    required String timeframe,
    required List<CandleData> candles,
    required String apiKey,
    double currentPrice = 0.0,
  }) async {
    if (_isScalpingTimeframe(timeframe)) {
      final scalpResult = await _scalpingEngine.analyzeScalp(
        symbol: symbol,
        timeframe: timeframe.toLowerCase().trim(),
        candles: candles,
      );
      final p = scalpResult.primarySignal;
      final bt = scalpResult.backtest;
      return TradeSignal(
        symbol: symbol,
        direction: p.direction,
        riskLevel: p.isWait ? 'Low' : 'High',
        entry: p.isWait ? 'انتظار الفلتر' : p.entryFrom.toStringAsFixed(2),
        stopLoss: p.stopLoss.toStringAsFixed(2),
        takeProfit1: p.takeProfits[0].toStringAsFixed(2),
        takeProfit2: p.takeProfits[1].toStringAsFixed(2),
        timestamp: DateTime.now(),
        currentPrice: currentPrice > 0 ? currentPrice : scalpResult.currentPrice,
        backtestWinRate: (bt != null && bt.totalSignals > 0) ? bt.winRate : null,
        reasonNote: p.setupDescription,
      );
    }

    final outcome = await _learningService.autoResolvePendingTrades(
      symbol: symbol,
      timeframe: timeframe,
      liveCandles: candles,
    );
    final weights = outcome.updatedWeights;
    final backtest = TechnicalAnalysisEngine.runMicroBacktest(candles, weights: weights);
    final ind = TechnicalAnalysisEngine.calculate(candles, weights: weights, backtest: backtest);
    final analysis = _generateDeterministicAnalysis(
      symbol,
      timeframe,
      ind,
      candles,
      backtest: backtest,
      adaptiveWeights: weights,
    );
    final primary = analysis.primarySignal;

    if (!primary.isWait && candles.isNotEmpty) {
      await _learningService.recordPrediction(
        symbol: symbol,
        timeframe: timeframe,
        direction: primary.direction,
        entryPrice: primary.entryFrom,
        stopLoss: primary.stopLoss,
        takeProfit1: primary.takeProfits[0],
        takeProfit2: primary.takeProfits[1],
        factorScores: ind.factorScores,
      );
    }

    return TradeSignal(
      symbol: symbol,
      direction: primary.direction,
      riskLevel: ind.atr > (currentPrice * 0.02) ? 'High' : (primary.isWait ? 'Low' : 'Medium'),
      entry: primary.isWait ? 'انتظار الكسر' : primary.entryFrom.toStringAsFixed(2),
      stopLoss: primary.stopLoss.toStringAsFixed(2),
      takeProfit1: primary.takeProfits[0].toStringAsFixed(2),
      takeProfit2: primary.takeProfits[1].toStringAsFixed(2),
      timestamp: DateTime.now(),
      currentPrice: currentPrice > 0 ? currentPrice : ind.currentPrice,
      backtestWinRate: backtest.totalSignals > 0 ? backtest.winRate : null,
      reasonNote: primary.isWait ? ind.waitReason : primary.setupDescription,
    );
  }

  /// AI Chat Assistant
  Future<String> sendChatMessage({
    required List<ChatMessage> history,
    required String newMessage,
    required String apiKey,
  }) async {
    if (apiKey.trim().isNotEmpty) {
      try {
        final payload = {
          "model": "gpt-4o",
          "max_tokens": 600,
          "messages": [
            {"role": "system", "content": ApiConstants.tradingChatSystemPrompt},
            ...history.take(8).map((m) => {"role": m.role, "content": m.content}),
            {"role": "user", "content": newMessage}
          ]
        };

        final response = await _client
            .post(
              Uri.parse(ApiConstants.openAiCompletions),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $apiKey',
              },
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 25));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          return data['choices'][0]['message']['content'];
        }
      } catch (_) {}
    }

    return "📊 **القواعد الكمية للنظام التكيفي:**\n\n"
        "1. **رفض التذبذب العرضي (`WAIT`):** إذا هبط مؤشر `ADX` تحت 18 أو تعاكست الأطر الكبرى (`1H / 4H`)، يمتنع النظام عن الدخول لحماية رأس المال.\n"
        "2. **التعلّم الذاتي من الأخطاء:** يتم تسجيل كل صفقة ومراجعتها ضد الشموع اللاحقة؛ المؤشر الذي يتسبب في ضرب وقف الخسارة يُخفض وزنه تلقائياً على ذلك الزوج.\n"
        "3. **إدارة المخاطر الصارمة:** وقف الخسارة يوضع دائماً خلف أقرب هيكل سعري + هامش `ATR`، مع نقل الوقف لنقطة الدخول فور تحقيق الهدف الأول `TP1`.";
  }
}
