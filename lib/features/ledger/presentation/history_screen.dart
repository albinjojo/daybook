import 'dart:async';

import 'package:flutter/material.dart';

import '../domain/ledger_models.dart';
import '../domain/ledger_repository.dart';
import 'design.dart';
import 'vehicle_period.dart';
import 'entry_sheets.dart';
import 'ledger_entry_card.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.repository,
    required this.account,
    required this.selection,
    required this.type,
    required this.onPeriodChanged,
  });
  final LedgerRepository repository;
  final LedgerAccount account;
  final VehiclePeriod selection;
  final EntryType? type;
  final ValueChanged<VehiclePeriod> onPeriodChanged;
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late VehiclePeriod selection = widget.selection;
  final search = TextEditingController();
  Timer? debounce;
  int request = 0;
  HistoryPage? page;
  List<LedgerEntry> entries = [];
  Object? error;
  bool loading = false;
  BigInt get total => widget.type == EntryType.received
      ? page!.receivedPaise
      : widget.type == EntryType.spent
      ? page!.spentPaise
      : page!.balancePaise;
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
    final token = ++request;
    setState(() {
      error = null;
      loading = true;
      if (!more) {
        entries = [];
        page = null;
      }
    });
    try {
      final result = await selection.load(
        widget.repository,
        widget.account.id,
        type: widget.type,
        search: search.text,
        offset: more ? entries.length : 0,
      );
      if (mounted && token == request) {
        setState(() {
          entries = [if (more) ...entries, ...result.entries];
          page = result;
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

  Future<void> inspect(LedgerEntry entry) async {
    final edit = await showEntryDetails(context, widget.account, entry);
    if (edit == EntryAction.delete && mounted) {
      await confirmDelete(entry);
      return;
    }
    if (edit == EntryAction.edit && mounted) {
      final result = await showEntryEditor(
        context,
        widget.repository,
        widget.account,
        entry.draft.type,
        entry: entry,
      );
      if (result != null && mounted) {
        selection = selection.afterSave(result.draft.date);
        widget.onPeriodChanged(selection);
        load();
      }
    }
  }

  Future<void> confirmDelete(LedgerEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this entry?'),
        content: Text(
          'Remove “${entry.draft.name}” from this account and its totals? You can undo this after deleting.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await changeDeleted(entry, true);
    }
  }

  bool changingEntry = false;
  Future<void> changeDeleted(LedgerEntry entry, bool deleted) async {
    if (changingEntry) return;
    changingEntry = true;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    try {
      final updated = await widget.repository.setEntryDeleted(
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
                  onPressed: () => changeDeleted(updated, false),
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

  @override
  Widget build(BuildContext context) {
    final spent = widget.type == EntryType.spent;
    final color = spent ? red : green;
    return PageFrame(
      child: RefreshIndicator(
        onRefresh: load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          children: [
            VehiclePeriodFilter(
              value: selection,
              onChanged: (m) {
                debounce?.cancel();
                selection = m;
                widget.onPeriodChanged(m);
                load();
              },
            ),
            Eyebrow(widget.account.name),
            const SizedBox(height: 9),
            Text(
              widget.type == null
                  ? 'All entries'
                  : spent
                  ? 'Money spent'
                  : 'Money received',
              style: heading(31),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(21),
              decoration: BoxDecoration(
                color: spent ? spentBg : receivedBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        widget.type == null ? 'Balance' : 'Total',
                        style: TextStyle(color: color, fontSize: 13),
                      ),
                      const Spacer(),
                      Text(
                        selection.label,
                        style: const TextStyle(color: muted, fontSize: 11),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      page == null ? '—' : money(total),
                      style: heading(33, color: color),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Your entries',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                  ),
                ),
                if (page != null)
                  Text(
                    '${page!.count}',
                    style: const TextStyle(color: muted, fontSize: 11),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: search,
              maxLength: 200,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search, size: 22),
                hintText: 'Search your entries…',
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
            const SizedBox(height: 12),
            const Text(
              'Tap an entry to view or edit it.',
              style: TextStyle(color: ink, fontSize: 14, height: 1.5),
            ),
            const SizedBox(height: 14),
            if (error != null)
              Problem(error!, retry: () => load())
            else ...[
              ...entries.map(
                (e) => LedgerEntryCard(entry: e, onTap: () => inspect(e)),
              ),
              if (loading)
                const Padding(
                  padding: EdgeInsets.all(28),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (entries.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Text(
                    'No entries here yet.\nTry another period or a different search.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, height: 1.8),
                  ),
                ),
              if (page != null && entries.length < page!.count && !loading)
                OutlinedButton(
                  onPressed: () => load(more: true),
                  child: const Text('Load more'),
                ),
              if (page != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    widget.type == null
                        ? '${page!.count} entries · Received ${money(page!.receivedPaise)}\nSpent ${money(page!.spentPaise)}'
                        : '${page!.count} entries · Total ${money(total)}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: muted,
                      height: 1.6,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
