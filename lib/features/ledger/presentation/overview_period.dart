import 'package:flutter/material.dart';

import '../domain/ledger_models.dart';
import 'design.dart';
import 'vehicle_period.dart';

List<PopupMenuEntry<String>> overviewPeriods(BuildContext context) => const [
  'All time',
  'This month',
  'Custom month',
  'Custom year',
  'Custom dates',
].map((label) => PopupMenuItem(value: label, child: Text(label))).toList();

String overviewPeriodLabel(String choice, OverviewFilter filter) {
  if (choice == 'Custom month') {
    return period(DateTime.parse(filter.startDate!));
  }
  if (choice == 'Custom year') {
    return DateTime.parse(filter.startDate!).year.toString();
  }
  return choice;
}

Future<OverviewFilter?> pickOverviewPeriod(
  BuildContext context,
  String choice,
  OverviewFilter current,
) async {
  final now = DateTime.now();
  final initial = current.startDate == null
      ? now
      : DateTime.parse(current.startDate!);
  DateTime? start, end;
  switch (choice) {
    case 'All time':
      break;
    case 'This month':
      start = DateTime(now.year, now.month);
      end = DateTime(now.year, now.month + 1);
    case 'Custom month':
      final picked = await showModalBottomSheet<VehiclePeriod>(
        context: context,
        isScrollControlled: true,
        builder: (_) =>
            VehiclePeriodSheet(VehiclePeriod.month(initial), monthOnly: true),
      );
      if (picked == null) return null;
      start = DateTime(picked.year!, picked.month!);
      end = DateTime(start.year, start.month + 1);
    case 'Custom year':
      final picked = await chooseLedgerYear(context, initial);
      if (picked == null) return null;
      start = DateTime(picked.year);
      end = DateTime(picked.year + 1);
    case 'Custom dates':
      final exclusive = current.endDate == null
          ? null
          : DateTime.parse(current.endDate!);
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(1900),
        lastDate: DateTime(2200, 12, 31),
        helpText: 'Choose dates',
        saveText: 'Apply',
        initialDateRange: exclusive == null
            ? null
            : DateTimeRange(
                start: initial,
                end: DateTime(
                  exclusive.year,
                  exclusive.month,
                  exclusive.day - 1,
                ),
              ),
      );
      if (range == null) return null;
      start = range.start;
      end = DateTime(range.end.year, range.end.month, range.end.day + 1);
    default:
      throw ArgumentError.value(choice);
  }
  return OverviewFilter(
    startDate: start == null ? null : dateOnly(start),
    endDate: end == null ? null : dateOnly(end),
    accountIds: current.accountIds,
  );
}
