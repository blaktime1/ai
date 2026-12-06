import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/theme/app_theme.dart';
import 'presentation/providers/market_provider.dart';
import 'presentation/providers/signals_provider.dart';
import 'presentation/providers/ai_analyze_provider.dart';
import 'presentation/providers/ai_chat_provider.dart';
import 'presentation/providers/execution_provider.dart';
import 'presentation/providers/settings_provider.dart';
import 'presentation/screens/main_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TradingChartAiApp());
}

class TradingChartAiApp extends StatelessWidget {
  const TradingChartAiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => MarketProvider()),
        ChangeNotifierProvider(create: (_) => SignalsProvider()),
        ChangeNotifierProvider(create: (_) => AiAnalyzeProvider()),
        ChangeNotifierProvider(create: (_) => AiChatProvider()),
        ChangeNotifierProvider(create: (_) => ExecutionProvider()),
      ],
      child: MaterialApp(
        title: 'AI TRADEX TRADING',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme,
        builder: (context, child) {
          return Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          );
        },
        home: const MainScreen(),
      ),
    );
  }
}
