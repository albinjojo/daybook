import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../ledger/presentation/design.dart' show money;
import 'bill_models.dart';

const billNavy = Color(0xff08385f);
const billBlue = Color(0xffdceaf4);
const billBorder = Color(0xffb6bec6);
const billWidth = 595.0, billHeight = 842.0, billMargin = 28.0;
const billBodyWidth = billWidth - 2 * billMargin;

class BillCellRow {
  BillCellRow(this.cells, this.height);
  final List<String> cells;
  final double height;
}

class BillPagePlan {
  BillPagePlan(this.rows, {this.notes = '', this.summary = false});
  final List<BillCellRow> rows;
  final String notes;
  final bool summary;
}

// Template v1 is kept unchanged for previously finalized documents.
List<double> billColumns(BillType type) =>
    type == BillType.estimate ? [46, 293, 100, 100] : [46, 363, 130];
List<String> billHeadings(BillType type) => [
  'Index',
  'Description',
  'Amount',
  if (type == BillType.estimate) 'Balance',
];
String bm(int p) => money(BigInt.from(p));
List<String> _wrap(String text, double width, {double size = 10}) {
  // Measure with the same bundled typeface used by the Flutter and PDF views.
  final painter = TextPainter(textDirection: TextDirection.ltr);
  bool fits(String s) {
    painter.text = TextSpan(
      text: s,
      style: TextStyle(fontFamily: 'DM Sans', fontSize: size),
    );
    painter.layout();
    return painter.width <= width;
  }

  final lines = <String>[];
  for (final paragraph in text.split('\n')) {
    var current = '';
    for (final word in paragraph.split(' ')) {
      final next = current.isEmpty ? word : '$current $word';
      if (fits(next)) {
        current = next;
        continue;
      }
      if (current.isNotEmpty) {
        lines.add(current);
        current = '';
      }
      for (final rune in word.runes) {
        final next = current + String.fromCharCode(rune);
        if (current.isNotEmpty && !fits(next)) {
          lines.add(current);
          current = String.fromCharCode(rune);
        } else {
          current = next;
        }
      }
    }
    lines.add(current);
  }
  painter.dispose();
  return lines;
}

double billDetailsHeight(BillData data) =>
    12 +
    _wrap(
          data.purpose.isEmpty ? 'Purpose' : data.purpose,
          billBodyWidth,
          size: 12,
        ).length *
        18 +
    [data.customer, data.phone, data.address].fold<double>(
      0,
      (sum, value) =>
          sum +
          _wrap(value.isEmpty ? '—' : value, billBodyWidth - 85).length * 15 +
          6,
    );

List<BillPagePlan> planBill(BillData data) {
  final pages = <BillPagePlan>[];
  var rows = <BillCellRow>[];
  var used = 0.0;
  void flush({bool summary = false, String notes = ''}) {
    pages.add(BillPagePlan(rows, summary: summary, notes: notes));
    rows = [];
    used = 0;
  }

  final cols = billColumns(data.type);
  for (var i = 0; i < data.items.length; i++) {
    final item = data.items[i];
    final lines = _wrap(item.description, cols[1] - 18);
    // Split exceptionally long descriptions into continuation fragments.
    for (var start = 0; start < lines.length; start += 12) {
      final chunk = lines.sublist(start, math.min(start + 12, lines.length));
      final height = math.max(28.0, chunk.length * 14.0 + 12);
      if (used + height > 615 - billDetailsHeight(data) && rows.isNotEmpty) {
        flush();
      }
      rows.add(
        BillCellRow([
          '${i + 1}${start == 0 ? '.' : '*'}',
          chunk.join('\n'),
          start == 0 ? bm(item.amount) : '',
          if (data.type == BillType.estimate)
            start == 0 ? bm(data.runningTotal(i)) : '',
        ], height),
      );
      used += height;
    }
  }
  // Summary is one intact block. Continue on a new page when it cannot fit.
  if (used > 315 - billDetailsHeight(data)) flush();
  final noteLines = _wrap(
    data.notes,
    data.type == BillType.estimate ? 285 : billBodyWidth - 20,
  );
  while (used + 28 <= math.min(168, 315 - billDetailsHeight(data))) {
    rows.add(BillCellRow(List.filled(cols.length, ''), 28));
    used += 28;
  }
  final shortNotes = noteLines.take(6).join('\n');
  flush(summary: true, notes: shortNotes);
  for (var start = 6; start < noteLines.length; start += 30) {
    pages.add(
      BillPagePlan(
        [],
        notes: noteLines
            .sublist(start, math.min(start + 30, noteLines.length))
            .join('\n'),
      ),
    );
  }
  return pages;
}

