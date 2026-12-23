import 'dart:async';

import 'package:flutter/material.dart';

import '../domain/ledger_models.dart';
import '../domain/ledger_repository.dart';
import 'account_picker.dart';
import 'design.dart';
import 'overview_period.dart';
import 'entry_sheets.dart';
import 'ledger_entry_card.dart';

class AllEntriesScreen extends StatefulWidget {
  const AllEntriesScreen({
    super.key,
    required this.repository,
    required this.accounts,
    required this.initialFilter,
    required this.initialPeriod,
    this.initialType,
  });
  final LedgerRepository repository;
  final List<LedgerAccount> accounts;
  final OverviewFilter initialFilter;
  final String initialPeriod;
  final EntryType? initialType;
  @override
  State<AllEntriesScreen> createState() => _AllEntriesScreenState();
}

class _AllEntriesScreenState extends State<AllEntriesScreen> {
  late OverviewFilter scope = widget.initialFilter;
  late String periodChoice = widget.initialPeriod;
  late EntryType? type = widget.initialType;
  EntrySort sort = EntrySort.newest;
  String vehicleSort = 'Account order';
  final search = TextEditingController();
  Timer? debounce;
  int request = 0;
  bool loading = false, changingEntry = false;
  Object? error;
  AllHistoryPage? page;
  List<LedgerEntry> entries = [];
  final accountNames = <String, String>{};
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    debounce?.cancel();
    search.dispose();
    super.dispose();
  }

  Future<void> load({bool more = false}) async {
    debounce?.cancel();
    final token = ++request;
    setState(() {
      loading = true;
      error = null;
      if (!more) {
        page = null;
        entries = [];
        accountNames.clear();
      }
    });
    try {
      final result = await widget.repository.allHistory(
        scope,
        type: type,
        search: search.text,
        sort: sort,
        offset: more ? entries.length : 0,
      );
      if (mounted && token == request) {
        setState(() {
          page = result;
          entries = [if (more) ...entries, ...result.history.entries];
          accountNames.addAll(result.accountNames);
          loading = false;
        });
      }
    } catch (e) {
      if (mounted && token == request) {
        setState(() {
          error = e;
          loading = false;
        });
      }
    }
  }

  Future<void> choosePeriod(String value) async {
    final result = await pickOverviewPeriod(context, value, scope);
    if (!mounted || result == null) return;
    periodChoice = value;
    scope = result;
    load();
  }

  Future<void> chooseAccounts() async {
    final result = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AccountPicker(
        accounts: widget.accounts,
        selected: scope.accountIds?.toSet(),
      ),
    );
    if (result == null || !mounted) return;
    scope = OverviewFilter(
      startDate: scope.startDate,
      endDate: scope.endDate,
      accountIds: result.length == widget.accounts.length
          ? null
          : result.toList(),
    );
    load();
  }

  LedgerAccount accountFor(LedgerEntry entry) => widget.accounts.firstWhere(
    (a) => a.id == entry.accountId,
    orElse: () => LedgerAccount(
      id: entry.accountId,
      name: accountNames[entry.accountId] ?? 'Account',
      icon: 'vehicle',
      isArchived: false,
      version: 0,
    ),
  );
  Future<void> inspect(LedgerEntry entry) async {
    final account = accountFor(entry);
    final action = await showEntryDetails(context, account, entry);
    if (!mounted) return;
    if (action == EntryAction.edit) {
      final edited = await showEntryEditor(
        context,
        widget.repository,
        account,
        entry.draft.type,
        entry: entry,
      );
      if (edited != null && mounted) await load();
    } else if (action == EntryAction.delete) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Delete this entry?'),
          content: Text(
            'Remove “${entry.draft.name}” from ${account.name} and its totals? You can undo this after deleting.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: TextButton.styleFrom(foregroundColor: red),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (confirmed == true && mounted) await changeDeleted(entry, true);
    }
  }

  Future<void> changeDeleted(LedgerEntry entry, bool deleted) async {
    if (changingEntry) return;
    changingEntry = true;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    try {
      final result = await widget.repository.setEntryDeleted(
        entry,
        deleted: deleted,
      );
      if (!mounted) return;
      await load();
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(deleted ? 'Entry deleted' : 'Entry restored'),
          duration: const Duration(seconds: 10),
          action: deleted
              ? SnackBarAction(
                  label: 'Undo',
                  onPressed: () => changeDeleted(result, false),
                )
              : null,
        ),
      );
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(failureMessage(e))));
      }
    } finally {
      changingEntry = false;
    }
  }

  List<VehicleTotal> get vehicles {
    final result = [...?page?.vehicles];
    if (vehicleSort != 'Account order') {
      result.sort((a, b) {
        final compared = switch (vehicleSort) {
          'Money received' => b.totals.receivedPaise.compareTo(
            a.totals.receivedPaise,
          ),
          'Money spent' => b.totals.spentPaise.compareTo(a.totals.spentPaise),
          'Balance' => b.totals.balancePaise.compareTo(a.totals.balancePaise),
          _ => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        };
        return compared != 0 ? compared : a.name.compareTo(b.name);
      });
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final color = type == EntryType.spent ? red : green;
    final total = type == EntryType.spent
        ? page?.history.spentPaise
        : type == EntryType.received
        ? page?.history.receivedPaise
        : page?.history.balancePaise;
    return PageFrame(
      child: RefreshIndicator(
        onRefresh: () => load(),
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 20),
            Text(
              type == EntryType.spent
                  ? 'Money spent'
                  : type == EntryType.received
                  ? 'Money received'
                  : 'Balance & entries',
              style: heading(29),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                PopupMenuButton<String>(
                  onSelected: choosePeriod,
                  itemBuilder: overviewPeriods,
                  child: Chip(
                    avatar: const Icon(Icons.calendar_month_outlined, size: 18),
                    label: Text(overviewPeriodLabel(periodChoice, scope)),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(Icons.directions_car_outlined, size: 18),
                  label: Text(
                    scope.accountIds == null
                        ? 'All accounts'
                        : '${scope.accountIds!.length} accounts',
                  ),
                  onPressed: chooseAccounts,
                ),
              ],
            ),
            if (scope.startDate != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${displayDate(scope.startDate!)} – ${displayDate(dateOnly(DateTime.parse(scope.endDate!).subtract(const Duration(days: 1))))}',
                  style: const TextStyle(fontSize: 12, color: ink),
                ),
              ),
            if (scope.accountIds != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  scope.accountIds!.isEmpty
                      ? 'No accounts selected'
                      : widget.accounts
                            .where((a) => scope.accountIds!.contains(a.id))
                            .map((a) => a.name)
                            .join(', '),
                  style: const TextStyle(fontSize: 12, color: ink),
                ),
              ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: type == EntryType.spent ? spentBg : receivedBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    type == null ? 'Balance' : 'Total',
                    style: TextStyle(color: color, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 5),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      total == null ? '—' : money(total),
                      style: heading(31, color: color),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    search.text.trim().isEmpty
                        ? 'For the selected dates and accounts'
                        : 'Matching your search',
                    style: TextStyle(fontSize: 12, color: color),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            TextField(
              key: const Key('all-entry-search'),
              controller: search,
              maxLength: 200,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search reason, vehicle, amount…',
                counterText: '',
              ),
              onChanged: (_) {
                debounce?.cancel();
                ++request;
                setState(() {
                  page = null;
                  entries = [];
                  loading = true;
                  error = null;
                });
                debounce = Timer(
                  const Duration(milliseconds: 300),
                  () => load(),
                );
              },
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                DropdownButton<String>(
                  value: type?.name ?? 'all',
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('All entries')),
                    DropdownMenuItem(
                      value: 'received',
                      child: Text('Received'),
                    ),
                    DropdownMenuItem(value: 'spent', child: Text('Spent')),
                  ],
                  onChanged: (v) {
                    type = v == 'all' ? null : EntryType.values.byName(v!);
                    load();
                  },
                ),
                DropdownButton<EntrySort>(
                  key: const Key('entry-sort'),
                  value: sort,
                  items: EntrySort.values
                      .map(
                        (s) => DropdownMenuItem(value: s, child: Text(s.label)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      sort = v;
                      load();
                    }
                  },
                ),
              ],
            ),
            if (error != null) Problem(error!, retry: () => load()),
            if (page != null)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  'Totals by vehicle (${page!.vehicles.length})',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: const Text(
                  'Received, spent and balance',
                  style: TextStyle(fontSize: 12),
                ),
                children: [
                  const Text(
                    'For the selected dates, accounts and search. Includes both received and spent.',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                  DropdownButton<String>(
                    key: const Key('vehicle-sort'),
                    isExpanded: true,
                    value: vehicleSort,
                    items:
                        [
                              'Account order',
                              'Vehicle A–Z',
                              'Money received',
                              'Money spent',
                              'Balance',
                            ]
                            .map(
                              (s) => DropdownMenuItem(
                                value: s,
                                child: Text('Sort vehicles: $s'),
                              ),
                            )
                            .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => vehicleSort = v);
                    },
                  ),
                  ...vehicles.map(
                    (v) => Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: line),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            v.name,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Received  ${money(v.totals.receivedPaise)}',
                            style: const TextStyle(color: green, fontSize: 14),
                          ),
                          Text(
                            'Spent  ${money(v.totals.spentPaise)}',
                            style: const TextStyle(color: red, fontSize: 14),
                          ),
                          Text(
                            'Balance  ${money(v.totals.balancePaise)}',
                            style: const TextStyle(
                              color: ink,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 16),
            Text(
              page == null ? 'Entries' : '${page!.history.count} entries',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text(
              'Tap an entry for all details.',
              style: TextStyle(fontSize: 13, color: muted),
            ),
            const SizedBox(height: 12),
            ...entries.map(
              (e) => LedgerEntryCard(
                entry: e,
                accountName: accountNames[e.accountId],
                onTap: () => inspect(e),
              ),
            ),
            if (loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (!loading && error == null && entries.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No entries match these filters.',
                  textAlign: TextAlign.center,
                ),
              ),
            if (!loading &&
                page != null &&
                entries.length < page!.history.count)
              OutlinedButton(
                onPressed: () => load(more: true),
                child: const Text('Load more'),
              ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
