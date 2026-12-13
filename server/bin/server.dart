import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:sqlite3/sqlite3.dart';

late Database db;
final Random _random = Random.secure();
const _monthlyDues = 25000;
const _fundShares = [10000, 10000, 5000];

Future<void> main() async {
  db = sqlite3.open(
    Platform.environment['JADI_RUKUN_DB'] ?? 'jadi_rukun.sqlite',
  );
  _createSchema();
  _seedData();
  _ensureCurrentDues();

  final router = Router()
    ..post('/api/auth/login', _login)
    ..post('/api/auth/logout', _logout)
    ..get('/api/dashboard', _dashboard)
    ..get('/api/members', _members)
    ..post('/api/members', _createMember)
    ..patch('/api/members/<id>', _updateMember)
    ..get('/api/dues', _dues)
    ..get('/api/payments', _payments)
    ..post('/api/payments', _createPayment)
    ..get('/api/expenses', _expenses)
    ..post('/api/expenses', _createExpense)
    ..get('/api/reports', _reports)
    ..get('/api/users', _users)
    ..post('/api/users', _createUser);

  final handler = const Pipeline()
      .addMiddleware(_cors())
      .addMiddleware(logRequests())
      .addHandler(router.call);

  final server = await shelf_io.serve(
    handler,
    InternetAddress.anyIPv4,
    int.tryParse(Platform.environment['PORT'] ?? '') ?? 8081,
  );
  stdout.writeln('Jadi Rukun API berjalan di http://localhost:${server.port}');
}

Middleware _cors() {
  return (handler) {
    return (request) async {
      if (request.method == 'OPTIONS') {
        return Response.ok('', headers: _corsHeaders());
      }
      final response = await handler(request);
      return response.change(headers: {..._corsHeaders(), ...response.headers});
    };
  };
}

Map<String, String> _corsHeaders() => {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Headers': 'Content-Type, Authorization',
      'Access-Control-Allow-Methods': 'GET, POST, PATCH, DELETE, OPTIONS',
    };

void _createSchema() {
  db.execute('PRAGMA foreign_keys = ON');
  db.execute('''
    CREATE TABLE IF NOT EXISTS users (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      email TEXT NOT NULL UNIQUE,
      password_hash TEXT NOT NULL,
      role TEXT NOT NULL CHECK(role IN ('super_admin','admin','user')),
      member_id INTEGER REFERENCES members(id),
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
    )
  ''');
  db.execute('''
    CREATE TABLE IF NOT EXISTS members (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      number TEXT NOT NULL UNIQUE,
      name TEXT NOT NULL,
      address TEXT,
      phone TEXT,
      joined_at TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','inactive')),
      inactive_reason TEXT,
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
    )
  ''');
  _ensureColumn('users', 'member_id', 'INTEGER REFERENCES members(id)');
  db.execute('''
    CREATE TABLE IF NOT EXISTS sessions (
      token TEXT PRIMARY KEY,
      user_id INTEGER NOT NULL,
      expires_at TEXT NOT NULL,
      FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
    )
  ''');
  db.execute('''
    CREATE TABLE IF NOT EXISTS fund_balances (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL UNIQUE,
      balance INTEGER NOT NULL DEFAULT 0,
      opening_balance INTEGER NOT NULL DEFAULT 0
    )
  ''');
  final openingColumnAdded = _ensureColumn(
      'fund_balances', 'opening_balance', 'INTEGER NOT NULL DEFAULT 0');
  if (openingColumnAdded) {
    db.execute('UPDATE fund_balances SET opening_balance=balance');
  }
  db.execute('''
    CREATE TABLE IF NOT EXISTS dues (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      member_id INTEGER NOT NULL,
      period TEXT NOT NULL,
      amount INTEGER NOT NULL CHECK(amount > 0),
      paid_amount INTEGER NOT NULL DEFAULT 0 CHECK(paid_amount >= 0),
      status TEXT NOT NULL DEFAULT 'unpaid'
        CHECK(status IN ('unpaid','partial','paid')),
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
      UNIQUE(member_id,period),
      FOREIGN KEY(member_id) REFERENCES members(id)
    )
  ''');
  db.execute('''
    CREATE TABLE IF NOT EXISTS payments (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      transaction_no TEXT NOT NULL UNIQUE,
      member_id INTEGER NOT NULL,
      amount INTEGER NOT NULL CHECK(amount > 0),
      received_at TEXT NOT NULL,
      method TEXT NOT NULL CHECK(method IN ('cash','transfer')),
      note TEXT,
      created_by INTEGER NOT NULL,
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
      FOREIGN KEY(member_id) REFERENCES members(id),
      FOREIGN KEY(created_by) REFERENCES users(id)
    )
  ''');
  db.execute('''
    CREATE TABLE IF NOT EXISTS payment_allocations (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      payment_id INTEGER NOT NULL,
      due_id INTEGER NOT NULL,
      amount INTEGER NOT NULL CHECK(amount > 0),
      FOREIGN KEY(payment_id) REFERENCES payments(id),
      FOREIGN KEY(due_id) REFERENCES dues(id)
    )
  ''');
  db.execute('''
    CREATE TABLE IF NOT EXISTS expenses (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      description TEXT NOT NULL,
      category TEXT NOT NULL,
      total_amount INTEGER NOT NULL CHECK(total_amount > 0),
      spent_at TEXT NOT NULL,
      note TEXT,
      created_by INTEGER NOT NULL,
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
      FOREIGN KEY(created_by) REFERENCES users(id)
    )
  ''');
  db.execute('''
    CREATE TABLE IF NOT EXISTS expense_allocations (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      expense_id INTEGER NOT NULL,
      fund_id INTEGER NOT NULL,
      amount INTEGER NOT NULL CHECK(amount > 0),
      FOREIGN KEY(expense_id) REFERENCES expenses(id),
      FOREIGN KEY(fund_id) REFERENCES fund_balances(id)
    )
  ''');
  db.execute('''
    CREATE TABLE IF NOT EXISTS fund_ledger (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      fund_id INTEGER NOT NULL,
      direction TEXT NOT NULL CHECK(direction IN ('in','out')),
      amount INTEGER NOT NULL CHECK(amount > 0),
      occurred_at TEXT NOT NULL,
      payment_id INTEGER,
      expense_id INTEGER,
      description TEXT NOT NULL,
      created_by INTEGER NOT NULL,
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
      FOREIGN KEY(fund_id) REFERENCES fund_balances(id),
      FOREIGN KEY(payment_id) REFERENCES payments(id),
      FOREIGN KEY(expense_id) REFERENCES expenses(id),
      FOREIGN KEY(created_by) REFERENCES users(id)
    )
  ''');
  db.execute('''
    CREATE TABLE IF NOT EXISTS activities (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      title TEXT NOT NULL,
      description TEXT,
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
    )
  ''');
}

