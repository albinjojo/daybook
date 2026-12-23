import 'dart:async';

import 'package:flutter/material.dart';
import 'package:file_saver/file_saver.dart';
import 'package:printing/printing.dart';
import 'package:uuid/uuid.dart';

import '../ledger/domain/ledger_models.dart' show dateOnly;
import '../ledger/presentation/design.dart';
import 'bill_models.dart';
import 'bill_repository.dart';
import 'bill_layout.dart';
import 'bill_pdf.dart';

class BillActions extends StatelessWidget {
  const BillActions({super.key, required this.repository});
  final BillRepository repository;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(
      children: [
        FilledButton.icon(
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            builder: (sheet) => SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Create bill', style: heading(25)),
                    const SizedBox(height: 16),
                    ...BillType.values.map(
                      (type) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          type == BillType.estimate
                              ? Icons.description_outlined
                              : Icons.receipt_long_outlined,
                          color: green,
                        ),
                        title: Text(type.label),
                        subtitle: Text(
                          type == BillType.estimate
                              ? 'Send a customer the amount to pay'
                              : 'Record a payment you made',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          Navigator.pop(sheet);
                          Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => BillEditor(
                                repository: repository,
                                type: type,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          icon: const Icon(Icons.add),
          label: const Text('Create bill'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => SavedBillsScreen(repository: repository),
            ),
          ),
          icon: const Icon(Icons.folder_open_outlined),
          label: const Text('Saved bills'),
        ),
      ],
    ),
  );
}

class SavedBillsScreen extends StatefulWidget {
  const SavedBillsScreen({super.key, required this.repository});
  final BillRepository repository;
  @override
  State<SavedBillsScreen> createState() => _SavedBillsState();
}

class _SavedBillsState extends State<SavedBillsScreen> {
  final search = TextEditingController();
  Timer? debounce;
  int request = 0;
  bool loading = false, more = false;
  String? error;
  BillType? type;
  DateTimeRange? range;
  List<SavedBill> bills = [];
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

  Future<void> load({bool append = false}) async {
    final token = ++request;
    setState(() {
      loading = true;
      error = null;
      if (!append) bills = [];
    });
    try {
      final result = await widget.repository.list(
        search: search.text,
        type: type,
        from: range == null ? null : dateOnly(range!.start),
        until: range == null
            ? null
            : dateOnly(range!.end.add(const Duration(days: 1))),
        offset: append ? bills.length : 0,
      );
      if (mounted && token == request) {
        setState(() {
          bills = [if (append) ...bills, ...result];
          more = result.length == 30;
          loading = false;
        });
      }
    } catch (e) {
      if (mounted && token == request) {
        setState(() {
          error = billError(e);
          loading = false;
        });
      }
    }
  }

  String? deleting;
  Future<void> deleteBill(SavedBill bill) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this bill?'),
        content: Text(
          '${bill.number}\n${bill.data.customer}\n\nThis removes the bill from Saved bills. Copies already shared or downloaded will remain.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => deleting = bill.id);
    try {
      await widget.repository.delete(bill);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Bill deleted')));
      await load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not delete this bill. Refresh and try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => deleting = null);
    }
  }

  Future<void> open(SavedBill bill) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => bill.finalized
            ? BillPreview(repository: widget.repository, bill: bill)
            : BillEditor(
                repository: widget.repository,
                type: bill.data.type,
                existing: bill,
              ),
      ),
    );
    if (mounted) load();
  }

  @override
  Widget build(BuildContext context) => PageFrame(
    child: RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Saved bills', style: heading(30)),
          const SizedBox(height: 16),
          TextField(
            controller: search,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Name, purpose or bill number',
            ),
            maxLength: 200,
            onChanged: (_) {
              debounce?.cancel();
              ++request;
              debounce = Timer(const Duration(milliseconds: 300), load);
            },
          ),
          Wrap(
            spacing: 12,
            children: [
              DropdownButton<BillType?>(
                value: type,
                items: [
                  const DropdownMenuItem(value: null, child: Text('All bills')),
                  ...BillType.values.map(
                    (t) => DropdownMenuItem(value: t, child: Text(t.label)),
                  ),
                ],
                onChanged: (v) {
                  type = v;
                  load();
                },
              ),
              TextButton.icon(
                icon: const Icon(Icons.calendar_month_outlined),
                label: Text(range == null ? 'All dates' : 'Selected dates'),
                onPressed: () async {
                  final value = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                    initialDateRange: range,
                  );
                  if (value != null && mounted) {
                    range = value;
                    load();
                  }
                },
              ),
              if (range != null)
                IconButton(
                  tooltip: 'Clear date filter',
                  onPressed: () {
                    range = null;
                    load();
                  },
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
          if (error != null) ...[
            Text(error!, style: const TextStyle(color: red)),
            TextButton(onPressed: load, child: const Text('Try again')),
          ],
          if (!loading && error == null && bills.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 30),
              child: Text(
                'No bills yet for these filters. Create a bill from My accounts.',
              ),
            ),
          ...bills.map(
            (b) => Card(
              color: Colors.white,
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                onTap: () => open(b),
                title: Text(
                  b.data.customer.isEmpty
                      ? 'Unnamed customer'
                      : b.data.customer,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                  ),
                ),
                subtitle: Text(
                  '${b.number} · ${b.data.type.label}${b.finalized ? '' : ' · Draft'}\n${b.data.purpose}\n${displayDate(b.data.date)}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      bm(b.data.total),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: green,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Delete bill',
                      onPressed: deleting != null ? null : () => deleteBill(b),
                      icon: deleting == b.id
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.delete_outline, color: red),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            ),
          if (more && !loading)
            OutlinedButton(
              onPressed: () => load(append: true),
              child: const Text('Load more'),
            ),
        ],
      ),
    ),
  );
}

