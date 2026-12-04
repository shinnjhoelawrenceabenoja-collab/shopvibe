import 'package:flutter_test/flutter_test.dart';
import 'package:shopvibe/main.dart';

void main() {
  testWidgets('shows ShopVibe authentication form', (tester) async {
    await tester.pumpWidget(const ShopVibeApp());

    expect(find.text('ShopVibe'), findsOneWidget);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });
}
