import 'package:flutter_test/flutter_test.dart';
import 'package:trading_chart_ai/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const TradingChartAiApp());
    expect(find.text('AI TRADEX TRADING'), findsWidgets);
  });
}