bool _ensureColumn(String table, String column, String definition) {
  final columns = db.select('PRAGMA table_info($table)');
  if (columns.any((row) => row['name'] == column)) return false;
  db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
  return true;
}

String _hash(String value) => sha256.convert(utf8.encode(value)).toString();

void _seedData() {
  final funds = [
    ['Dana Sosial', 0, 0],
    ['Dana Halal Bihalal', 0, 0],
    ['Dana Santunan', 0, 0],
  ];
  for (final fund in funds) {
    db.execute(
      'INSERT OR IGNORE INTO fund_balances(name,balance,opening_balance) VALUES (?,?,?)',
      fund,
    );
  }

  final userCount =
      db.select('SELECT COUNT(*) AS count FROM users').first['count'] as int;
  if (userCount == 0) {
    final email = (Platform.environment['JADI_RUKUN_BOOTSTRAP_EMAIL'] ?? '')
        .trim()
        .toLowerCase();
    final password =
        Platform.environment['JADI_RUKUN_BOOTSTRAP_PASSWORD'] ?? '';
    final name =
        (Platform.environment['JADI_RUKUN_BOOTSTRAP_NAME'] ?? '').trim();
    if (email.isEmpty || name.isEmpty || password.length < 12) {
      stderr.writeln(
        'Akun awal belum dibuat. Atur JADI_RUKUN_BOOTSTRAP_EMAIL, '
        'JADI_RUKUN_BOOTSTRAP_NAME, dan JADI_RUKUN_BOOTSTRAP_PASSWORD '
        '(minimal 12 karakter), lalu jalankan ulang backend.',
      );
      return;
    }
    db.execute(
      'INSERT INTO users(name,email,password_hash,role) VALUES (?,?,?,?)',
      [name, email, _hash(password), 'super_admin'],
    );
  }
}

String _currentPeriod() {
  final now = DateTime.now();
  return '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}';
}

String _nextPeriod(String period) {
  final parts = period.split('-').map(int.parse).toList();
  final next = DateTime(parts[0], parts[1] + 1);
  return '${next.year.toString().padLeft(4, '0')}-${next.month.toString().padLeft(2, '0')}';
}

void _ensureCurrentDues() {
  final current = _currentPeriod();
  final members = db.select(
    "SELECT id FROM members WHERE status='active' AND substr(joined_at,1,7)<=?",
    [current],
  );
  for (final member in members) {
    db.execute(
      "INSERT OR IGNORE INTO dues(member_id,period,amount) VALUES (?, ?, ?)",
      [member['id'], current, _monthlyDues],
    );
  }
}