class _ItemInputs {
  _ItemInputs([BillItem? item])
    : description = TextEditingController(text: item?.description),
      amount = TextEditingController(
        text: item == null ? '' : billRupees(item.amount),
      );
  final key = const Uuid().v4();
  final TextEditingController description, amount;
  void dispose() {
    description.dispose();
    amount.dispose();
  }

  BillItem read() => BillItem(
    description: description.text.trim(),
    amount: billAmount(amount.text),
  );
}

class BillEditor extends StatefulWidget {
  const BillEditor({
    super.key,
    required this.repository,
    required this.type,
    this.existing,
    this.revisionOf,
  });
  final BillRepository repository;
  final BillType type;
  final SavedBill? existing, revisionOf;
  @override
  State<BillEditor> createState() => _BillEditorState();
}

class _BillEditorState extends State<BillEditor> {
  late final seed = widget.existing?.data ?? widget.revisionOf?.data;
  late final id = widget.existing?.id ?? const Uuid().v4();
  late SavedBill? saved = widget.existing;
  late String date = seed?.date ?? dateOnly(DateTime.now());
  late String mode = seed?.paymentMode ?? 'Cash';
  late final name = TextEditingController(text: seed?.customer),
      phone = TextEditingController(text: seed?.phone),
      address = TextEditingController(text: seed?.address),
      purpose = TextEditingController(text: seed?.purpose),
      notes = TextEditingController(text: seed?.notes),
      advance = TextEditingController(
        text: seed == null ? '' : billRupees(seed!.advance),
      ),
      reference = TextEditingController(text: seed?.reference);
  late final List<_ItemInputs> items = (seed?.items.isNotEmpty ?? false)
      ? seed!.items.map(_ItemInputs.new).toList()
      : [_ItemInputs()];
  bool busy = false, dirty = false;
  String? error;
  @override
  void initState() {
    super.initState();
    for (final c in [
      name,
      phone,
      address,
      purpose,
      notes,
      advance,
      reference,
    ]) {
      c.addListener(mark);
    }
    for (final i in items) {
      listen(i);
    }
  }

  void listen(_ItemInputs i) {
    for (final c in [i.description, i.amount]) {
      c.addListener(mark);
    }
  }

  void mark() {
    if (mounted) setState(() => dirty = true);
  }

  @override
  void dispose() {
    for (final c in [
      name,
      phone,
      address,
      purpose,
      notes,
      advance,
      reference,
    ]) {
      c.dispose();
    }
    for (final i in items) {
      i.dispose();
    }
    super.dispose();
  }

  String runningAmount(int index) {
    try {
      return bm(
        items
            .take(index + 1)
            .fold<int>(0, (sum, item) => sum + billAmount(item.amount.text)),
      );
    } catch (_) {
      return '—';
    }
  }

  String remainingAmount() {
    try {
      return bm(
        items.fold<int>(0, (sum, item) => sum + billAmount(item.amount.text)) -
            billAmount(advance.text),
      );
    } catch (_) {
      return '—';
    }
  }

