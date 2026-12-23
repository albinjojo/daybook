import 'dart:convert';

import 'package:daybook/app.dart';
import 'package:daybook/features/ledger/data/preview_ledger_repository.dart';
import 'package:daybook/features/ledger/data/supabase_ledger_repository.dart';
import 'package:daybook/features/ledger/domain/ledger_models.dart';
import 'package:daybook/features/ledger/domain/ledger_repository.dart';
import 'package:daybook/features/ledger/presentation/account_overview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test(
    'overview boundaries, empty selection, deleted and archived exclusions',
    () async {
      final repo = PreviewLedgerRepository(today: DateTime(2026, 10, 1));
      expect(
        (await repo.overview(OverviewFilter())).spentPaise,
        BigInt.from(955000),
      );
      expect(
        (await repo.overview(OverviewFilter(accountIds: []))).receivedPaise,
        BigInt.zero,
      );
      expect(
        (await repo.overview(
          OverviewFilter(
            startDate: '2026-10-22',
            endDate: '2026-10-23',
            accountIds: ['Innova'],
          ),
        )).spentPaise,
        BigInt.from(320000),
      );
      repo.deletedIds.add('sample-1');
      expect(
        (await repo.overview(OverviewFilter())).spentPaise,
        BigInt.from(635000),
      );
      final account = repo.accounts.first;
      await repo.updateAccount(
        account,
        name: account.name,
        icon: account.icon,
        archived: true,
      );
      expect(
        (await repo.overview(OverviewFilter())).receivedPaise,
        BigInt.zero,
      );
      expect(
        () => OverviewFilter(startDate: '2026-10-01'),
        throwsArgumentError,
      );
    },
  );

  test(
    'Supabase uses saved order, overview filters and atomic reorder RPC',
    () async {
      final calls = <http.Request>[];
      final client = SupabaseClient(
        'https://test.supabase.co',
        'key',
        httpClient: MockClient((r) async {
          calls.add(r);
          if (r.url.path.endsWith('daybook_overview')) {
            return http.Response(
              jsonEncode({
                'received_paise': '9007199254740993',
                'spent_paise': '1',
                'balance_paise': '9007199254740992',
              }),
              200,
              request: r,
            );
          }
          if (r.url.path.endsWith('daybook_reorder_accounts')) {
            return http.Response('', 204, request: r);
          }
          return http.Response('[]', 200, request: r);
        }),
      );
      addTearDown(client.dispose);
      final repo = SupabaseLedgerRepository(client);
      await repo.listAccounts();
      expect(
        calls.last.url.queryParameters['order'],
        'sort_position.asc.nullslast,created_at.asc.nullslast,id.asc.nullslast',
      );
      final filter = OverviewFilter(
        startDate: '2026-10-01',
        endDate: '2026-11-01',
        accountIds: ['one'],
      );
      final total = await repo.overview(filter);
      expect(total.receivedPaise, BigInt.parse('9007199254740993'));
      expect(jsonDecode(calls.last.body), filter.toParams());
      await repo.reorderAccounts([
        const LedgerAccount(
          id: 'one',
          name: 'One',
          icon: 'vehicle',
          isArchived: false,
          version: 3,
        ),
      ]);
      expect(jsonDecode(calls.last.body), {
        'p_accounts': [
          {'id': 'one', 'version': 3},
        ],
      });
    },
  );

  Future<void> start(WidgetTester tester, PreviewLedgerRepository repo) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(DaybookApp(repository: repo));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'removing a vehicle requires confirmation and Undo restores totals',
    (t) async {
      final repo = PreviewLedgerRepository();
      await start(t, repo);
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.byTooltip('Delete Innova'));
      await tap(find.text('Cancel'));
      expect(find.text('Innova'), findsOneWidget);
      await tap(find.byTooltip('Delete Innova'));
      await tap(find.text('Delete'));
      expect(find.text('Innova'), findsNothing);
      expect(find.text('₹0'), findsNWidgets(3));
      expect(repo.entries, isNotEmpty);
      await tap(find.text('Undo'));
      expect(find.text('Innova'), findsOneWidget);
      expect(find.text('₹56,500'), findsOneWidget);
    },
  );
  testWidgets('home filters reset and saved ordering survives reload', (
    tester,
  ) async {
    final repo = PreviewLedgerRepository();
    await start(tester, repo);
    expect(find.text('₹56,500'), findsOneWidget);
    await tester.tap(find.text('All time'));
    await tester.pumpAndSettle();
    expect(find.text('Last month'), findsNothing);
    await tester.tap(find.text('Custom month'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Previous year'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dec'));
    await tester.pumpAndSettle();
    expect(find.text('₹0'), findsNWidgets(3));
    await tester.tap(find.text('Reset filters'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All accounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'All accounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Office'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();
    expect(find.text('₹0'), findsNWidgets(3));
    await tester.tap(find.text('Reset filters'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Reorder'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Reorder'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Move Office to top'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect((await repo.listAccounts()).first.name, 'Office');
    await tester.scrollUntilVisible(
      find.text('Reorder'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Reorder'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Office')).dy,
      lessThan(tester.getTopLeft(find.text('Innova')).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed reorder keeps original saved order and offers retry', (
    tester,
  ) async {
    final repo = _FailingOrder();
    await start(tester, repo);
    await tester.scrollUntilVisible(
      find.text('Reorder'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Reorder'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Move Office to top'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(ReorderAccountsScreen), findsOneWidget);
    expect(find.text('Could not save order'), findsOneWidget);
    expect(repo.accounts.first.name, 'Innova');
    await tester.tap(find.byTooltip('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(ReorderAccountsScreen), findsNothing);
  });
}

class _FailingOrder extends PreviewLedgerRepository {
  @override
  Future<void> reorderAccounts(List<LedgerAccount> accounts) async {
    throw const LedgerFailure('failed', 'Could not save order');
  }
}