Future<Map<String, dynamic>?> _authenticate(Request request) async {
  final authorization = request.headers['authorization'];
  if (authorization == null || !authorization.startsWith('Bearer ')) {
    return null;
  }
  final result = db.select('''
    SELECT u.id,u.name,u.email,u.role,u.member_id
    FROM sessions s JOIN users u ON u.id=s.user_id
    WHERE s.token=? AND s.expires_at > datetime('now')
  ''', [authorization.substring(7)]);
  if (result.isEmpty) return null;
  return result.first.cast<String, dynamic>();
}

bool _canManage(Map<String, dynamic> user) =>
    user['role'] == 'super_admin' || user['role'] == 'admin';

Response _json(Object body, {int status = 200}) => Response(
      status,
      headers: {'content-type': 'application/json'},
      body: jsonEncode(body),
    );

Future<Map<String, dynamic>> _readBody(Request request) async {
  final decoded = jsonDecode(await request.readAsString());
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('Body harus berupa objek JSON');
  }
  return decoded;
}

Response _unauthorized() => _json({'error': 'Sesi tidak valid'}, status: 401);

Future<Response> _login(Request request) async {
  final body = await _readBody(request);
  final email = (body['email'] as String? ?? '').trim().toLowerCase();
  final password = body['password'] as String? ?? '';
  final result = db.select(
    'SELECT id,name,email,role,password_hash,member_id FROM users WHERE lower(email)=?',
    [email],
  );
  if (result.isEmpty || result.first['password_hash'] != _hash(password)) {
    return _json({'error': 'Email atau kata sandi tidak sesuai'}, status: 401);
  }
  final user = result.first;
  final token = base64Url.encode(
    List<int>.generate(32, (_) => _random.nextInt(256)),
  );
  db.execute(
    "INSERT INTO sessions(token,user_id,expires_at) VALUES (?, ?, datetime('now','+12 hours'))",
    [token, user['id']],
  );
  _ensureCurrentDues();
  return _json({
    'token': token,
    'user': {
      'id': user['id'],
      'name': user['name'],
      'email': user['email'],
      'role': user['role'],
      'memberId': user['member_id'],
    },
  });
}

Future<Response> _logout(Request request) async {
  if (await _authenticate(request) == null) return _unauthorized();
  db.execute(
    'DELETE FROM sessions WHERE token=?',
    [request.headers['authorization']!.substring(7)],
  );
  return _json({'success': true});
}

Future<Response> _dashboard(Request request) async {
  final user = await _authenticate(request);
  if (user == null) return _unauthorized();
  _ensureCurrentDues();
  final memberCounts =
      db.select('SELECT status,COUNT(*) AS count FROM members GROUP BY status');
  int countStatus(String status) => memberCounts
      .where((row) => row['status'] == status)
      .fold<int>(0, (sum, row) => sum + (row['count'] as int));

  final funds =
      db.select('SELECT id,name,balance FROM fund_balances ORDER BY id');
  final activities = db.select(
    'SELECT title,description,created_at FROM activities ORDER BY id DESC LIMIT 6',
  );
  final month = _currentPeriod();
  final cashRow = db.select(
    "SELECT COALESCE(SUM(amount),0) AS total FROM payments WHERE substr(received_at,1,7)=?",
    [month],
  ).first;
  final expenseRow = db.select(
    "SELECT COALESCE(SUM(total_amount),0) AS total FROM expenses WHERE substr(spent_at,1,7)=?",
    [month],
  ).first;
  final unpaid = <Map<String, Object?>>[];
  if (user['role'] == 'user' && user['member_id'] != null) {
    final dues = db.select('''
      SELECT id,period,amount,paid_amount,status
      FROM dues
      WHERE member_id=? AND paid_amount<amount
      ORDER BY period
    ''', [user['member_id']]);
    unpaid.addAll(dues.map((row) => {
          'id': row['id'],
          'period': row['period'],
          'amount': row['amount'],
          'paidAmount': row['paid_amount'],
          'remaining': (row['amount'] as int) - (row['paid_amount'] as int),
          'status': row['status'],
        }));
  }
  final dueCounts = db.select('''
    SELECT status,COUNT(*) AS count FROM dues WHERE period=? GROUP BY status
  ''', [month]);

  return _json({
    'activeMembers': countStatus('active'),
    'inactiveMembers': countStatus('inactive'),
    'funds': funds
        .map((row) => {
              'id': row['id'],
              'name': row['name'],
              'balance': row['balance'],
            })
        .toList(),
    'activities': activities
        .map((row) => {
              'title': row['title'],
              'description': row['description'],
              'createdAt': row['created_at'],
            })
        .toList(),
    'month': month,
    'cashReceivedThisMonth': cashRow['total'],
    'expensesThisMonth': expenseRow['total'],
    'duesThisMonth': {
      for (final row in dueCounts) row['status'] as String: row['count'],
    },
    'memberLinked': user['member_id'] != null,
    'unpaidDues': unpaid,
  });
}