  BillData read() => BillData(
    type: widget.type,
    date: date,
    customer: name.text.trim(),
    phone: phone.text.trim(),
    address: address.text.trim(),
    purpose: purpose.text.trim(),
    notes: notes.text.trim(),
    advance: billAmount(advance.text),
    paymentMode: mode,
    reference: reference.text.trim(),
    items: items
        .where(
          (i) =>
              i.description.text.trim().isNotEmpty ||
              i.amount.text.trim().isNotEmpty,
        )
        .map((i) => i.read())
        .toList(),
    brand: seed?.brand ?? 'Alphonsa Tours & Travels',
    proprietor: seed?.proprietor ?? 'Jojo Jacob',
    brandPhone: seed?.brandPhone ?? '9946144523, 9400233437',
    template: seed?.template ?? 1,
  );
  Future<void> save({bool preview = false}) async {
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final data = read();
      data.validate();
      final result = await widget.repository.save(
        id: id,
        data: data,
        version: saved?.version ?? 0,
        sourceId: widget.revisionOf?.id ?? saved?.sourceId,
      );
      if (!mounted) return;
      setState(() {
        saved = result;
        dirty = false;
        busy = false;
      });
      if (preview) {
        final finalized = await Navigator.push<SavedBill>(
          context,
          MaterialPageRoute(
            builder: (_) => BillPreview(
              repository: widget.repository,
              bill: result,
              onFinalized: (value) {
                saved = value;
              },
            ),
          ),
        );
        if ((finalized != null || saved!.finalized) && mounted) {
          Navigator.pop(context);
        }
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Bill saved')));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = billError(e);
          busy = false;
        });
      }
    }
  }

  Future<void> leave() async {
    if (busy) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Leave without saving?'),
        content: const Text('Your latest changes have not been saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Discard changes'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      setState(() => dirty = false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
    }
  }

  Widget input(
    String label,
    TextEditingController controller, {
    int lines = 1,
    int? max,
    bool numeric = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controller,
      enabled: !busy,
      maxLines: lines,
      maxLength: max,
      keyboardType: numeric
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.multiline,
      decoration: InputDecoration(labelText: label, counterText: ''),
    ),
  );
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !dirty && !busy,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) leave();
    },
    child: PageFrame(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            widget.revisionOf != null
                ? 'Revise ${widget.type.label.toLowerCase()}'
                : 'Create ${widget.type.label.toLowerCase()}',
            style: heading(27),
          ),
          const SizedBox(height: 8),
          Text(
            saved?.number ?? 'Number assigned when saved',
            style: const TextStyle(color: muted),
          ),
          if (widget.revisionOf != null)
            Text('Based on ${widget.revisionOf!.number}'),
          const SizedBox(height: 20),
          input('Purpose of bill', purpose, max: 300, lines: 2),
          input(
            widget.type == BillType.estimate ? 'Customer name' : 'Paid to',
            name,
            max: 160,
          ),
          input('Phone', phone, max: 80),
          input('Address', address, max: 800, lines: 3),
          OutlinedButton.icon(
            onPressed: busy
                ? null
                : () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: DateTime.parse(date),
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (d != null && mounted) {
                      setState(() {
                        date = dateOnly(d);
                        dirty = true;
                      });
                    }
                  },
            icon: const Icon(Icons.calendar_month_outlined),
            label: Text(displayDate(date)),
          ),
          const SizedBox(height: 24),
          Text('Items', style: heading(22)),
          const SizedBox(height: 10),
          ...items.asMap().entries.map((entry) {
            final i = entry.value;
            final index = entry.key;
            return Container(
              key: ValueKey(i.key),
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: line),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Text(
                        '${index + 1}.',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Move item up',
                        onPressed: busy || index == 0
                            ? null
                            : () {
                                setState(() {
                                  items.removeAt(index);
                                  items.insert(index - 1, i);
                                  dirty = true;
                                });
                              },
                        icon: const Icon(Icons.arrow_upward, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Remove item',
                        onPressed: busy
                            ? null
                            : () {
                                setState(() {
                                  items.removeAt(index);
                                  dirty = true;
                                });
                                i.dispose();
                              },
                        icon: const Icon(Icons.close, size: 18),
                      ),
                    ],
                  ),
                  input('Description', i.description, lines: 2, max: 2000),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: input('Amount', i.amount, numeric: true)),
                      if (widget.type == BillType.estimate) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              'Balance\n${runningAmount(index)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            );
          }),
          OutlinedButton.icon(
            key: const Key('add-bill-item'),
            onPressed: busy
                ? null
                : () {
                    final i = _ItemInputs();
                    listen(i);
                    setState(() {
                      items.add(i);
                      dirty = true;
                    });
                  },
            icon: const Icon(Icons.add),
            label: const Text('Add item'),
          ),
          const SizedBox(height: 24),
          input(
            widget.type == BillType.estimate
                ? 'Advance received'
                : 'Advance / already paid',
            advance,
            numeric: true,
          ),
          if (widget.type == BillType.voucher) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                'Amount paid: ${remainingAmount()}',
                style: heading(20),
              ),
            ),
            DropdownButtonFormField<String>(
              initialValue: mode,
              decoration: const InputDecoration(labelText: 'Payment mode'),
              items: [
                'Cash',
                'UPI',
                'Bank Transfer',
                'Cheque',
              ].map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
              onChanged: busy
                  ? null
                  : (v) {
                      setState(() {
                        mode = v!;
                        dirty = true;
                      });
                    },
            ),
            const SizedBox(height: 12),
            input('Transaction reference', reference, max: 160),
          ],
          input('Notes / terms', notes, max: 2000, lines: 3),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(error!, style: const TextStyle(color: red)),
            ),
          FilledButton(
            onPressed: busy ? null : () => save(preview: true),
            child: Text(busy ? 'Saving…' : 'Save & preview'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: busy ? null : save,
            child: const Text('Save draft'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    ),
  );
}

