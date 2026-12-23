import 'package:flutter/material.dart';

import '../domain/ledger_models.dart';
import '../domain/ledger_repository.dart';
import 'design.dart';

class VehiclePeriod {
  const VehiclePeriod.all() : year = null, month = null;
  const VehiclePeriod.fullYear(int selectedYear)
    : year = selectedYear,
      month = null;
  VehiclePeriod.month(DateTime date) : year = date.year, month = date.month;
  final int? year, month;

  String get label {
    if (year == null) return 'All time';
    if (month == null) return 'Full year · $year';
    return period(DateTime(year!, month!));
  }

  VehiclePeriod afterSave(String date) {
    if (year == null) return this;
    final saved = DateTime.parse(date);
    return month == null
        ? VehiclePeriod.fullYear(saved.year)
        : VehiclePeriod.month(saved);
  }

  Future<HistoryPage> load(
    LedgerRepository repository,
    String accountId, {
    EntryType? type,
    String search = '',
    int limit = 50,
    int offset = 0,
  }) async {
    // The single-account endpoint requires dates. Use the unbounded endpoint
    // with only this vehicle selected when the user chooses All time.
    if (year == null) {
      final result = await repository.allHistory(
        OverviewFilter(accountIds: [accountId]),
        type: type,
        search: search.trim(),
        limit: limit,
        offset: offset,
      );
      return result.history;
    }
    final filter = month == null
        ? HistoryFilter(
            accountId: accountId,
            startDate: dateOnly(DateTime(year!)),
            endDate: dateOnly(DateTime(year! + 1)),
            type: type,
            search: search,
          )
        : HistoryFilter.month(
            accountId: accountId,
            year: year!,
            month: month!,
            type: type,
            search: search,
          );
    return repository.history(filter, limit: limit, offset: offset);
  }
}

class VehiclePeriodFilter extends StatelessWidget {
  const VehiclePeriodFilter({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final VehiclePeriod value;
  final ValueChanged<VehiclePeriod> onChanged;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 18),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Expanded(
          child: Text('Showing', style: TextStyle(color: muted, fontSize: 13)),
        ),
        OutlinedButton(
          onPressed: () async {
            final next = await showModalBottomSheet<VehiclePeriod>(
              context: context,
              isScrollControlled: true,
              builder: (_) => VehiclePeriodSheet(value),
            );
            if (context.mounted && next != null) onChanged(next);
          },
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 45),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            backgroundColor: Colors.white,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(value.label, style: const TextStyle(fontSize: 13)),
              const SizedBox(width: 16),
              const Icon(Icons.keyboard_arrow_down, size: 18),
            ],
          ),
        ),
      ],
    ),
  );
}

Future<DateTime?> chooseLedgerYear(BuildContext context, DateTime initial) =>
    showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SheetLayout(
        children: [
          const Eyebrow('Choose a year'),
          SizedBox(
            height: 300,
            child: YearPicker(
              firstDate: DateTime(1900),
              lastDate: DateTime(2200, 12, 31),
              selectedDate: initial,
              onChanged: (date) => Navigator.pop(sheet, date),
            ),
          ),
        ],
      ),
    );

class VehiclePeriodSheet extends StatefulWidget {
  const VehiclePeriodSheet(this.value, {super.key, this.monthOnly = false});
  final bool monthOnly;
  final VehiclePeriod value;
  @override
  State<VehiclePeriodSheet> createState() => _VehiclePeriodSheetState();
}

class _VehiclePeriodSheetState extends State<VehiclePeriodSheet> {
  late int year = widget.value.year ?? DateTime.now().year;
  Future<void> selectYear() async {
    final picked = await chooseLedgerYear(context, DateTime(year));
    if (!mounted || picked == null) return;
    if (widget.monthOnly) {
      setState(() => year = picked.year);
    } else {
      Navigator.pop(context, VehiclePeriod.fullYear(picked.year));
    }
  }

  @override
  Widget build(BuildContext context) => SheetLayout(
    children: [
      if (!widget.monthOnly) ...[
        const Eyebrow('Choose a period'),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => Navigator.pop(context, const VehiclePeriod.all()),
          icon: const Icon(Icons.all_inclusive, size: 20),
          label: const Text('All time'),
          style: OutlinedButton.styleFrom(
            backgroundColor: widget.value.year == null
                ? receivedBg
                : Colors.white,
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: selectYear,
          icon: const Icon(Icons.calendar_month_outlined, size: 20),
          label: const Text('Custom year'),
        ),
        const SizedBox(height: 12),
      ],
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            onPressed: year > 1900 ? () => setState(() => year--) : null,
            tooltip: 'Previous year',
            icon: const Icon(Icons.chevron_left),
          ),
          TextButton(
            onPressed: selectYear,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$year', style: heading(27)),
                const Icon(Icons.arrow_drop_down),
              ],
            ),
          ),
          IconButton(
            onPressed: year < 2200 ? () => setState(() => year++) : null,
            tooltip: 'Next year',
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
      if (!widget.monthOnly)
        FilledButton(
          onPressed: () => Navigator.pop(context, VehiclePeriod.fullYear(year)),
          child: Text('Full year · $year'),
        ),
      const SizedBox(height: 20),
      const Eyebrow('Choose a month'),
      const SizedBox(height: 12),
      GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 3,
        childAspectRatio: 1.7,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        children: List.generate(
          12,
          (i) => OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: EdgeInsets.zero,
              backgroundColor:
                  year == widget.value.year && i + 1 == widget.value.month
                  ? receivedBg
                  : Colors.white,
            ),
            onPressed: () => Navigator.pop(
              context,
              VehiclePeriod.month(DateTime(year, i + 1)),
            ),
            child: Text(months[i].substring(0, 3)),
          ),
        ),
      ),
    ],
  );
}
