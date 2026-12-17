import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/models/ai_models.dart';
import 'package:scorepatner/presentation/screens/ai/ai_chat_screen.dart';
import 'package:scorepatner/presentation/widgets/ai/ai_message_bubble.dart';
import 'package:scorepatner/presentation/widgets/ai/ai_quick_prompts.dart';
import 'package:scorepatner/presentation/widgets/ai/scorepartner_ai_logo.dart';

void main() {
  testWidgets('AIMessageBubble renders markdown bold, bullets, headings, code blocks, and copy action',
      (tester) async {
    final msg = AIMessage(
      id: 'm1',
      role: 'assistant',
      content: '### Player Profile\n**Virat Kohli** stats:\n- **Role**: Batter\n```python\nprint("hi")\n```',
      timestamp: DateTime(2026, 12, 17),
    );

    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(body: SingleChildScrollView(child: AIMessageBubble(message: msg))),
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
    expect(find.textContaining('print("hi")'), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);
    expect(find.byType(ScorePartnerAiLogo), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AIChatScreen & AIQuickPrompts render without overflow across 320x568@2x and 1440x900',
      (tester) async {
    for (final cfg in <(Size, double, ThemeData)>[
      (const Size(320, 568), 2.0, AppTheme.darkTheme),
      (const Size(1440, 900), 1.0, AppTheme.lightTheme),
    ]) {
      tester.view.physicalSize = cfg.$1;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => MediaQuery(
            data: MediaQueryData(
              size: cfg.$1,
              textScaler: TextScaler.linear(cfg.$2),
            ),
            child: MaterialApp(
              theme: cfg.$3,
              home: const AIChatScreen(),
            ),
          ),
        ),
      );

      await tester.pump();
      expect(find.byType(AIQuickPrompts), findsOneWidget);
      expect(find.byType(ScorePartnerAiLogo), findsWidgets);
      expect(find.text('Ask ScorePartner AI'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
