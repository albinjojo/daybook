import 'package:flutter/material.dart';

import '../domain/ledger_models.dart';
import '../domain/ledger_repository.dart';
import 'design.dart';
import 'overview_period.dart';
import 'account_picker.dart';
import 'all_entries_screen.dart';

class AccountOverview extends StatefulWidget {
  const AccountOverview({
    super.key,
    required this.repository,
    required this.accounts,
    required this.revision,
  });
  final LedgerRepository repository;
  final List<LedgerAccount> accounts;
  final int revision;
  @override
  State<AccountOverview> createState() => _AccountOverviewState();
}

class _AccountOverviewState extends State<AccountOverview>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  String periodChoice = 'All time';
  OverviewFilter dates = OverviewFilter();
  Set<String>? selected;
  LedgerTotals? totals;
  Object? error;
  int request = 0;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant AccountOverview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) {
      selected?.removeWhere((id) => !widget.accounts.any((a) => a.id == id));
      load();
    }
  }

  OverviewFilter get filter {
    final now = DateTime.now();
    final current = periodChoice == 'This month';
    return OverviewFilter(
      startDate: current
          ? dateOnly(DateTime(now.year, now.month))
          : dates.startDate,
      endDate: current
          ? dateOnly(DateTime(now.year, now.month + 1))
          : dates.endDate,
      accountIds: selected?.toList(),
    );
  }

  Future<void> load() async {
    final token = ++request;
    setState(() {
      totals = null;
      error = null;
    });
    try {
      final value = await widget.repository.overview(filter);
      if (mounted && token == request) setState(() => totals = value);
    } catch (e) {
      if (mounted && token == request) setState(() => error = e);
    }
  }

  Future<void> pickPeriod(String choice) async {
    final result = await pickOverviewPeriod(context, choice, filter);
    if (!mounted || result == null) return;
    dates = result;
    periodChoice = choice;
    load();
  }

  Future<void> pickAccounts() async {
    final result = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          AccountPicker(accounts: widget.accounts, selected: selected),
    );
    if (result == null || !mounted) return;
    selected = result.length == widget.accounts.length ? null : result;
    load();
  }

  Future<void> openEntries(EntryType? type) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => AllEntriesScreen(
          repository: widget.repository,
          accounts: widget.accounts,
          initialFilter: filter,
          initialPeriod: periodChoice,
          initialType: type,
        ),
      ),
    );
    if (mounted) load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Your totals',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            PopupMenuButton<String>(
              onSelected: pickPeriod,
              itemBuilder: overviewPeriods,
              child: _FilterLabel(
                label: overviewPeriodLabel(periodChoice, filter),
                icon: Icons.calendar_month_outlined,
              ),
            ),
            OutlinedButton.icon(
              onPressed: pickAccounts,
              icon: const Icon(Icons.filter_list, size: 18),
              label: Text(
                selected == null
                    ? 'All accounts'
                    : '${selected!.length} accounts',
              ),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            ),
          ],
        ),
        if (periodChoice == 'Custom dates')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${displayDate(dates.startDate!)} – ${displayDate(dateOnly(DateTime.parse(dates.endDate!).subtract(const Duration(days: 1))))}',
              style: const TextStyle(fontSize: 13, color: ink),
            ),
          ),
        if (selected != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              selected!.isEmpty
                  ? 'No accounts selected'
                  : widget.accounts
                        .where((a) => selected!.contains(a.id))
                        .map((a) => a.name)
                        .join(', '),
              style: const TextStyle(fontSize: 13, color: ink),
            ),
          ),
        if (periodChoice != 'All time' || selected != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () {
                periodChoice = 'All time';
                selected = null;
                dates = OverviewFilter();
                load();
              },
              child: const Text('Reset filters'),
            ),
          ),
        const SizedBox(height: 12),
        if (error != null)
          Problem(error!, retry: load)
        else
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: line),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                _SummaryLine(
                  'Money received',
                  totals?.receivedPaise,
                  green,
                  receivedBg,
                  () => openEntries(EntryType.received),
                ),
                _SummaryLine(
                  'Money spent',
                  totals?.spentPaise,
                  red,
                  spentBg,
                  () => openEntries(EntryType.spent),
                ),
                _SummaryLine(
                  'Balance',
                  totals?.balancePaise,
                  ink,
                  Colors.white,
                  () => openEntries(null),
                ),
              ],
            ),
          ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _FilterLabel extends StatelessWidget {
  const _FilterLabel({required this.label, required this.icon});
  final String label;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 48),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    decoration: BoxDecoration(
      border: Border.all(color: line),
      borderRadius: BorderRadius.circular(8),
      color: Colors.white,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: green),
        const SizedBox(width: 8),
        Text(label),
        const Icon(Icons.expand_more, size: 18),
      ],
    ),
  );
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine(
    this.label,
    this.value,
    this.color,
    this.background,
    this.onTap,
  );
  final VoidCallback onTap;
  final String label;
  final BigInt? value;
  final Color color, background;
  @override
  Widget build(BuildContext context) => Material(
    color: background,
    child: InkWell(
      key: ValueKey('overview-$label'),
      onTap: onTap,
      child: Container(
        color: background,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  value == null ? '—' : money(value!),
                  style: heading(23, color: color),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right, color: color, size: 18),
          ],
        ),
      ),
    ),
  );
}

class ReorderAccountsScreen extends StatefulWidget {
  const ReorderAccountsScreen({
    super.key,
    required this.repository,
    required this.accounts,
  });
  final LedgerRepository repository;
  final List<LedgerAccount> accounts;
  @override
  State<ReorderAccountsScreen> createState() => _ReorderAccountsScreenState();
}

class _ReorderAccountsScreenState extends State<ReorderAccountsScreen> {
  late final ordered = [...widget.accounts];
  bool saving = false;
  String? error;
  Future<void> save() async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.repository.reorderAccounts(ordered);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = failureMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Scaffold(
      backgroundColor: paper,
      appBar: AppBar(
        title: const Text('Reorder accounts'),
        automaticallyImplyLeading: false,
        leading: IconButton(
          tooltip: 'Cancel',
          onPressed: saving ? null : () => Navigator.pop(context),
          icon: const Icon(Icons.close),
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : save,
            child: Text(saving ? 'Saving…' : 'Done'),
          ),
        ],
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(20),
            child: Text(
              'Drag the handle to move an account. Use the up arrow to move it straight to the top.',
            ),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(error!, style: const TextStyle(color: red)),
            ),
          Expanded(
            child: AbsorbPointer(
              absorbing: saving,
              child: ReorderableListView.builder(
                buildDefaultDragHandles: false,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: ordered.length,
                onReorderItem: (oldIndex, newIndex) => setState(() {
                  ordered.insert(newIndex, ordered.removeAt(oldIndex));
                }),
                itemBuilder: (context, i) => Card(
                  key: ValueKey(ordered[i].id),
                  color: Colors.white,
                  child: ListTile(
                    title: Text(
                      ordered[i].name,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    leading: IconButton(
                      tooltip: 'Move ${ordered[i].name} to top',
                      onPressed: i == 0
                          ? null
                          : () => setState(
                              () => ordered.insert(0, ordered.removeAt(i)),
                            ),
                      icon: const Icon(Icons.vertical_align_top),
                    ),
                    trailing: ReorderableDragStartListener(
                      index: i,
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Icon(Icons.drag_handle, color: green),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
