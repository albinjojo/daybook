import '../ledger/domain/ledger_models.dart';

enum BillType { estimate, voucher }

extension BillTypeLabel on BillType {
  String get label =>
      this == BillType.estimate ? 'Estimate' : 'Payment voucher';
}

int billAmount(String value) {
  if (value.trim().isEmpty) return 0;
  if (!RegExp(r'^\d{1,9}(\.\d{1,2})?$').hasMatch(value.trim())) {
    throw const FormatException(
      'Enter an amount with up to two decimal places.',
    );
  }
  final parts = value.trim().split('.');
  return int.parse(parts[0]) * 100 +
      (parts.length == 2 ? int.parse(parts[1].padRight(2, '0')) : 0);
}

String billRupees(int value) =>
    '${value ~/ 100}.${(value % 100).toString().padLeft(2, '0')}';

class BillItem {
  const BillItem({
    required this.description,
    required this.amount,
    this.balance = 0,
  });
  final String description;
  final int amount, balance;
  Map<String, dynamic> toJson() => {
    'description': description,
    'amount': amount,
    'balance': balance,
  };
  factory BillItem.fromJson(Map<String, dynamic> j) => BillItem(
    description: j['description'] as String,
    amount: j['amount'] as int,
    balance: (j['balance'] as int?) ?? 0,
  );
}

class BillData {
  BillData({
    required this.type,
    required this.date,
    this.customer = '',
    this.phone = '',
    this.address = '',
    this.purpose = '',
    this.notes = '',
    this.advance = 0,
    this.paymentMode = 'Cash',
    this.reference = '',
    this.items = const [],
    this.brand = 'Alphonsa Tours & Travels',
    this.proprietor = 'Jojo Jacob',
    this.brandPhone = '9946144523, 9400233437',
    this.template = 1,
  });
  final BillType type;
  final String date,
      customer,
      phone,
      address,
      purpose,
      notes,
      paymentMode,
      reference,
      brand,
      proprietor,
      brandPhone;
  final int advance, template;
  final List<BillItem> items;
  int get total => items.fold(0, (s, i) => s + i.amount);
  int get due => total - advance;
  int get paid => type == BillType.voucher ? due : 0;
  int runningTotal(int index) =>
      items.take(index + 1).fold(0, (sum, item) => sum + item.amount);
  void validate({bool finalizing = false}) {
    checkedDate(date);
    if (template != 1) {
      throw const FormatException('This bill template needs a newer app.');
    }
    if (customer.length > 160 ||
        phone.length > 80 ||
        address.length > 800 ||
        purpose.length > 300 ||
        notes.length > 2000 ||
        reference.length > 160) {
      throw const FormatException('One of the details is too long.');
    }
    if (advance < 0 || advance > total || paid < 0 || paid > total - advance) {
      throw const FormatException(
        'Advance and amount paid cannot exceed the total.',
      );
    }
    if (items.any(
      (i) =>
          i.description.trim().isEmpty ||
          i.description.length > 2000 ||
          i.amount < 0 ||
          i.amount > 99999999999 ||
          i.balance < 0 ||
          i.balance > 99999999999,
    )) {
      throw const FormatException('Check each item’s description and amount.');
    }
    if (total > 999999999999) {
      throw const FormatException('The total is too large.');
    }
    if (finalizing &&
        (customer.trim().isEmpty ||
            purpose.trim().isEmpty ||
            items.isEmpty ||
            total <= 0)) {
      throw const FormatException(
        'Add a name, purpose and at least one item with an amount.',
      );
    }
  }

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'date': date,
    'customer': customer,
    'phone': phone,
    'address': address,
    'purpose': purpose,
    'notes': notes,
    'advance': advance,
    'paid': paid,
    'payment_mode': paymentMode,
    'reference': reference,
    'items': items
        .asMap()
        .entries
        .map(
          (e) => {
            ...e.value.toJson(),
            'balance': type == BillType.estimate ? runningTotal(e.key) : 0,
          },
        )
        .toList(),
    'brand': brand,
    'proprietor': proprietor,
    'brand_phone': brandPhone,
    'template': template,
  };
  factory BillData.fromJson(Map<String, dynamic> j) => BillData(
    type: BillType.values.byName(j['type']),
    date: j['date'],
    customer: j['customer'],
    phone: j['phone'],
    address: j['address'],
    purpose: j['purpose'],
    notes: j['notes'],
    advance: j['advance'],
    paymentMode: j['payment_mode'],
    reference: j['reference'],
    items: (j['items'] as List)
        .map((i) => BillItem.fromJson(Map<String, dynamic>.from(i)))
        .toList(),
    brand: j['brand'],
    proprietor: j['proprietor'],
    brandPhone: j['brand_phone'],
    template: j['template'],
  );
}

class SavedBill {
  const SavedBill({
    required this.id,
    required this.number,
    required this.version,
    required this.finalized,
    required this.data,
    this.sourceId,
  });
  final String id, number;
  final String? sourceId;
  final int version;
  final bool finalized;
  final BillData data;
  factory SavedBill.fromJson(Map<String, dynamic> j) => SavedBill(
    id: j['id'],
    number: j['number'],
    version: j['version'],
    finalized: j['finalized'],
    data: BillData.fromJson(Map<String, dynamic>.from(j['data'])),
    sourceId: j['source_id'],
  );
}