class BillPreview extends StatefulWidget {
  const BillPreview({
    super.key,
    required this.repository,
    required this.bill,
    this.onFinalized,
  });
  final BillRepository repository;
  final SavedBill bill;
  final ValueChanged<SavedBill>? onFinalized;
  @override
  State<BillPreview> createState() => _BillPreviewState();
}

class _BillPreviewState extends State<BillPreview> {
  late SavedBill bill = widget.bill;
  bool busy = false;
  String? error;
  Future<void> export(bool share) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      bill.data.validate(finalizing: true);
      if (!bill.finalized) {
        final yes = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Finalize this bill?'),
            content: const Text(
              'This saves the version you are about to share or download. Later changes will create a new bill linked to this one.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Keep draft'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                child: const Text('Finalize'),
              ),
            ],
          ),
        );
        if (yes != true) return;
        bill = await widget.repository.save(
          id: bill.id,
          data: bill.data,
          version: bill.version,
          finalize: true,
          sourceId: bill.sourceId,
        );
        if (!mounted) return;
        widget.onFinalized?.call(bill);
        setState(() {});
      }
      final bytes = await createBillPdf(bill.data, bill.number);
      if (!mounted) return;
      if (share) {
        await Printing.sharePdf(bytes: bytes, filename: '${bill.number}.pdf');
      } else {
        await FileSaver.instance.saveAs(
          name: bill.number,
          bytes: bytes,
          fileExtension: 'pdf',
          mimeType: MimeType.pdf,
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = billError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plans = planBill(bill.data);
    return PopScope(
      canPop: !busy,
      onPopInvokedWithResult: (didPop, result) {},
      child: Scaffold(
        backgroundColor: accountPaper,
        appBar: AppBar(
          title: Text(bill.number),
          leading: IconButton(
            onPressed: busy
                ? null
                : () => Navigator.pop(context, bill.finalized ? bill : null),
            icon: const Icon(Icons.arrow_back),
          ),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: busy ? null : () => export(true),
                          icon: const Icon(Icons.share_outlined, size: 18),
                          label: const Text('Share PDF'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: busy ? null : () => export(false),
                          icon: const Icon(Icons.download_outlined, size: 18),
                          label: const Text('Download'),
                        ),
                      ),
                    ],
                  ),
                  if (!bill.finalized)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Draft · return to edit before sharing',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                    ),
                  if (bill.finalized)
                    TextButton(
                      onPressed: busy
                          ? null
                          : () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => BillEditor(
                                    repository: widget.repository,
                                    type: bill.data.type,
                                    revisionOf: bill,
                                  ),
                                ),
                              );
                            },
                      child: const Text('Create revised bill'),
                    ),
                  if (error != null)
                    Text(error!, style: const TextStyle(color: red)),
                  if (busy) const LinearProgressIndicator(),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: plans.length,
                itemBuilder: (c, i) => Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: AspectRatio(
                    aspectRatio: billWidth / billHeight,
                    child: LayoutBuilder(
                      builder: (c, box) => InteractiveViewer(
                        minScale: 1,
                        maxScale: 4,
                        child: FittedBox(
                          fit: BoxFit.contain,
                          child: BillPaper(
                            data: bill.data,
                            number: bill.number,
                            page: plans[i],
                            pageIndex: i,
                            pageCount: plans.length,
                          ),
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
}
