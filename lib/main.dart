import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'features/bills/bill_repository.dart';
import 'config/supabase_config.dart';
import 'features/ledger/data/supabase_ledger_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final config = await SupabaseConfig.load();
    await Supabase.initialize(
      url: config.url,
      publishableKey: config.publishableKey,
    );
    runApp(
      DaybookApp(
        showIntro: true,
        repository: SupabaseLedgerRepository(Supabase.instance.client),
        billRepository: SupabaseBillRepository(Supabase.instance.client),
      ),
    );
  } catch (error) {
    runApp(DaybookApp(startupError: error));
  }
}