class BillPaper extends StatelessWidget {
  const BillPaper({
    super.key,
    required this.data,
    required this.number,
    required this.page,
    required this.pageIndex,
    required this.pageCount,
  });
  final BillData data;
  final String number;
  final BillPagePlan page;
  final int pageIndex, pageCount;
  Widget text(
    String s, {
    double size = 10,
    bool bold = false,
    Color color = Colors.black,
  }) => Text(
    s,
    style: TextStyle(
      fontFamily: 'DM Sans',
      fontSize: size,
      height: 1.4,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
      color: color,
    ),
  );
  Widget field(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 85, child: text(label)),
        Expanded(child: text(value.isEmpty ? '—' : value)),
      ],
    ),
  );
  Widget total(String label, int amount, {bool highlight = false}) => Container(
    color: highlight ? billNavy : null,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    child: Row(
      children: [
        Expanded(
          child: text(
            label,
            bold: highlight,
            color: highlight ? Colors.white : Colors.black,
          ),
        ),
        text(
          bm(amount),
          bold: highlight,
          color: highlight ? Colors.white : Colors.black,
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    final estimate = data.type == BillType.estimate;
    final cols = billColumns(data.type);
    return Container(
      width: billWidth,
      height: billHeight,
      color: Colors.white,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 28,
            child: CustomPaint(painter: _WavePainter()),
          ),
          Positioned(
            left: billMargin,
            right: billMargin,
            top: 25,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 84,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (estimate)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ClipRect(
                            child: SizedBox(
                              width: 70,
                              height: 64,
                              child: OverflowBox(
                                alignment: Alignment.topLeft,
                                minWidth: 0,
                                minHeight: 0,
                                maxWidth: double.infinity,
                                maxHeight: double.infinity,
                                child: Image.asset(
                                  'assets/bills/estimate-reference.png',
                                  width: 370,
                                ),
                              ),
                            ),
                          ),
                        ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            text(
                              data.brand,
                              size: estimate ? 16 : 20,
                              bold: true,
                              color: billNavy,
                            ),
                            text(data.proprietor, size: 11),
                            text(data.brandPhone, size: 11),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: estimate ? 154 : 205,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            text(
                              estimate ? 'ESTIMATE' : 'PAYMENT VOUCHER',
                              size: estimate ? 24 : 19,
                              bold: true,
                              color: billNavy,
                            ),
                            text(
                              '${estimate ? 'Estimate' : 'Voucher'} No: $number',
                              size: 9,
                            ),
                            text('Date: ${data.date}', size: 10),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(height: 1.2, color: billNavy),
                const SizedBox(height: 12),
                SizedBox(
                  height: billDetailsHeight(data),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      text(
                        data.purpose.isEmpty ? 'Purpose' : data.purpose,
                        size: 12,
                        bold: true,
                      ),
                      const SizedBox(height: 6),
                      field(
                        estimate ? 'Customer name' : 'Paid to',
                        data.customer,
                      ),
                      field('Phone', data.phone),
                      field('Address', data.address),
                    ],
                  ),
                ),
                Row(
                  children: List.generate(
                    cols.length,
                    (i) => Container(
                      width: cols[i],
                      height: 29,
                      color: estimate && i < cols.length - 1
                          ? billBlue
                          : billNavy,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      alignment: i > 1
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: text(
                        billHeadings(data.type)[i],
                        bold: true,
                        color: estimate && i < cols.length - 1
                            ? billNavy
                            : Colors.white,
                      ),
                    ),
                  ),
                ),
                ...page.rows.map(
                  (r) => Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: List.generate(
                      cols.length,
                      (i) => Container(
                        width: cols[i],
                        height: r.height,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: const BorderSide(
                              color: billBorder,
                              width: .5,
                            ),
                            right: BorderSide(
                              color: billBorder,
                              width: i == cols.length - 1 ? 0 : .5,
                            ),
                          ),
                        ),
                        child: Text(
                          r.cells[i],
                          textAlign: i > 1 ? TextAlign.right : TextAlign.left,
                          style: TextStyle(
                            fontFamily: 'DM Sans',
                            fontSize: i == 0 ? 9 : 10,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (page.summary) ...[
                  const SizedBox(height: 18),
                  Align(
                    alignment: Alignment.centerRight,
                    child: SizedBox(
                      width: 310,
                      child: Column(
                        children: [
                          total('Total Amount', data.total),
                          total(
                            estimate
                                ? 'Advance Received'
                                : 'Advance / Already Paid',
                            data.advance,
                          ),
                          if (estimate) total('Balance Due', data.due),
                          total(
                            estimate ? 'Grand Total' : 'Amount Paid',
                            estimate ? data.total : data.paid,
                            highlight: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (estimate)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              text(
                                'Notes / Terms',
                                size: 12,
                                bold: true,
                                color: billNavy,
                              ),
                              text(page.notes),
                            ],
                          ),
                        ),
                        const SizedBox(width: 26),
                        SizedBox(
                          width: 170,
                          child: Column(
                            children: [
                              const SizedBox(height: 64),
                              const Divider(thickness: .7),
                              text('Authorized Signature'),
                            ],
                          ),
                        ),
                      ],
                    )
                  else ...[
                    text('Payment Mode:  ${data.paymentMode}', bold: true),
                    text(
                      'Transaction Ref:  ${data.reference.isEmpty ? '—' : data.reference}',
                    ),
                    if (page.notes.isNotEmpty) text(page.notes),
                    const SizedBox(height: 28),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        text(
                          '________________________\nPaid By',
                          bold: true,
                          color: billNavy,
                        ),
                        text(
                          '________________________\nReceived By',
                          bold: true,
                          color: billNavy,
                        ),
                      ],
                    ),
                  ],
                ] else if (page.notes.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  text(
                    'Notes / Terms (continued)',
                    bold: true,
                    color: billNavy,
                  ),
                  text(page.notes),
                ],
              ],
            ),
          ),
          Positioned(
            bottom: 32,
            left: billMargin,
            right: billMargin,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                text(number, size: 8, color: Colors.grey),
                text(
                  'Page ${pageIndex + 1} of $pageCount',
                  size: 8,
                  color: Colors.grey,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawPath(
      Path()
        ..moveTo(0, 8)
        ..quadraticBezierTo(s.width * .25, -9, s.width * .55, 18)
        ..quadraticBezierTo(s.width * .8, 30, s.width, 0)
        ..lineTo(s.width, s.height)
        ..lineTo(0, s.height)
        ..close(),
      Paint()..color = const Color(0xffc9e4f5),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, 18)
        ..quadraticBezierTo(s.width * .3, 2, s.width * .58, 24)
        ..quadraticBezierTo(s.width * .85, 35, s.width, 12)
        ..lineTo(s.width, s.height)
        ..lineTo(0, s.height)
        ..close(),
      Paint()..color = const Color(0xff82bddc),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