Future<Response> _members(Request request) async {
  final user = await _authenticate(request);
  if (user == null) return _unauthorized();
  final rows = user['role'] == 'user'
      ? db.select(
          'SELECT id,number,name,address,phone,joined_at,status,inactive_reason FROM members WHERE id=?',
          [user['member_id'] ?? -1],
        )
      : db.select(
          'SELECT id,number,name,address,phone,joined_at,status,inactive_reason FROM members ORDER BY id DESC',
        );
  return _json(rows
      .map((row) => {
            'id': row['id'],
            'number': row['number'],
            'name': row['name'],
            'address': row['address'],
            'phone': row['phone'],
            'joinedAt': row['joined_at'],
            'isActive': row['status'] == 'active',
            'inactiveReason': row['inactive_reason'],
          })
      .toList());
}

Future<Response> _createMember(Request request) async {
  final user = await _authenticate(request);
  if (user == null) return _unauthorized();
  if (!_canManage(user)) {
    return _json({'error': 'Peran Anda tidak dapat mengubah anggota'},
        status: 403);
  }
  final body = await _readBody(request);
  final number = (body['number'] as String? ?? '').trim();
  final name = (body['name'] as String? ?? '').trim();
  final phone = (body['phone'] as String? ?? '').trim();
  final address = (body['address'] as String? ?? '').trim();
  if (number.isEmpty || name.isEmpty) {
    return _json({'error': 'Nomor dan nama anggota wajib diisi'}, status: 400);
  }
  if (db.select('SELECT id FROM members WHERE lower(number)=lower(?)',
      [number]).isNotEmpty) {
    return _json({'error': 'Nomor anggota sudah digunakan'}, status: 409);
  }
  db.execute(
    'INSERT INTO members(number,name,address,phone,joined_at) VALUES (?,?,?,?,date(?))',
    [
      number,
      name,
      address.isEmpty ? null : address,
      phone.isEmpty ? null : phone,
      body['joinedAt'] ?? DateTime.now().toIso8601String().substring(0, 10),
    ],
  );
  final id = db.lastInsertRowId;
  _ensureCurrentDues();
  db.execute(
    "INSERT INTO activities(title,description) VALUES ('Anggota baru',?)",
    ['$name ditambahkan ke daftar anggota'],
  );
  return _json({'id': id, 'number': number, 'name': name}, status: 201);
}

Future<Response> _updateMember(Request request, String id) async {
  final user = await _authenticate(request);
  if (user == null) return _unauthorized();
  if (!_canManage(user)) {
    return _json({'error': 'Peran Anda tidak dapat mengubah anggota'},
        status: 403);
  }
  final memberId = int.tryParse(id);
  if (memberId == null ||
      db.select('SELECT id FROM members WHERE id=?', [memberId]).isEmpty) {
    return _json({'error': 'Anggota tidak ditemukan'}, status: 404);
  }
  final body = await _readBody(request);
  final isActive = body['isActive'] as bool?;
  if (isActive == null) {
    return _json({'error': 'Status anggota wajib diisi'}, status: 400);
  }
  final reason = (body['inactiveReason'] as String? ?? '').trim();
  if (!isActive && reason.isEmpty) {
    return _json({'error': 'Alasan nonaktif wajib diisi'}, status: 400);
  }
  db.execute(
    'UPDATE members SET status=?,inactive_reason=? WHERE id=?',
    [isActive ? 'active' : 'inactive', isActive ? null : reason, memberId],
  );
  return _json({'success': true});
}

Future<Response> _dues(Request request) async {
  final user = await _authenticate(request);
  if (user == null) return _unauthorized();
  _ensureCurrentDues();
  final period = request.url.queryParameters['period'];
  final parameters = <Object?>[];
  var sql = '''
    SELECT d.id,d.member_id,d.period,d.amount,d.paid_amount,d.status,
           m.number AS member_number,m.name AS member_name
    FROM dues d JOIN members m ON m.id=d.member_id
  ''';
  if (user['role'] == 'user') {
    sql += ' WHERE d.member_id=?';
    parameters.add(user['member_id'] ?? -1);
    if (period != null) {
      sql += ' AND d.period=?';
      parameters.add(period);
    }
  } else if (period != null) {
    sql += ' WHERE d.period=?';
    parameters.add(period);
  }
  sql += ' ORDER BY d.period DESC,m.name';
  final rows = db.select(sql, parameters);
  return _json(rows
      .map((row) => {
            'id': row['id'],
            'memberId': row['member_id'],
            'memberNumber': row['member_number'],
            'memberName': row['member_name'],
            'period': row['period'],
            'amount': row['amount'],
            'paidAmount': row['paid_amount'],
            'remaining': (row['amount'] as int) - (row['paid_amount'] as int),
            'status': row['status'],
          })
      .toList());
}

