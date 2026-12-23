import 'dart:convert';

import 'package:daybook/app.dart';
import 'package:daybook/features/ledger/data/preview_ledger_repository.dart';
import 'package:daybook/features/ledger/data/supabase_ledger_repository.dart';
import 'package:daybook/features/ledger/domain/ledger_models.dart';
import 'package:daybook/features/ledger/presentation/all_entries_screen.dart';
import 'package:daybook/features/ledger/presentation/ledger_entry_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test(
    'combined history RPC sends scope, search, sorting and pagination',
    () async {
      final client = SupabaseClient(
        'https://test.supabase.co',
        'key',
        httpClient: MockClient((r) async {
          expect(r.url.path, endsWith('/rpc/daybook_all_history'));
          expect(jsonDecode(r.body), {
            'p_start_date': '2026-10-01',
            'p_end_date': '2026-11-01',
            'p_account_ids': ['one'],
            'p_type': 'spent',
            'p_search': 'fuel',
            'p_sort': 'highest',
            'p_limit': 20,
            'p_offset': 20,
          });
          return http.Response(
            jsonEncode({
              'entries': [],
              'vehicles': [],
              'count': 0,
              'received_paise': '0',
              'spent_paise': '0',
              'balance_paise': '0',
            }),
            200,
            request: r,
          );
        }),
      );
      addTearDown(client.dispose);
      await SupabaseLedgerRepository(client).allHistory(
        OverviewFilter(
          startDate: '2026-10-01',
          endDate: '2026-11-01',
          accountIds: ['one'],
        ),
        type: EntryType.spent,
        search: ' fuel ',
        sort: EntrySort.highest,
        limit: 20,
        offset: 20,
      );
    },
  );
  Future<void> start(WidgetTester t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(DaybookApp(repository: PreviewLedgerRepository()));
    await t.pumpAndSettle();
  }

  testWidgets(
    'custom year carries to details and month selection crosses December',
    (t) async {
      await start(t);
      final year = DateTime.now().year - 1;
      Future<void> tap(Finder f) async {
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.text('All time'));
      await tap(find.text('Custom year'));
      await tap(find.text('$year'));
      await tap(find.byKey(const ValueKey('overview-Balance')));
      final filter = t
          .widget<AllEntriesScreen>(find.byType(AllEntriesScreen))
          .initialFilter;
      expect(filter.startDate, '$year-01-01');
      expect(filter.endDate, '${year + 1}-01-01');
      await tap(find.text('$year'));
      expect(find.text('Last month'), findsNothing);
      await tap(find.text('Custom month'));
      await tap(find.text('Dec'));
      expect(find.text('December $year'), findsOneWidget);
      expect(find.text('1 Dec $year – 31 Dec $year'), findsOneWidget);
    },
  );
  testWidgets('each overview total opens the right list and inherits month', (
    t,
  ) async {
    await start(t);
    await t.tap(find.text('All time'));
    await t.pumpAndSettle();
    await t.tap(find.text('This month'));
    await t.pumpAndSettle();
    for (final pair in [
      ('Money received', EntryType.received),
      ('Money spent', EntryType.spent),
      ('Balance', null),
    ]) {
      await t.tap(find.byKey(ValueKey('overview-${pair.$1}')));
      await t.pumpAndSettle();
      final screen = t.widget<AllEntriesScreen>(find.byType(AllEntriesScreen));
      expect(screen.initialType, pair.$2);
      expect(screen.initialPeriod, 'This month');
      expect(
        screen.initialFilter.startDate,
        dateOnly(DateTime(DateTime.now().year, DateTime.now().month)),
      );
      Navigator.of(t.element(find.byType(AllEntriesScreen))).pop();
      await t.pumpAndSettle();
    }
  });
  testWidgets('combined search, sorting, vehicle totals and entry details', (
    t,
  ) async {
    await start(t);
    await t.tap(find.byKey(const ValueKey('overview-Money spent')));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.byKey(const Key('all-entry-search')),
      -160,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('all-entry-search')), 'Innova');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('entry-sort')));
    await t.tap(find.byKey(const Key('entry-sort')));
    await t.pumpAndSettle();
    await t.tap(find.text('Highest amount').last);
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.byType(LedgerEntryCard).first,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    final card = t.widget<LedgerEntryCard>(find.byType(LedgerEntryCard).first);
    expect(card.entry.draft.name, 'Oil change & service');
    expect(card.accountName, 'Innova');
    expect(find.textContaining('Toyota service centre'), findsNothing);
    await t.scrollUntilVisible(
      find.byKey(const Key('all-entry-search')),
      -160,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('all-entry-search')), 'Diesel');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.widgetWithText(LedgerEntryCard, 'Diesel'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(LedgerEntryCard, 'Diesel'));
    await t.pumpAndSettle();
    expect(find.text('Indian Oil, Adyar'), findsOneWidget);
    await t.tap(find.byTooltip('Close'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('all-entry-search')));
    await t.scrollUntilVisible(
      find.byKey(const Key('all-entry-search')),
      -160,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('all-entry-search')), '');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Totals by vehicle (4)'));
    await t.tap(find.text('Totals by vehicle (4)'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('vehicle-sort')));
    await t.pumpAndSettle();
    expect(find.text('Received  ₹56,500'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
