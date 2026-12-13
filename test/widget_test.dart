import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:jadi_rukun/main.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('halaman login tidak menampilkan kredensial bawaan',
      (tester) async {
    await tester.pumpWidget(const JadiRukunApp());
    await tester.pump();
    expect(find.text('Masuk ke dashboard'), findsOneWidget);
    expect(find.textContaining('SuperAdmin123'), findsNothing);
    expect(find.textContaining('superadmin@jadirukun.id'), findsNothing);
  });

  testWidgets('admin dapat membuka form input iuran masuk', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardAppShell(
          api: _FakeApiService(),
          user: const ApiUser(
            id: 2,
            name: 'Admin Demo',
            email: 'admin@example.com',
            role: 'admin',
          ),
          onLogout: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Iuran masuk'));
    await tester.pumpAndSettle();

    expect(find.text('Input iuran masuk'), findsOneWidget);
    expect(find.text('Input pembayaran'), findsOneWidget);
    expect(
      tester
          .widget<ButtonStyleButton>(
            find.ancestor(
              of: find.text('Input pembayaran'),
              matching: find.byWidgetPredicate(
                (widget) => widget is ButtonStyleButton,
              ),
            ),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('menu iuran masuk tidak ditampilkan untuk User', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardAppShell(
          api: _FakeApiService(),
          user: const ApiUser(
            id: 3,
            name: 'User Demo',
            email: 'user@example.com',
            role: 'user',
          ),
          onLogout: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();

    expect(find.text('Iuran masuk'), findsNothing);
  });
}

class _FakeApiService extends ApiService {
  _FakeApiService() : super(null);

  @override
  Future<Map<String, dynamic>> dashboard() async => {
        'activeMembers': 1,
        'inactiveMembers': 0,
        'funds': [
          {'id': 1, 'name': 'Dana Sosial', 'balance': 0},
          {'id': 2, 'name': 'Dana Halal Bihalal', 'balance': 0},
          {'id': 3, 'name': 'Dana Santunan', 'balance': 0},
        ],
        'activities': <Map<String, dynamic>>[],
        'month': '2026-12',
        'cashReceivedThisMonth': 0,
        'expensesThisMonth': 0,
        'duesThisMonth': {'unpaid': 1, 'partial': 0, 'paid': 0},
        'unpaidDues': <Map<String, dynamic>>[],
        'memberLinked': true,
      };

  @override
  Future<List<Map<String, dynamic>>> dues() async => [
        {
          'id': 1,
          'memberId': 1,
          'memberNumber': 'JR-001',
          'memberName': 'Demo Member',
          'period': '2026-12',
          'amount': 25000,
          'paidAmount': 0,
          'remaining': 25000,
          'status': 'unpaid',
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> payments() async => [];

  @override
  Future<List<Map<String, dynamic>>> members() async => [
        {
          'id': 1,
          'number': 'JR-001',
          'name': 'Demo Member',
          'phone': '08123456789',
          'joinedAt': '2026-01-01',
          'isActive': true,
        },
      ];
}