Future<Response> _payments(Request request) async {
  final user = await _authenticate(request);
  if (user == null) return _unauthorized();
  if (!_canManage(user)) {
    return _json({'error': 'Hanya Admin yang dapat melihat daftar penerimaan'},
        status: 403);
  }
  final rows = db.select('''
    SELECT p.id,p.transaction_no,p.amount,p.received_at,p.method,p.note,
           m.number AS member_number,m.name AS member_name,u.name AS recorded_by
    FROM payments p
    JOIN members m ON m.id=p.member_id
    JOIN users u ON u.id=p.created_by
    ORDER BY p.id DESC LIMIT 500
  ''');
  return _json(rows
      .map((row) => {
            'id': row['id'],
            'transactionNo': row['transaction_no'],
            'amount': row['amount'],
            'receivedAt': row['received_at'],
            'method': row['method'],
            'note': row['note'],
            'memberNumber': row['member_number'],
            'memberName': row['member_name'],
            'recordedBy': row['recorded_by'],
          })
      .toList());
}

Future<Response> _createPayment(Request request) async {
  final user = await _authenticate(request);
  if (user == null) return _unauthorized();
  if (!_canManage(user)) {
    return _json({'error': 'Hanya Admin yang dapat mencatat pembayaran'},
        status: 403);
  }
  final body = await _readBody(request);
  final memberId = body['memberId'] as int?;
  final amount = body['amount'] as int?;
  final method = body['method'] as String? ?? 'cash';
  final receivedAt = body['receivedAt'] as String? ??
      DateTime.now().toIso8601String().substring(0, 10);
  if (memberId == null ||
      amount == null ||
      amount <= 0 ||
      amount > 25000000 ||
      !['cash', 'transfer'].contains(method)) {
    return _json({'error': 'Data pembayaran tidak valid'}, status: 400);
  }
  if (db.select('SELECT id FROM members WHERE id=?', [memberId]).isEmpty) {
    return _json({'error': 'Anggota tidak ditemukan'}, status: 404);
  }
  if (DateTime.tryParse(receivedAt) == null) {
    return _json({'error': 'Tanggal penerimaan tidak valid'}, status: 400);
  }

  db.execute('BEGIN IMMEDIATE');
  try {
    final transactionNo =
        'JR-${DateTime.now().millisecondsSinceEpoch}-${_random.nextInt(10000).toString().padLeft(4, '0')}';
    db.execute(
      'INSERT INTO payments(transaction_no,member_id,amount,received_at,method,note,created_by) VALUES (?,?,?,?,?,?,?)',
      [
        transactionNo,
        memberId,
        amount,
        receivedAt.substring(0, 10),
        method,
        (body['note'] as String? ?? '').trim(),
        user['id'],
      ],
    );
    final paymentId = db.lastInsertRowId;
    var remaining = amount;
    final allocations = <Map<String, Object>>[];
    while (remaining > 0) {
      var dueRows = db.select(
        'SELECT id,period,amount,paid_amount FROM dues WHERE member_id=? AND paid_amount<amount ORDER BY period LIMIT 1',
        [memberId],
      );
      if (dueRows.isEmpty) {
        final latest = db.select(
          'SELECT MAX(period) AS period FROM dues WHERE member_id=?',
          [memberId],
        ).first['period'] as String?;
        final period = latest == null ? _currentPeriod() : _nextPeriod(latest);
        db.execute(
          'INSERT INTO dues(member_id,period,amount) VALUES (?,?,?)',
          [memberId, period, _monthlyDues],
        );
        dueRows = db.select(
          'SELECT id,period,amount,paid_amount FROM dues WHERE member_id=? AND period=?',
          [memberId, period],
        );
      }
      final due = dueRows.first;
      final dueId = due['id'] as int;
      final oldPaid = due['paid_amount'] as int;
      final dueRemaining = (due['amount'] as int) - oldPaid;
      final allocated = min(remaining, dueRemaining);
      final newPaid = oldPaid + allocated;
      final oldShare = _shareFor(oldPaid);
      final newShare = _shareFor(newPaid);
      final shares = List<int>.generate(
        3,
        (index) => newShare[index] - oldShare[index],
      );

      db.execute(
        'INSERT INTO payment_allocations(payment_id,due_id,amount) VALUES (?,?,?)',
        [paymentId, dueId, allocated],
      );
      db.execute(
        'UPDATE dues SET paid_amount=?,status=? WHERE id=?',
        [newPaid, newPaid == due['amount'] ? 'paid' : 'partial', dueId],
      );
      for (var index = 0; index < shares.length; index++) {
        if (shares[index] == 0) continue;
        final fund = db.select(
          'SELECT id FROM fund_balances ORDER BY id LIMIT 1 OFFSET ?',
          [index],
        ).first;
        final fundId = fund['id'] as int;
        db.execute(
          'UPDATE fund_balances SET balance=balance+? WHERE id=?',
          [shares[index], fundId],
        );
        db.execute(
          "INSERT INTO fund_ledger(fund_id,direction,amount,occurred_at,payment_id,description,created_by) VALUES (?,'in',?,?,?,?,?)",
          [
            fundId,
            shares[index],
            receivedAt.substring(0, 10),
            paymentId,
            'Pembayaran ${due['period']}',
            user['id'],
          ],
        );
      }
      allocations.add({
        'period': due['period'] as String,
        'amount': allocated,
      });
      remaining -= allocated;
    }
    db.execute(
      "INSERT INTO activities(title,description) VALUES ('Iuran diterima',?)",
      [
        'Pembayaran ${_rupiah(amount)} dari anggota $memberId dicatat oleh ${user['name']}',
      ],
    );
    db.execute('COMMIT');
    return _json({
      'id': paymentId,
      'transactionNo': transactionNo,
      'amount': amount,
      'allocations': allocations,
    }, status: 201);
  } catch (_) {
    db.execute('ROLLBACK');
    rethrow;
  }
}

