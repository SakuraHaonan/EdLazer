import 'package:edlazer_nextgen/widgets/liquid_glass.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

void main() {
  testWidgets('liquid glass follows the pointer with a Plus glow, not a wash', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    try {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                height: 84,
                child: LiquidGlassPanel(
                  child: SizedBox.expand(child: Text('bar')),
                ),
              ),
            ),
          ),
        ),
      );

      final Finder panel = find.byType(LiquidGlassPanel);
      expect(panel, findsOneWidget);

      final Offset centre = tester.getCenter(panel);
      final TestGesture mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
      );
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);

      await mouse.moveTo(centre);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(find.byType(CustomPaint), findsWidgets);

      await mouse.moveTo(centre + const Offset(60, 0));
      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.takeException(), isNull);

      await mouse.moveTo(Offset.zero);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('touch platforms skip the pointer glow tracker', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                height: 84,
                child: LiquidGlassPanel(child: SizedBox.expand()),
              ),
            ),
          ),
        ),
      );

      expect(
        find.descendant(
          of: find.byType(LiquidGlassPanel),
          matching: find.byType(MouseRegion),
        ),
        findsNothing,
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('a finger drag pulls a refractive bubble along the glass', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                height: 84,
                child: LiquidGlassPanel(
                  child: SizedBox.expand(child: Text('bar')),
                ),
              ),
            ),
          ),
        ),
      );

      final Finder panel = find.byType(LiquidGlassPanel);
      final Rect rect = tester.getRect(panel);
      final TestGesture finger = await tester.startGesture(
        rect.centerLeft + const Offset(36, 0),
        kind: PointerDeviceKind.touch,
      );
      await tester.pump();
      expect(find.byKey(LiquidGlassPanel.fingerBubbleKey), findsNothing);

      await finger.moveBy(const Offset(140, 0));
      await tester.pump();
      final Positioned first = tester.widget<Positioned>(
        find.byKey(LiquidGlassPanel.fingerBubbleKey),
      );
      final LiquidGlass lens = tester.widget<LiquidGlass>(
        find.descendant(
          of: find.byKey(LiquidGlassPanel.fingerBubbleKey),
          matching: find.byType(LiquidGlass),
        ),
      );
      expect(lens.shape, isA<LiquidRoundedSuperellipse>());
      expect(
        (lens.shape as LiquidRoundedSuperellipse).borderRadius,
        LiquidGlassMetrics.selectedLoupeRadius,
      );
      final Size bubble = tester.getSize(
        find.byKey(LiquidGlassPanel.fingerBubbleKey),
      );
      expect(bubble.width, closeTo((320 - 12) / 5, 0.01));
      expect(bubble.height, LiquidGlassMetrics.selectedLoupeHeight);

      await finger.moveBy(const Offset(80, 0));
      await tester.pump();
      final Positioned later = tester.widget<Positioned>(
        find.byKey(LiquidGlassPanel.fingerBubbleKey),
      );
      expect(later.left!, greaterThan(first.left! + 40));

      await finger.up();
      await tester.pump();
      expect(find.byKey(LiquidGlassPanel.fingerBubbleKey), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
