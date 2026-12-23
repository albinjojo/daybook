import 'package:flutter/material.dart';

import '../domain/ledger_models.dart';
import 'design.dart';

class LedgerEntryCard extends StatelessWidget {
  const LedgerEntryCard({
    super.key,
    required this.entry,
    required this.onTap,
    this.accountName,
  });
  final LedgerEntry entry;
  final String? accountName;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final draft = entry.draft;
    final received = draft.type == EntryType.received;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: Color(0xffd7ddd4)),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 40,
                  decoration: BoxDecoration(
                    color: received ? receivedBg : spentBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    received ? Icons.south_west : Icons.north_east,
                    size: 20,
                    color: received ? green : red,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${received ? '+' : '−'} ${money(BigInt.from(draft.amount.paise))}',
                        style: TextStyle(
                          color: received ? green : red,
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        draft.name,
                        style: const TextStyle(
                          color: ink,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (accountName != null) ...[
                        Text(
                          accountName!,
                          style: const TextStyle(
                            color: ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      Text(
                        displayDate(draft.date),
                        style: const TextStyle(
                          color: Color(0xff59675f),
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.chevron_right, size: 22, color: ink),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