List<int> _shareFor(int amount) => [
      amount * _fundShares[0] ~/ _monthlyDues,
      amount * _fundShares[1] ~/ _monthlyDues,
      amount -
          (amount * _fundShares[0] ~/ _monthlyDues) -
          (amount * _fundShares[1] ~/ _monthlyDues),
    ];

Future<Response> _expenses(Request request) async {
  final user = await _authenticate(request);
  if (user == null) return _unauthorized();
  if (!_canManage(user)) {
    return _json(
        {'error': 'Hanya Admin yang dapat melihat transaksi pengeluaran'},
        status: 403);
  }
  final rows = db.select('''
    SELECT e.id,e.description,e.category,e.total_amount,e.spent_at,e.note,
           u.name AS recorded_by
    FROM expenses e JOIN users u ON u.id=e.created_by
    ORDER BY e.id DESC LIMIT 500
  ''');
  final result = <Map<String, Object?>>[];
  for (final row in rows) {
    final allocations = db.select('''
      SELECT f.name,a.amount FROM expense_allocations a
      JOIN fund_balances f ON f.id=a.fund_id WHERE a.expense_id=?
    ''', [row['id']]);
    result.add({
      'id': row['id'],
      'description': row['description'],
      'category': row['category'],
      'totalAmount': row['total_amount'],
      'spentAt': row['spent_at'],
      'note': row['note'],
      'recordedBy': row['recorded_by'],
      'allocations': allocations
          .map((allocation) => {
                'fund': allocation['name'],
                'amount': allocation['amount'],
              })
          .toList(),
    });
  }
  return _json(result);
}

