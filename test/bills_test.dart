import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:daybook/app.dart';
import 'package:daybook/features/ledger/data/preview_ledger_repository.dart';
import 'package:daybook/features/bills/bill_models.dart';
import 'package:daybook/features/bills/bill_layout.dart';
import 'package:daybook/features/bills/bill_repository.dart';

import 'package:daybook/features/bills/bill_pdf.dart';
import 'package:daybook/features/bills/bill_screens.dart';

class BillsMemory implements BillRepository {
  final records = <String, SavedBill>{};
  bool fail = false;
  @override
  Future<void> delete(SavedBill bill) async {
    if (fail) throw Exception('Offline');
    records.remove(bill.id);
  }

  @override
  Future<List<SavedBill>> list({
    String search = '',
    BillType? type,
    String? from,
    String? until,
    int offset = 0,
  }) async => records.values
      .where(
        (b) =>
            (type == null || b.data.type == type) &&
            b.data.customer.contains(search),
      )
      .skip(offset)
      .take(30)
      .toList();
  @override
  Future<SavedBill> save({
    required String id,
    required BillData data,
    int version = 0,
    bool finalize = false,
    String? sourceId,
  }) async {
    if (fail) throw Exception('Offline');
    data.validate(finalizing: finalize);
    final old = records[id];
    if (old?.finalized ?? false) throw Exception('Immutable');
    return records[id] = SavedBill(
      id: id,
      number: old?.number ?? 'EST-000001',
      version: version + 1,
      finalized: finalize,
      data: data,
      sourceId: sourceId,
    );
  }
}

BillData sample(BillType type, {int count = 3, bool long = false}) => BillData(
  type: type,
  date: '2026-11-06',
  customer: 'Sample Customer',
  phone: '9876543210',
  address: long
      ? 'House 14, Lake Road\nKottayam, Kerala\n686001'
      : 'Kottayam, Kerala',
  purpose: 'Three-day Munnar trip',
  notes: long
      ? List.filled(
          20,
          'Please retain this document for your records.',
        ).join('\n')
      : 'Thank you for travelling with Alphonsa.',
  advance: 100000,
  reference: 'UPI-EXAMPLE-001',
  items: List.generate(
    count,
    (i) => BillItem(
      description: long && i == 2
          ? List.filled(35, 'Travel and driver service details').join(' ')
          : 'Travel service ${i + 1}',
      amount: 150000 + i * 100,
      balance: 50000,
    ),
  ),
);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('DM Sans')
      ..addFont(rootBundle.load('assets/fonts/dmsans.ttf'));
    await loader.load();
  });
  testWidgets('delete requires confirmation and keeps records on failure', (
    t,
  ) async {
    final repo = BillsMemory();
    await repo.save(id: 'one', data: sample(BillType.estimate), finalize: true);
    await t.pumpWidget(MaterialApp(home: SavedBillsScreen(repository: repo)));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Delete bill'));
    await t.pumpAndSettle();
    expect(find.text('Delete this bill?'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(repo.records.length, 1);
    repo.fail = true;
    await t.tap(find.byTooltip('Delete bill'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    expect(repo.records.length, 1);
    expect(find.textContaining('Could not delete'), findsOneWidget);
    repo.fail = false;
    await t.tap(find.byTooltip('Delete bill'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    expect(repo.records, isEmpty);
    expect(find.byTooltip('Delete bill'), findsNothing);
  });
  test('exact amounts, payload round-trip and validation', () {
    expect(billAmount('12.05'), 1205);
    expect(billAmount(''), 0);
    expect(() => billAmount('1.001'), throwsFormatException);
    final d = sample(BillType.estimate);
    expect(BillData.fromJson(d.toJson()).toJson(), d.toJson());
    expect(d.due, d.total - 100000);
    expect(d.runningTotal(1), 300100);
    expect(
      sample(BillType.voucher).paid,
      sample(BillType.voucher).total - 100000,
    );
    expect(
      () => BillData(
        type: BillType.voucher,
        date: '2026-11-06',
        advance: 1,
      ).validate(),
      throwsFormatException,
    );
  });
  test('pagination preserves all rows and puts totals on one page', () {
    for (final type in BillType.values) {
      final d = sample(type, count: 65, long: true);
      final pages = planBill(d);
      expect(pages.length, greaterThan(3));
      expect(pages.where((p) => p.summary).length, 1);
      final originals = pages
          .expand((p) => p.rows)
          .where((r) => r.cells[0].endsWith('.'))
          .toList();
      expect(originals.length, 65);
      expect(originals.last.cells[0], '65.');
      for (final p in pages) {
        expect(
          p.rows.fold<double>(0, (s, r) => s + r.height),
          lessThanOrEqualTo(615 - billDetailsHeight(d)),
        );
      }
    }
  });
  testWidgets(
    'landing entry creates and saves a bill; failed save keeps fields',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final repo = BillsMemory();
      await t.pumpWidget(
        DaybookApp(repository: PreviewLedgerRepository(), billRepository: repo),
      );
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('Create bill'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(find.text('Create bill'));
      await t.pumpAndSettle();
      await t.tap(find.text('Estimate'));
      await t.pumpAndSettle();
      await t.enterText(
        find.widgetWithText(TextField, 'Purpose of bill'),
        'Family trip',
      );
      await t.enterText(
        find.widgetWithText(TextField, 'Customer name'),
        'Joseph',
      );
      await t.scrollUntilVisible(
        find.widgetWithText(TextField, 'Description'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await t.enterText(
        find.widgetWithText(TextField, 'Description'),
        'Airport pickup',
      );
      await t.enterText(find.widgetWithText(TextField, 'Amount'), '2500');
      await t.tap(find.byTooltip('Go back'));
      await t.pumpAndSettle();
      expect(find.text('Leave without saving?'), findsOneWidget);
      await t.tap(find.text('Keep editing'));
      await t.pumpAndSettle();
      expect(find.text('2500'), findsOneWidget);
      await t.scrollUntilVisible(
        find.text('Save draft'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      repo.fail = true;
      await t.tap(find.text('Save draft'));
      await t.pumpAndSettle();
      expect(find.textContaining('Could not save'), findsOneWidget);
      expect(repo.records, isEmpty);
      repo.fail = false;
      await t.ensureVisible(find.text('Save draft'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save draft'));
      await t.pumpAndSettle();
      expect(repo.records.values.single.data.customer, 'Joseph');
      expect(repo.records.values.single.data.items.single.amount, 250000);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('templates render without overflow and export multipage PDFs', (
    t,
  ) async {
    t.view.physicalSize = const Size(595, 842);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    for (final type in BillType.values) {
      final d = sample(type, count: 35, long: true);
      final pages = planBill(d);
      for (var i = 0; i < pages.length; i++) {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BillPaper(
                data: d,
                number: 'EXAMPLE-001',
                page: pages[i],
                pageIndex: i,
                pageCount: pages.length,
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }
      await t.runAsync(() async {
        final bytes = await createBillPdf(d, 'EXAMPLE-001');
        expect(bytes.length, greaterThan(1000));
        await Directory('tmp/pdfs').create(recursive: true);
        await File('tmp/pdfs/${type.name}.pdf').writeAsBytes(bytes);
      });
    }
  });
}
