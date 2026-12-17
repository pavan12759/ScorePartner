import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/data/models/ai_models.dart';
import 'package:scorepatner/presentation/widgets/ai/ai_message_bubble.dart';

void main() {
  testWidgets('AIMessageBubble strips markdown bold, bullets, and headings cleanly',
      (tester) async {
    final msg = AIMessage(
      id: 'm1',
      role: 'assistant',
      content: '### Player Profile\n**Virat Kohli** stats:\n- **Role**: Batter',
      timestamp: DateTime(2026, 12, 17),
    );

    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          home: Scaffold(body: AIMessageBubble(message: msg)),
        ),
      ),
    );

    final richText = tester.widget<RichText>(
      find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('Virat Kohli')),
    );
    final rendered = richText.text.toPlainText();
    expect(rendered, contains('Player Profile'));
    expect(rendered, contains('Virat Kohli stats:'));
    expect(rendered, contains('• Role: Batter'));
    expect(rendered.contains('**'), isFalse);
    expect(rendered.contains('###'), isFalse);
  });
}