Future<Response> _createExpense(Request request) async {
  final user = await _authenticate(request);
  if (user == null) return _unauthorized();
  if (!_canManage(user)) {
    return _json({'error': 'Hanya Admin yang dapat mencatat pengeluaran'},
        status: 403);
  }
  final body = await _readBody(request);
  final description = (body['description'] as String? ?? '').trim();
  final category = (body['category'] as String? ?? '').trim();
  final total = body['totalAmount'] as int?;
  final spentAt = body['spentAt'] as String? ??
      DateTime.now().toIso8601String().substring(0, 10);
  final rawAllocations = body['allocations'];
  if (description.isEmpty ||
      category.isEmpty ||
      total == null ||
      total <= 0 ||
      rawAllocations is! List ||
      rawAllocations.isEmpty ||
      DateTime.tryParse(spentAt) == null) {
    return _json({'error': 'Data pengeluaran tidak valid'}, status: 400);
  }
  final allocations = <Map<String, int>>[];
  for (final item in rawAllocations) {
    if (item is! Map ||
        item['fundId'] is! int ||
        item['amount'] is! int ||
        (item['amount'] as int) <= 0) {
      return _json({'error': 'Rincian alokasi dana tidak valid'}, status: 400);
    }
    allocations.add({
      'fundId': item['fundId'] as int,
      'amount': item['amount'] as int,
    });
  }
  if (allocations.map((item) => item['fundId']).toSet().length !=
      allocations.length) {
    return _json({'error': 'Setiap pos dana hanya boleh dipilih sekali'},
        status: 400);
  }
  if (allocations.fold<int>(0, (sum, item) => sum + item['amount']!) != total) {
    return _json(
        {'error': 'Jumlah alokasi harus sama dengan total pengeluaran'},
        status: 400);
  }

  db.execute('BEGIN IMMEDIATE');
  try {
    for (final allocation in allocations) {
      final fund = db.select(
        'SELECT name,balance FROM fund_balances WHERE id=?',
        [allocation['fundId']],
      );
      if (fund.isEmpty) {
        db.execute('ROLLBACK');
        return _json({'error': 'Pos dana tidak ditemukan'}, status: 400);
      }
      if ((fund.first['balance'] as int) < allocation['amount']!) {
        db.execute('ROLLBACK');
        return _json({
          'error': 'Saldo ${fund.first['name']} tidak mencukupi',
        }, status: 409);
      }
    }
    db.execute(
      'INSERT INTO expenses(description,category,total_amount,spent_at,note,created_by) VALUES (?,?,?,?,?,?)',
      [
        description,
        category,
        total,
        spentAt.substring(0, 10),
        (body['note'] as String? ?? '').trim(),
        user['id'],
      ],
    );
    final expenseId = db.lastInsertRowId;
    for (final allocation in allocations) {
      final fundId = allocation['fundId']!;
      final amount = allocation['amount']!;
      db.execute(
        'INSERT INTO expense_allocations(expense_id,fund_id,amount) VALUES (?,?,?)',
        [expenseId, fundId, amount],
      );
      db.execute(
        'UPDATE fund_balances SET balance=balance-? WHERE id=? AND balance>=?',
        [amount, fundId, amount],
      );
      db.execute(
        "INSERT INTO fund_ledger(fund_id,direction,amount,occurred_at,expense_id,description,created_by) VALUES (?,'out',?,?,?,?,?)",
        [
          fundId,
          amount,
          spentAt.substring(0, 10),
          expenseId,
          description,
          user['id'],
        ],
      );
    }
    db.execute(
      "INSERT INTO activities(title,description) VALUES ('Pengeluaran dicatat',?)",
      ['$description sebesar ${_rupiah(total)} dicatat oleh ${user['name']}'],
    );
    db.execute('COMMIT');
    return _json({'id': expenseId, 'totalAmount': total}, status: 201);
  } catch (_) {
    db.execute('ROLLBACK');
    rethrow;
  }
}

Future<Response> _reports(Request request) async {
  final user = await _authenticate(request);
  if (user == null) return _unauthorized();
  final today = DateTime.now().toIso8601String().substring(0, 10);
  final start =
      request.url.queryParameters['from'] ?? '${today.substring(0, 7)}-01';
  final end = request.url.queryParameters['to'] ?? today;
  if (DateTime.tryParse(start) == null || DateTime.tryParse(end) == null) {
    return _json({'error': 'Rentang tanggal tidak valid'}, status: 400);
  }

  final cash = db.select(
    'SELECT COALESCE(SUM(amount),0) AS total FROM payments WHERE date(received_at) BETWEEN date(?) AND date(?)',
    [start, end],
  ).first['total'];
  final incomeRows = db.select('''
    SELECT d.period,COALESCE(SUM(a.amount),0) AS total
    FROM payment_allocations a
    JOIN dues d ON d.id=a.due_id
    JOIN payments p ON p.id=a.payment_id
    WHERE date(p.received_at) BETWEEN date(?) AND date(?)
    GROUP BY d.period ORDER BY d.period
  ''', [start, end]);
  final expense = db.select(
    'SELECT COALESCE(SUM(total_amount),0) AS total FROM expenses WHERE date(spent_at) BETWEEN date(?) AND date(?)',
    [start, end],
  ).first['total'];
  final funds = db.select('''
    SELECT f.id,f.name,f.balance,f.opening_balance,
      COALESCE(SUM(CASE WHEN l.direction='in' THEN l.amount ELSE 0 END),0) AS income,
      COALESCE(SUM(CASE WHEN l.direction='out' THEN l.amount ELSE 0 END),0) AS expense
    FROM fund_balances f
    LEFT JOIN fund_ledger l ON l.fund_id=f.id
      AND date(l.occurred_at) BETWEEN date(?) AND date(?)
    GROUP BY f.id ORDER BY f.id
  ''', [start, end]);
  final expenseRows = user['role'] == 'user' ? <Row>[] : db.select('''
          SELECT e.id,e.description,e.category,e.total_amount,e.spent_at,
                 u.name AS recorded_by
          FROM expenses e JOIN users u ON u.id=e.created_by
          WHERE date(e.spent_at) BETWEEN date(?) AND date(?)
          ORDER BY e.spent_at DESC,e.id DESC
        ''', [start, end]);
  final periodIncome = db.select('''
    SELECT d.period,COALESCE(SUM(a.amount),0) AS total
    FROM payment_allocations a
    JOIN dues d ON d.id=a.due_id
    WHERE d.period BETWEEN ? AND ?
    GROUP BY d.period ORDER BY d.period
  ''', [start.substring(0, 7), end.substring(0, 7)]);

  return _json({
    'from': start,
    'to': end,
    'cashReceived': cash,
    'duesIncomeByPaymentDate': incomeRows
        .map((row) => {'period': row['period'], 'amount': row['total']})
        .toList(),
    'duesIncomeByPeriod': periodIncome
        .map((row) => {'period': row['period'], 'amount': row['total']})
        .toList(),
    'expenses': expense,
    'expenseTransactions': expenseRows
        .map((row) => {
              'id': row['id'],
              'description': row['description'],
              'category': row['category'],
              'amount': row['total_amount'],
              'spentAt': row['spent_at'],
              'recordedBy': row['recorded_by'],
            })
        .toList(),
    'funds': funds
        .map((row) => {
              'id': row['id'],
              'name': row['name'],
              'balance': row['balance'],
              'openingBalance': row['opening_balance'],
              'income': row['income'],
              'expense': row['expense'],
            })
        .toList(),
  });
}

