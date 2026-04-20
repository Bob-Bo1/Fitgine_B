import 'package:flutter_test/flutter_test.dart';

import 'package:fitgenie_b/app/fitgenie_app.dart';

void main() {
  testWidgets('FitGenie app renders wardrobe home', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const FitGenieApp());
    await tester.pumpAndSettle();

    expect(find.text('今日搭配提醒'), findsOneWidget);
    expect(find.text('一键生成今日穿搭'), findsOneWidget);
  });
}
