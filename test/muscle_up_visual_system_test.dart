import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:future_project/theme/app_theme.dart';
import 'package:future_project/theme/muscle_up_motion.dart';
import 'package:future_project/widgets/muscle_up_ui.dart';

void main() {
  test('locked cinematic tokens remain exact and dark', () {
    expect(AppTheme.background, const Color(0xFF090908));
    expect(AppTheme.metallicGold, const Color(0xFFFFD45A));
    expect(AppTheme.brightGold, const Color(0xFFFFE27A));
    expect(AppTheme.deepGold, const Color(0xFFDFAF32));
    expect(AppTheme.lightTheme.brightness, Brightness.dark);
    expect(
      AppTheme.lightTheme.inputDecorationTheme.fillColor,
      AppTheme.fieldSurface,
    );
    expect(AppTheme.border, AppTheme.subtleBorder);
    expect(AppTheme.selectedSurface, const Color(0xFF211D13));
    final scheme = AppTheme.lightTheme.colorScheme;
    expect(scheme.surfaceContainer, AppTheme.card);
    expect(scheme.surfaceContainerHighest, AppTheme.fieldSurface);
    expect(scheme.primaryContainer, AppTheme.goldSurface);
  });

  test(
    'current sidebar navigation labels and icons remain in exact order',
    () async {
      final source = await File(
        'lib/screens/dashboard_screen.dart',
      ).readAsString();
      const entries = <String>[
        "icon: Icons.home_rounded, label: 'Home'",
        "icon: Icons.psychology_outlined,\n        label: 'Intelligent Coach'",
        "icon: Icons.watch_outlined, label: 'Wearables'",
        "icon: Icons.visibility_outlined, label: 'My Vision'",
        "icon: Icons.restaurant_outlined,\n        label: 'Calorie Scanner'",
      ];
      var previous = -1;
      for (final entry in entries) {
        final position = source.indexOf(entry);
        expect(
          position,
          greaterThan(previous),
          reason: '$entry moved or changed',
        );
        previous = position;
      }
    },
  );

  test('large Nutrition and Fridge structures remain dark', () async {
    final nutrition = await File(
      'lib/screens/nutrition_home_screen.dart',
    ).readAsString();
    final strategy = nutrition.substring(
      nutrition.indexOf('class _StrategyCard'),
      nutrition.indexOf('class _StrategyInlineMetric'),
    );
    expect(strategy, contains('AppTheme.elevatedSurface'));
    expect(strategy, contains('AppTheme.deepGold.withValues(alpha: .62)'));
    expect(strategy, isNot(contains('color: AppTheme.primaryGreen,')));

    final fridge = await File(
      'lib/screens/intelligent_fridge_screen.dart',
    ).readAsString();
    expect(fridge, contains('color: AppTheme.surface.withValues(alpha: .72)'));
    expect(fridge, contains('AppTheme.metallicGold.withValues(alpha: .9)'));
  });
  testWidgets('shared premium surface is borderless unless highlighted', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const Scaffold(
          body: MuscleUpPremiumCard(child: Text('Section content')),
        ),
      ),
    );
    final decorated = tester
        .widgetList<Container>(find.byType(Container))
        .firstWhere((container) => container.decoration is BoxDecoration);
    final decoration = decorated.decoration! as BoxDecoration;
    expect(decoration.border, isNull);
    expect(decoration.gradient, isA<LinearGradient>());
  });

  testWidgets('Motion V1 honors reduced motion', (tester) async {
    late BuildContext motionContext;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(
            builder: (context) {
              motionContext = context;
              return const MuscleUpEntrance(child: Text('Reduced'));
            },
          ),
        ),
      ),
    );
    expect(MuscleUpMotion.reduceMotion(motionContext), isTrue);
    expect(
      MuscleUpMotion.duration(motionContext, MuscleUpMotion.emphasis),
      Duration.zero,
    );
    expect(
      find.descendant(
        of: find.byType(MuscleUpEntrance),
        matching: find.byType(FadeTransition),
      ),
      findsNothing,
    );
    expect(find.text('Reduced'), findsOneWidget);
  });
}
