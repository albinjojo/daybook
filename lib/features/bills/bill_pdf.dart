import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'bill_models.dart';
import 'bill_layout.dart';

Future<Uint8List> createBillPdf(BillData data, String number) async {
  data.validate();
  final font = pw.Font.ttf(await rootBundle.load('assets/fonts/dmsans.ttf'));
  final boldFont = pw.Font.ttf(
    await rootBundle.load('assets/fonts/dmsans-bold.ttf'),
  );
  final logo = pw.MemoryImage(
    (await rootBundle.load('assets/bills/estimate-reference.png')).buffer
        .asUint8List(),
  );
  final doc = pw.Document(
    title: '${data.type.label} $number',
    author: data.brand,
    theme: pw.ThemeData.withFont(base: font, bold: boldFont),
  );
  final pages = planBill(data);
  final estimate = data.type == BillType.estimate;
  const navy = PdfColor.fromInt(0xff08385f),
      blue = PdfColor.fromInt(0xffdceaf4),
      border = PdfColor.fromInt(0xffb6bec6);
  pw.Widget text(
    String s, {
    double size = 10,
    bool bold = false,
    PdfColor color = PdfColors.black,
  }) => pw.Text(
    s,
    style: pw.TextStyle(
      font: bold ? boldFont : font,
      fontSize: size,
      height: 1.4,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: color,
    ),
  );
  pw.Widget field(String label, String value) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 6),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(width: 85, child: text(label)),
        pw.Expanded(child: text(value.isEmpty ? '—' : value)),
      ],
    ),
  );
  pw.Widget total(String label, int amount, {bool highlight = false}) =>
      pw.Container(
        color: highlight ? navy : null,
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: pw.Row(
          children: [
            pw.Expanded(
              child: text(
                label,
                bold: highlight,
                color: highlight ? PdfColors.white : PdfColors.black,
              ),
            ),
            text(
              bm(amount),
              bold: highlight,
              color: highlight ? PdfColors.white : PdfColors.black,
            ),
          ],
        ),
      );
  for (var pi = 0; pi < pages.length; pi++) {
    final page = pages[pi];
    final cols = billColumns(data.type);
    doc.addPage(
      pw.Page(
        pageFormat: const PdfPageFormat(billWidth, billHeight),
        margin: pw.EdgeInsets.zero,
        build: (context) => pw.Stack(
          children: [
            pw.Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: pw.SvgImage(
                svg: '<svg xmlns="http://www.w3.org/2000/svg" width="595" height="28" viewBox="0 0 595 28"><path d="M0 8 Q149 -9 327 18 Q476 30 595 0 L595 28 L0 28Z" fill="#c9e4f5"/><path d="M0 18 Q179 2 345 24 Q506 35 595 12 L595 28 L0 28Z" fill="#82bddc"/></svg>',
              ),
            ),
            pw.Positioned(
              left: billMargin,
              right: billMargin,
              top: 25,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.SizedBox(
                    height: 84,
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        if (estimate)
                          pw.Padding(
                            padding: const pw.EdgeInsets.only(right: 8),
                            child: pw.ClipRect(
                              child: pw.SizedBox(
                                width: 70,
                                height: 64,
                                child: pw.Stack(
                                  overflow: pw.Overflow.visible,
                                  children: [
                                    pw.Positioned(
                                      left: 0,
                                      top: 0,
                                      child: pw.Image(logo, width: 370),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        pw.Expanded(
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              text(
                                data.brand,
                                size: estimate ? 16 : 20,
                                bold: true,
                                color: navy,
                              ),
                              text(data.proprietor, size: 11),
                              text(data.brandPhone, size: 11),
                            ],
                          ),
                        ),
                        pw.SizedBox(width: 10),
                        pw.SizedBox(
                          width: estimate ? 154 : 205,
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              text(
                                estimate ? 'ESTIMATE' : 'PAYMENT VOUCHER',
                                size: estimate ? 24 : 19,
                                bold: true,
                                color: navy,
                              ),
                              text(
                                '${estimate ? 'Estimate' : 'Voucher'} No: $number',
                                size: 9,
                              ),
                              text('Date: ${data.date}'),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.Container(height: 1.2, color: navy),
                  pw.SizedBox(height: 12),
                  pw.SizedBox(
                    height: billDetailsHeight(data),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        text(
                          data.purpose.isEmpty ? 'Purpose' : data.purpose,
                          size: 12,
                          bold: true,
                        ),
                        pw.SizedBox(height: 6),
                        field(
                          estimate ? 'Customer name' : 'Paid to',
                          data.customer,
                        ),
                        field('Phone', data.phone),
                        field('Address', data.address),
                      ],
                    ),
                  ),
                  pw.Row(
                    children: List.generate(
                      cols.length,
                      (i) => pw.Container(
                        width: cols[i],
                        height: 29,
                        color: estimate && i < cols.length - 1 ? blue : navy,
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8),
                        alignment: i > 1
                            ? pw.Alignment.centerRight
                            : pw.Alignment.centerLeft,
                        child: text(
                          billHeadings(data.type)[i],
                          bold: true,
                          color: estimate && i < cols.length - 1
                              ? navy
                              : PdfColors.white,
                        ),
                      ),
                    ),
                  ),
                  ...page.rows.map(
                    (r) => pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: List.generate(
                        cols.length,
                        (i) => pw.Container(
                          width: cols[i],
                          height: r.height,
                          padding: const pw.EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: pw.BoxDecoration(
                            border: pw.Border(
                              bottom: const pw.BorderSide(
                                color: border,
                                width: .5,
                              ),
                              right: pw.BorderSide(
                                color: border,
                                width: i == cols.length - 1 ? 0 : .5,
                              ),
                            ),
                          ),
                          child: pw.Text(
                            r.cells[i],
                            textAlign: i > 1
                                ? pw.TextAlign.right
                                : pw.TextAlign.left,
                            style: pw.TextStyle(
                              font: font,
                              fontSize: i == 0 ? 9 : 10,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (page.summary) ...[
                    pw.SizedBox(height: 18),
                    pw.Align(
                      alignment: pw.Alignment.centerRight,
                      child: pw.SizedBox(
                        width: 310,
                        child: pw.Column(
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
                    pw.SizedBox(height: 20),
                    if (estimate)
                      pw.Row(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Expanded(
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                text(
                                  'Notes / Terms',
                                  size: 12,
                                  bold: true,
                                  color: navy,
                                ),
                                text(page.notes),
                              ],
                            ),
                          ),
                          pw.SizedBox(width: 26),
                          pw.SizedBox(
                            width: 170,
                            child: pw.Column(
                              children: [
                                pw.SizedBox(height: 64),
                                pw.Divider(thickness: .7),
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
                      pw.SizedBox(height: 28),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          text(
                            '________________________\nPaid By',
                            bold: true,
                            color: navy,
                          ),
                          text(
                            '________________________\nReceived By',
                            bold: true,
                            color: navy,
                          ),
                        ],
                      ),
                    ],
                  ] else if (page.notes.isNotEmpty) ...[
                    pw.SizedBox(height: 20),
                    text('Notes / Terms (continued)', bold: true, color: navy),
                    text(page.notes),
                  ],
                ],
              ),
            ),
            pw.Positioned(
              bottom: 32,
              left: billMargin,
              right: billMargin,
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  text(number, size: 8, color: PdfColors.grey),
                  text(
                    'Page ${pi + 1} of ${pages.length}',
                    size: 8,
                    color: PdfColors.grey,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
  return doc.save();
}
