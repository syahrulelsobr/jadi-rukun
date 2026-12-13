import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

void main() {
  final migration = File('../cloudflare/migrations/0001_initial_schema.sql');
  final database = sqlite3.openInMemory();
  try {
    database.execute(migration.readAsStringSync());
    database.execute(
      "INSERT INTO users(name,email,password_hash,role) VALUES ('Test Admin','admin@example.test','test-hash','super_admin')",
    );
    database.execute(
      "INSERT INTO members(number,name,joined_at) VALUES ('TEST-001','Test Member','2020-01-01')",
    );
    database.execute(
      "INSERT INTO dues(member_id,period,amount) VALUES (1,'2026-12',25000)",
    );
    database.execute(
      "INSERT INTO payments(transaction_no,member_id,amount,received_at,method,created_by) VALUES ('TEST-PAY-1',1,25000,'2026-12-01','cash',1)",
    );
    database.execute(
      'INSERT INTO payment_allocations(payment_id,due_id,amount) VALUES (1,1,10000)',
    );
    database.execute(
      'INSERT INTO payment_allocations(payment_id,due_id,amount) VALUES (1,1,15000)',
    );

    final funds = database.select(
      'SELECT id,balance FROM fund_balances ORDER BY id',
    );
    _expect(
        funds.map((row) => row['balance']).toList().toString() ==
            '[10000, 10000, 5000]',
        'Pembagian iuran harus 10.000/10.000/5.000');
    _expect(
      database.select('SELECT status FROM dues WHERE id=1').first['status'] ==
          'paid',
      'Tagihan harus lunas setelah pembayaran penuh',
    );

    database.execute(
      "INSERT INTO expenses(operation_id,description,category,total_amount,spent_at,created_by) VALUES ('TEST-EXP-1','Test expense','Other',1000,'2026-12-02',1)",
    );
    database.execute(
      'INSERT INTO expense_allocations(expense_id,fund_id,amount) VALUES (1,1,1000)',
    );
    _expect(
      database
              .select('SELECT balance FROM fund_balances WHERE id=1')
              .first['balance'] ==
          9000,
      'Pengeluaran harus mengurangi saldo dan dicatat',
    );

    var rejectedOverpayment = false;
    try {
      database.execute(
        'INSERT INTO payment_allocations(payment_id,due_id,amount) VALUES (1,1,1)',
      );
    } catch (_) {
      rejectedOverpayment = true;
    }
    _expect(
        rejectedOverpayment, 'Tagihan tidak boleh dibayar melebihi jumlahnya');

    var rejectedNegativeBalance = false;
    try {
      database.execute(
        'INSERT INTO expense_allocations(expense_id,fund_id,amount) VALUES (1,3,6000)',
      );
    } catch (_) {
      rejectedNegativeBalance = true;
    }
    _expect(rejectedNegativeBalance, 'Saldo dana tidak boleh negatif');
    _expect(
      database
              .select('SELECT COUNT(*) AS count FROM fund_ledger')
              .first['count'] ==
          7,
      'Ledger hanya mencatat transaksi yang berhasil',
    );
    stdout.writeln('Cloudflare D1 schema checks passed.');
  } finally {
    database.dispose();
  }
}

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}
