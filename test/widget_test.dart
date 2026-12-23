import 'package:daybook/app.dart';
import 'package:daybook/features/ledger/data/preview_ledger_repository.dart';
import 'package:daybook/features/ledger/domain/ledger_models.dart';
import 'package:daybook/features/ledger/domain/ledger_repository.dart';
import 'package:daybook/features/ledger/presentation/entry_sheets.dart';
import 'package:daybook/features/ledger/presentation/history_screen.dart';
import 'package:daybook/features/ledger/presentation/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> start(
    WidgetTester tester, {
    double width = 390,
    PreviewLedgerRepository? repository,
  }) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      DaybookApp(repository: repository ?? PreviewLedgerRepository()),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'vehicle full year and all time carry through totals and history',
    (tester) async {
      final repo = PreviewLedgerRepository();
      final year = DateTime.now().year - 1;
      for (final (id, vehicle, date) in [
        ('jan', 'Innova', '$year-01-01'),
        ('dec', 'Innova', '$year-12-31'),
        ('older', 'Innova', '${year - 1}-12-31'),
        ('other', 'Etios', '$year-01-01'),
      ]) {
        await repo.createEntry(
          id: id,
          accountId: vehicle,
          draft: EntryDraft(
            type: EntryType.spent,
            amount: Money.fromPaise(10000),
            name: 'Trip $id',
            date: date,
            details: const [],
          ),
        );
      }
      await start(tester, width: 350, repository: repo);
      await tester.scrollUntilVisible(
        find.text('Innova'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      Future<void> tap(Finder target) async {
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Innova'));
      await tap(find.text(period(DateTime.now())));
      await tap(find.text('Custom year'));
      expect(find.byType(YearPicker), findsOneWidget);
      await tap(find.text('$year'));
      expect(find.text('₹200'), findsOneWidget);
      await tap(find.text('View expenses'));
      expect(find.text('Full year · $year'), findsNWidgets(2));
      expect(find.text('Trip dec'), findsOneWidget);
      expect(find.text('Trip jan'), findsOneWidget);
      expect(find.text('Trip other'), findsNothing);
      await tap(find.text('Full year · $year').first);
      await tap(find.text('All time'));
      expect(find.text('₹9,850'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Trip older');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('Trip older'), findsWidgets);
      expect(find.text('₹100'), findsOneWidget);
      await tap(find.byTooltip('Go back'));
      expect(find.text('All time'), findsOneWidget);
      expect(find.text('₹9,850'), findsOneWidget);
      await tap(find.text('All time'));
      await tap(find.text('Jan'));
      expect(find.text('January ${year + 1}'), findsOneWidget);
    },
  );
  testWidgets('whole total cards open the matching entry list', (tester) async {
    await start(tester);
    await tester.scrollUntilVisible(
      find.text('Innova'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Innova'));
    await tester.pumpAndSettle();
    for (final title in ['Money received', 'Money spent', 'Balance']) {
      for (final tapAmount in [true, false]) {
        final card = find.byKey(ValueKey('total-card-$title'));
        await tester.ensureVisible(card);
        await tester.pumpAndSettle();
        final bounds = tester.getRect(card);
        // Exercise the amount area and blank bottom padding, away from the arrow.
        await tester.tapAt(
          tapAmount
              ? Offset(bounds.left + 65, bounds.bottom - 30)
              : Offset(bounds.center.dx, bounds.bottom - 5),
        );
        await tester.pumpAndSettle();
        final history = tester.widget<HistoryScreen>(
          find.byType(HistoryScreen),
        );
        expect(history.account.name, 'Innova');
        expect(history.selection.month, DateTime.now().month);
        expect(
          history.type,
          title == 'Money received'
              ? EntryType.received
              : title == 'Money spent'
              ? EntryType.spent
              : null,
        );
        expect(
          find.text('Diesel'),
          title == 'Money received' ? findsNothing : findsOneWidget,
        );
        expect(
          find.text('Chennai airport trip'),
          title == 'Money spent' ? findsNothing : findsOneWidget,
        );
        Navigator.of(tester.element(find.byType(HistoryScreen))).pop();
        await tester.pumpAndSettle();
      }
    }
    expect(tester.takeException(), isNull);
  });
  testWidgets('entry cards remain readable on a narrow phone', (tester) async {
    await start(tester, width: 320);
    await tester.scrollUntilVisible(
      find.text('Innova'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Innova'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View expenses'));
    await tester.pumpAndSettle();
    expect(find.text('Tap an entry to view or edit it.'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Diesel'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Export CSV'), findsNothing);
    expect(find.textContaining('Indian Oil'), findsNothing);
    final amount = find.text('− ₹3,200');
    final reason = find.text('Diesel');
    expect(
      tester.getTopLeft(amount).dy,
      lessThan(tester.getTopLeft(reason).dy),
    );
    expect(
      tester.widget<Text>(amount).style!.fontSize,
      greaterThan(tester.widget<Text>(reason).style!.fontSize!),
    );
    await tester.tap(find.text('Diesel'));
    await tester.pumpAndSettle();
    expect(find.text('Indian Oil, Adyar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('delete confirmation, updated total and Undo', (tester) async {
    final repo = PreviewLedgerRepository();
    await start(tester, repository: repo);
    await tester.scrollUntilVisible(
      find.text('Innova'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Innova'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View expenses'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Diesel'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Delete entry'));
    await tester.tap(find.text('Delete entry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.deletedIds, isEmpty);
    await tester.tap(find.text('Diesel'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Delete entry'));
    await tester.tap(find.text('Delete entry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Diesel'), findsNothing);
    expect(find.text('₹6,350'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Diesel'), findsOneWidget);
    expect(find.text('₹9,550'), findsOneWidget);
    expect(repo.deletedIds, isEmpty);
    expect(tester.takeException(), isNull);
  });
  testWidgets('phone navigation, filtered totals, search, details and edit', (
    tester,
  ) async {
    await start(tester);
    await tester.scrollUntilVisible(
      find.text('Innova'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Innova'));
    await tester.pumpAndSettle();
    expect(find.text('₹56,500'), findsOneWidget);
    expect(find.text('₹9,550'), findsOneWidget);
    await tester.tap(find.text('View expenses'));
    await tester.pumpAndSettle();
    expect(find.text('Diesel'), findsOneWidget);
    expect(find.text('Chennai airport trip'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Diesel');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('₹3,200'), findsOneWidget);
    expect(find.text('Oil change & service'), findsNothing);
    await tester.tap(find.text('Diesel').last);
    await tester.pumpAndSettle();
    expect(find.text('Indian Oil, Adyar'), findsOneWidget);
    await tester.tap(find.text('Edit entry'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('entry-amount')), '3300.25');
    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('₹3,300.25'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('creates an independent account on a narrow phone', (
    tester,
  ) async {
    final repo = PreviewLedgerRepository();
    await start(tester, width: 320, repository: repo);
    await tester.scrollUntilVisible(
      find.text('Add account'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Personal');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Personal'), findsOneWidget);
    expect(repo.accounts.last.name, 'Personal');
    expect(find.text('₹0'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });
  testWidgets('failed save keeps the amount and name in the sheet', (
    tester,
  ) async {
    final repo = _FailingRepository();
    await start(tester, repository: repo);
    await tester.scrollUntilVisible(
      find.text('Innova'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Innova'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.widgetWithText(FilledButton, 'Money received'),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Money received'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('entry-amount')), '250');
    await tester.enterText(find.byKey(const Key('entry-name')), 'Airport');
    await tester.ensureVisible(find.text('Save entry'));
    await tester.tap(find.text('Save entry'));
    await tester.pumpAndSettle();
    expect(find.byType(EntryEditor), findsOneWidget);
    expect(find.text('Airport'), findsOneWidget);
    expect(find.text('250'), findsOneWidget);
    await tester.ensureVisible(find.text('Save entry'));
    await tester.tap(find.text('Save entry'));
    await tester.pumpAndSettle();
    expect(repo.ids.length, 2);
    expect(repo.ids.toSet().length, 1);
    expect(tester.takeException(), isNull);
  });
  testWidgets('new entry saves custom details to the selected account', (
    tester,
  ) async {
    final repo = PreviewLedgerRepository();
    await start(tester, repository: repo);
    await tester.scrollUntilVisible(
      find.text('Kia Carens'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Kia Carens'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.widgetWithText(OutlinedButton, 'Money spent'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.widgetWithText(OutlinedButton, 'Money spent'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('entry-amount')), '250.75');
    await tester.enterText(find.byKey(const Key('entry-name')), 'Toll');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Detail name'),
      'Route',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Write anything…'),
      'Chennai',
    );
    await tester.ensureVisible(find.text('Save entry'));
    await tester.tap(find.text('Save entry'));
    await tester.pumpAndSettle();
    expect(repo.entries.last.accountId, 'Kia Carens');
    expect(repo.entries.last.draft.amount.paise, 25075);
    expect(repo.entries.last.draft.details.single.label, 'Route');
    expect(find.text('₹250.75'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test('formats large aggregate amounts exactly', () {
    expect(
      money(BigInt.parse('1234567890123456789')),
      '₹12,34,56,78,90,12,34,567.89',
    );
  });
}

class _FailingRepository extends PreviewLedgerRepository {
  final ids = <String>[];
  @override
  Future<LedgerEntry> createEntry({
    required String id,
    required String accountId,
    required EntryDraft draft,
  }) async {
    ids.add(id);
    throw const LedgerFailure(
      'access_denied',
      'Database access is not enabled for this app.',
    );
  }
}
