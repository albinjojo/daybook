import 'package:flutter/material.dart';

import '../domain/ledger_models.dart';
import 'design.dart';

class AccountPicker extends StatefulWidget {
  const AccountPicker({
    super.key,
    required this.accounts,
    required this.selected,
  });
  final List<LedgerAccount> accounts;
  final Set<String>? selected;
  @override
  State<AccountPicker> createState() => AccountPickerState();
}

class AccountPickerState extends State<AccountPicker> {
  late final selection = {
    ...?widget.selected,
    if (widget.selected == null) ...widget.accounts.map((a) => a.id),
  };
  @override
  Widget build(BuildContext context) => SheetLayout(
    children: [
      Text('Include accounts', style: heading(25)),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('All accounts'),
        value: selection.length == widget.accounts.length,
        onChanged: (v) => setState(() {
          selection.clear();
          if (v == true) selection.addAll(widget.accounts.map((a) => a.id));
        }),
      ),
      ...widget.accounts.map(
        (a) => CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(a.name),
          value: selection.contains(a.id),
          onChanged: (v) => setState(
            () => v == true ? selection.add(a.id) : selection.remove(a.id),
          ),
        ),
      ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: () => Navigator.pop(context, selection),
        child: const Text('Apply filters'),
      ),
    ],
  );
}
