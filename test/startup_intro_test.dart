import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:daybook/features/startup/startup_intro.dart';

void main() {
  testWidgets('intro blocks taps, finishes, and does not replay on rebuild', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    var taps = 0;
    Widget app() => MaterialApp(
      home: StartupIntro(
        child: Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => taps++,
              child: const Text('Home action'),
            ),
          ),
        ),
      ),
    );
    await t.pumpWidget(app());
    expect(find.text('Dad’s accounts. Dad’s rules.'), findsOneWidget);
    await t.tap(find.text('Home action'), warnIfMissed: false);
    expect(taps, 0);
    await t.runAsync(
      () => precacheImage(
        const AssetImage('assets/branding/dad-intro.jpg'),
        t.element(find.byType(StartupIntro)),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Dad’s accounts. Dad’s rules.'), findsNothing);
    await t.tap(find.text('Home action'));
    expect(taps, 1);
    await t.pumpWidget(app());
    expect(find.text('Dad’s accounts. Dad’s rules.'), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets('reduced motion opens home immediately', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: StartupIntro(child: Scaffold(body: Text('Home'))),
        ),
      ),
    );
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Dad’s accounts. Dad’s rules.'), findsNothing);
    expect(t.hasRunningAnimations, isFalse);
  });
  testWidgets('disposing during the entrance is safe', (t) async {
    await t.pumpWidget(
      const MaterialApp(home: StartupIntro(child: Scaffold())),
    );
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}