Future<Response> _users(Request request) async {
  final user = await _authenticate(request);
  if (user == null) return _unauthorized();
  if (user['role'] != 'super_admin') {
    return _json({'error': 'Hanya Super Admin yang dapat mengelola pengguna'},
        status: 403);
  }
  final rows = db.select('''
    SELECT u.id,u.name,u.email,u.role,u.member_id,m.number AS member_number
    FROM users u LEFT JOIN members m ON m.id=u.member_id ORDER BY u.id
  ''');
  return _json(rows
      .map((row) => {
            'id': row['id'],
            'name': row['name'],
            'email': row['email'],
            'role': row['role'],
            'memberId': row['member_id'],
            'memberNumber': row['member_number'],
          })
      .toList());
}

Future<Response> _createUser(Request request) async {
  final auth = await _authenticate(request);
  if (auth == null) return _unauthorized();
  if (auth['role'] != 'super_admin') {
    return _json({'error': 'Hanya Super Admin yang dapat mengelola pengguna'},
        status: 403);
  }
  final body = await _readBody(request);
  final name = (body['name'] as String? ?? '').trim();
  final email = (body['email'] as String? ?? '').trim().toLowerCase();
  final role = body['role'] as String? ?? 'user';
  final password = body['password'] as String? ?? '';
  final memberId = body['memberId'] as int?;
  if (name.isEmpty ||
      email.isEmpty ||
      password.length < 8 ||
      !['super_admin', 'admin', 'user'].contains(role)) {
    return _json({'error': 'Data pengguna tidak valid'}, status: 400);
  }
  if (role == 'user' && memberId == null) {
    return _json({'error': 'Akun User harus ditautkan ke data anggota'},
        status: 400);
  }
  if (memberId != null &&
      db.select('SELECT id FROM members WHERE id=?', [memberId]).isEmpty) {
    return _json({'error': 'Anggota tidak ditemukan'}, status: 404);
  }
  if (db.select(
      'SELECT id FROM users WHERE lower(email)=?', [email]).isNotEmpty) {
    return _json({'error': 'Email sudah digunakan'}, status: 409);
  }
  if (memberId != null &&
      db.select(
          'SELECT id FROM users WHERE member_id=?', [memberId]).isNotEmpty) {
    return _json({'error': 'Anggota sudah terhubung ke akun pengguna lain'},
        status: 409);
  }
  db.execute(
    'INSERT INTO users(name,email,password_hash,role,member_id) VALUES (?,?,?,?,?)',
    [name, email, _hash(password), role, memberId],
  );
  return _json({
    'id': db.lastInsertRowId,
    'name': name,
    'email': email,
    'role': role,
    'memberId': memberId,
  }, status: 201);
}

String _rupiah(int amount) {
  final digits = amount.toString();
  final result = StringBuffer('Rp');
  for (var index = 0; index < digits.length; index++) {
    if (index > 0 && (digits.length - index) % 3 == 0) result.write('.');
    result.write(digits[index]);
  }
  return result.toString();
}
