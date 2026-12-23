import 'package:supabase_flutter/supabase_flutter.dart';

import 'bill_models.dart';

abstract class BillRepository {
  Future<void> delete(SavedBill bill);
  Future<List<SavedBill>> list({
    String search = '',
    BillType? type,
    String? from,
    String? until,
    int offset = 0,
  });
  Future<SavedBill> save({
    required String id,
    required BillData data,
    int version = 0,
    bool finalize = false,
    String? sourceId,
  });
}

class SupabaseBillRepository implements BillRepository {
  SupabaseBillRepository(this.client);
  final SupabaseClient client;
  @override
  Future<void> delete(SavedBill bill) async {
    await client.rpc(
      'daybook_delete_bill',
      params: {'p_id': bill.id, 'p_version': bill.version},
    );
  }

  @override
  Future<List<SavedBill>> list({
    String search = '',
    BillType? type,
    String? from,
    String? until,
    int offset = 0,
  }) async {
    final result = await client.rpc(
      'daybook_list_bills',
      params: {
        'p_search': search.trim(),
        'p_type': type?.name,
        'p_from': from,
        'p_until': until,
        'p_offset': offset,
      },
    );
    return (result as List)
        .map((j) => SavedBill.fromJson(Map<String, dynamic>.from(j)))
        .toList();
  }

  @override
  Future<SavedBill> save({
    required String id,
    required BillData data,
    int version = 0,
    bool finalize = false,
    String? sourceId,
  }) async {
    data.validate(finalizing: finalize);
    final result = await client.rpc(
      'daybook_save_bill',
      params: {
        'p_id': id,
        'p_data': data.toJson(),
        'p_version': version,
        'p_finalize': finalize,
        'p_source': sourceId,
      },
    );
    return SavedBill.fromJson(Map<String, dynamic>.from(result));
  }
}

String billError(Object e) {
  if (e is FormatException) return e.message;
  if (e is PostgrestException) {
    if (e.code == 'P0001') return e.message;
    if (e.code == 'PGRST202') {
      return 'Bill storage is not ready yet. Your details are still here; please try again after the database update.';
    }
  }
  return 'Could not save or load the bill. Check your connection and try again. Your entered details are still here.';
}
