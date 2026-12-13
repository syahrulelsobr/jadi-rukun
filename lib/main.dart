import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const JadiRukunApp());

const _forest = Color(0xFF74451D);
const _purple = Color(0xFFB88A28);
const _ink = Color(0xFF38271D);
const _muted = Color(0xFF806B58);
const _canvas = Color(0xFFFAF6EC);
const _line = Color(0xFFE9DDC3);
const _apiBaseOverride = String.fromEnvironment('API_BASE_URL');

String get _apiBaseUrl {
  if (_apiBaseOverride.isNotEmpty) return _apiBaseOverride;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:8081';
  }
  return 'http://localhost:8081';
}

class JadiRukunApp extends StatelessWidget {
  const JadiRukunApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Jadi Rukun',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: _canvas,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _forest,
          primary: _forest,
          surface: Colors.white,
        ),
        textTheme: const TextTheme(
          headlineSmall: TextStyle(
            color: _ink,
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
          ),
          titleMedium: TextStyle(
            color: _ink,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _line),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _line),
          ),
        ),
      ),
      home: const AuthGate(),
    );
  }
}

enum AppSection { dashboard, members, dues, expenses, reports, users, settings }

class DashboardAppShell extends StatefulWidget {
  const DashboardAppShell({
    required this.api,
    required this.user,
    required this.onLogout,
    super.key,
  });
  final ApiService api;
  final ApiUser user;
  final Future<void> Function() onLogout;

  @override
  State<DashboardAppShell> createState() => _DashboardAppShellState();
}

class _DashboardAppShellState extends State<DashboardAppShell> {
  AppSection _section = AppSection.dashboard;

  bool get _canManage =>
      widget.user.role == 'super_admin' || widget.user.role == 'admin';

  List<_NavigationItem> get _items => [
        const _NavigationItem(
          AppSection.dashboard,
          'Ringkasan',
          Icons.grid_view_rounded,
        ),
        const _NavigationItem(
          AppSection.members,
          'Anggota',
          Icons.groups_2_outlined,
        ),
        if (_canManage)
          const _NavigationItem(
            AppSection.dues,
            'Iuran masuk',
            Icons.receipt_long_outlined,
          ),
        if (_canManage)
          const _NavigationItem(
            AppSection.expenses,
            'Iuran keluar',
            Icons.payments_outlined,
          ),
        const _NavigationItem(
          AppSection.reports,
          'Laporan',
          Icons.bar_chart_rounded,
        ),
        if (widget.user.role == 'super_admin')
          const _NavigationItem(
            AppSection.users,
            'Pengguna',
            Icons.manage_accounts_outlined,
          ),
        if (widget.user.role == 'super_admin')
          const _NavigationItem(
            AppSection.settings,
            'Pengaturan',
            Icons.settings_outlined,
          ),
      ];

  Widget _page() {
    switch (_section) {
      case AppSection.dashboard:
        return DashboardPage(api: widget.api, user: widget.user);
      case AppSection.members:
        return MembersPage(api: widget.api, canManage: _canManage);
      case AppSection.dues:
        return DuesPage(api: widget.api, canManage: _canManage);
      case AppSection.expenses:
        return ExpensesPage(api: widget.api);
      case AppSection.reports:
        return ReportsPage(api: widget.api);
      case AppSection.users:
        return UsersPage(api: widget.api);
      case AppSection.settings:
        return const ComingSoonPage(
          icon: Icons.settings_outlined,
          title: 'Pengaturan',
          description:
              'Konfigurasi periode iuran, nominal, alokasi pos, dan hak akses sistem.',
        );
      default:
        return const ComingSoonPage(
          icon: Icons.description_outlined,
          title: 'Modul berikutnya',
          description:
              'Fitur transaksi ini sudah dirancang di PRD dan siap diimplementasikan setelah layanan keuangan inti.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 980;
        final sidebar = _Sidebar(
          items: _items,
          selected: _section,
          user: widget.user,
          onSelected: (section) => setState(() => _section = section),
          onLogout: widget.onLogout,
        );
        if (wide) {
          return Scaffold(
            body: Row(
              children: [
                sidebar,
                Expanded(
                  child: Column(
                    children: [
                      _TopHeader(
                        title: _items
                            .firstWhere((item) => item.section == _section)
                            .label,
                        user: widget.user,
                      ),
                      Expanded(child: _page()),
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        return Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.white,
            title: Text(
              _items.firstWhere((item) => item.section == _section).label,
              style: const TextStyle(
                color: _ink,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          drawer: Drawer(child: sidebar),
          body: _page(),
        );
      },
    );
  }
}

class _NavigationItem {
  const _NavigationItem(this.section, this.label, this.icon);
  final AppSection section;
  final String label;
  final IconData icon;
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.items,
    required this.selected,
    required this.user,
    required this.onSelected,
    required this.onLogout,
  });
  final List<_NavigationItem> items;
  final AppSection selected;
  final ApiUser user;
  final ValueChanged<AppSection> onSelected;
  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 230,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: _line)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 18),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                children: [
                  _BrandMark(size: 34),
                  SizedBox(width: 9),
                  Text(
                    'Jadi Rukun',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
                  for (final item in items) ...[
                    _SideItem(
                      item: item,
                      selected: item.section == selected,
                      onTap: () {
                        onSelected(item.section);
                        if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) {
                          Navigator.of(context).pop();
                        }
                      },
                    ),
                    const SizedBox(height: 3),
                  ],
                ],
              ),
            ),
            const Divider(height: 1, color: _line),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFFFF3D1),
                child: Icon(Icons.person_outline, color: _forest),
              ),
              title: Text(
                user.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                user.roleLabel,
                style: const TextStyle(color: _muted, fontSize: 10),
              ),
              trailing: IconButton(
                tooltip: 'Keluar',
                onPressed: onLogout,
                icon: const Icon(Icons.logout, size: 18),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.size});
  final double size;
  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/logo_pjr.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.value,
    required this.change,
    required this.icon,
    required this.positive,
  });
  final String title;
  final String value;
  final String change;
  final IconData icon;
  final bool positive;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
              ),
              Icon(icon, color: _purple, size: 20),
            ],
          ),
          const Spacer(),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _ink,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            change,
            style: TextStyle(
              color: positive ? const Color(0xFF20A66A) : _muted,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _FundChartCard extends StatelessWidget {
  const _FundChartCard({required this.funds});
  final List<Map<String, dynamic>> funds;

  @override
  Widget build(BuildContext context) {
    final max = funds.fold<int>(
      1,
      (value, fund) =>
          (fund['balance'] as int) > value ? fund['balance'] as int : value,
    );
    return Container(
      constraints: const BoxConstraints(minHeight: 300),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Saldo tiga pos dana',
            style: TextStyle(
              color: _ink,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Pembukuan saat ini berdasarkan saldo database',
            style: TextStyle(color: _muted, fontSize: 11),
          ),
          const SizedBox(height: 28),
          for (var index = 0; index < funds.length; index++) ...[
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    funds[index]['name'] as String,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Expanded(
                  flex: 7,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: LinearProgressIndicator(
                      value: (funds[index]['balance'] as int) / max,
                      minHeight: 9,
                      color: index == 0
                          ? _purple
                          : index == 1
                              ? const Color(0xFF344E75)
                              : const Color(0xFF9A5A50),
                      backgroundColor: const Color(0xFFF3ECDD),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 105,
                  child: Text(
                    _rupiah(funds[index]['balance'] as int),
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
          ],
        ],
      ),
    );
  }
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({required this.activities});
  final List<Map<String, dynamic>> activities;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 300),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Aktivitas terbaru',
            style: TextStyle(
              color: _ink,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Perubahan penting yang tercatat sistem',
            style: TextStyle(color: _muted, fontSize: 11),
          ),
          const SizedBox(height: 14),
          for (final activity in activities.take(5)) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFFF3D1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.bolt_outlined,
                    color: _forest,
                    size: 17,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        activity['title'] as String,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        activity['description'] as String? ?? '',
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _SideItem extends StatelessWidget {
  const _SideItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });
  final _NavigationItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFFFF3D1) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              item.icon,
              size: 18,
              color: selected ? _purple : _muted,
            ),
            const SizedBox(width: 10),
            Text(
              item.label,
              style: TextStyle(
                color: selected ? _purple : _ink,
                fontSize: 13,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopHeader extends StatelessWidget {
  const _TopHeader({required this.title, required this.user});
  final String title;
  final ApiUser user;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 66,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      alignment: Alignment.centerLeft,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: _line)),
      ),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              color: _ink,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF3D1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              user.roleLabel,
              style: const TextStyle(
                color: _forest,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          const CircleAvatar(
            radius: 18,
            backgroundColor: Color(0xFFEBD8B0),
            child: Icon(Icons.person_outline, color: _ink),
          ),
        ],
      ),
    );
  }
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({required this.api, required this.user, super.key});
  final ApiService api;
  final ApiUser user;
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  bool _loading = true;
  Map<String, dynamic>? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.api.dashboard();
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 12),
            FilledButton(onPressed: _load, child: const Text('Coba lagi')),
          ],
        ),
      );
    }
    final data = _data!;
    final funds = (data['funds'] as List).cast<Map<String, dynamic>>();
    final activities =
        (data['activities'] as List).cast<Map<String, dynamic>>();
    final unpaidDues =
        (data['unpaidDues'] as List? ?? const []).cast<Map<String, dynamic>>();
    final unpaidTotal = unpaidDues.fold<int>(
      0,
      (sum, due) => sum + (due['remaining'] as int),
    );
    final currentDues =
        (data['duesThisMonth'] as Map?)?.cast<String, dynamic>() ??
            <String, dynamic>{};
    final totalFunds = funds.fold<int>(
      0,
      (sum, fund) => sum + (fund['balance'] as int),
    );

    return RefreshIndicator(
      onRefresh: _load,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1500),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Selamat datang, ${widget.user.name.split(' ').first} 👋',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 4),
                const Text(
                  'Ringkasan aktivitas dan keuangan paguyuban hari ini.',
                  style: TextStyle(color: _muted),
                ),
                const SizedBox(height: 12),
                const SizedBox(height: 20),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cards = [
                      if (widget.user.role == 'user') ...[
                        _MetricCard(
                          title: 'Iuran belum dibayar',
                          value: _rupiah(unpaidTotal),
                          change: '${unpaidDues.length} tagihan menunggu',
                          icon: Icons.receipt_long_outlined,
                          positive: unpaidTotal == 0,
                        ),
                        _MetricCard(
                          title: 'Saldo dana paguyuban',
                          value: _rupiah(totalFunds),
                          change: 'Ringkasan tiga pos',
                          icon: Icons.account_balance_wallet_outlined,
                          positive: true,
                        ),
                      ] else ...[
                        _MetricCard(
                          title: 'Anggota aktif',
                          value: '${data['activeMembers']}',
                          change: '${data['inactiveMembers']} nonaktif',
                          icon: Icons.groups_2_outlined,
                          positive: true,
                        ),
                        _MetricCard(
                          title: 'Iuran masuk bulan ini',
                          value: _rupiah(data['cashReceivedThisMonth'] as int),
                          change: 'Kas diterima',
                          icon: Icons.south_west_rounded,
                          positive: true,
                        ),
                        _MetricCard(
                          title: 'Iuran keluar bulan ini',
                          value: _rupiah(data['expensesThisMonth'] as int),
                          change: 'Pengeluaran tercatat',
                          icon: Icons.north_east_rounded,
                          positive: false,
                        ),
                        _MetricCard(
                          title: 'Belum lunas bulan ini',
                          value: '${currentDues['unpaid'] ?? 0}',
                          change:
                              '${currentDues['partial'] ?? 0} pembayaran sebagian',
                          icon: Icons.pending_actions_outlined,
                          positive: false,
                        ),
                      ],
                    ];
                    final columns = constraints.maxWidth >= 1120
                        ? 4
                        : constraints.maxWidth >= 700
                            ? 2
                            : 1;
                    return GridView.count(
                      crossAxisCount: columns,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: columns == 1 ? 2.8 : 1.75,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      children: cards,
                    );
                  },
                ),
                const SizedBox(height: 14),
                if (widget.user.role == 'user') ...[
                  _PersonalDuesCard(
                    dues: unpaidDues,
                    memberLinked: data['memberLinked'] as bool? ?? false,
                  ),
                  const SizedBox(height: 14),
                ],
                LayoutBuilder(
                  builder: (context, constraints) {
                    final chart = _FundChartCard(funds: funds);
                    if (constraints.maxWidth < 980) {
                      return Column(
                        children: [
                          chart,
                          const SizedBox(height: 14),
                          _ActivityCard(activities: activities),
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: chart),
                        const SizedBox(width: 14),
                        Expanded(
                          flex: 2,
                          child: _ActivityCard(activities: activities),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PersonalDuesCard extends StatelessWidget {
  const _PersonalDuesCard({
    required this.dues,
    required this.memberLinked,
  });
  final List<Map<String, dynamic>> dues;
  final bool memberLinked;

  @override
  Widget build(BuildContext context) {
    final total = dues.fold<int>(
      0,
      (sum, due) => sum + (due['remaining'] as int),
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Iuran saya yang belum dibayar',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                _rupiah(total),
                style: const TextStyle(
                  color: _forest,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!memberLinked)
            const Text(
              'Akun ini belum ditautkan ke data anggota. Hubungi Super Admin.',
              style: TextStyle(color: _muted, fontSize: 12),
            )
          else if (dues.isEmpty)
            const Text(
              'Tidak ada tagihan tertunggak. Terima kasih sudah membayar iuran.',
              style: TextStyle(color: _muted, fontSize: 12),
            )
          else
            for (final due in dues)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: const Icon(
                  Icons.event_note_outlined,
                  color: _purple,
                  size: 20,
                ),
                title: Text(
                  'Periode ${due['period']}',
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: due['paidAmount'] == 0
                    ? const Text('Belum dibayar')
                    : Text(
                        'Sudah dibayar ${_rupiah(due['paidAmount'] as int)}'),
                trailing: Text(
                  _rupiah(due['remaining'] as int),
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class DuesPage extends StatefulWidget {
  const DuesPage({required this.api, required this.canManage, super.key});
  final ApiService api;
  final bool canManage;
  @override
  State<DuesPage> createState() => _DuesPageState();
}

class _DuesPageState extends State<DuesPage> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _dues = [];
  List<Map<String, dynamic>> _payments = [];
  List<Map<String, dynamic>> _members = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final dues = await widget.api.dues();
      final results = widget.canManage
          ? await Future.wait([widget.api.payments(), widget.api.members()])
          : <List<Map<String, dynamic>>>[];
      if (!mounted) return;
      setState(() {
        _dues = dues;
        if (widget.canManage) {
          _payments = results[0];
          _members = results[1];
        }
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _recordPayment() async {
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _PaymentDialog(members: _members),
    );
    if (data == null) return;
    try {
      await widget.api.createPayment(data);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pembayaran berhasil dicatat.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalOutstanding = _dues.fold<int>(
      0,
      (sum, due) => sum + (due['remaining'] as int),
    );
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _PageHeading(
                    title: widget.canManage ? 'Iuran masuk' : 'Iuran saya',
                    subtitle: widget.canManage
                        ? 'Tagihan per anggota dan pencatatan pembayaran masuk.'
                        : 'Status tagihan dan riwayat pembayaran Anda.',
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 128,
                    child: _MetricCard(
                      title: 'Sisa tagihan',
                      value: _rupiah(totalOutstanding),
                      change:
                          '${_dues.where((due) => due['status'] != 'paid').length} tagihan belum lunas',
                      icon: Icons.receipt_long_outlined,
                      positive: totalOutstanding == 0,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (widget.canManage) ...[
                    _DataPanel(
                      title: 'Input iuran masuk',
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _loading
                                  ? 'Memuat daftar anggota...'
                                  : _error != null
                                      ? 'Daftar anggota gagal dimuat. Coba muat ulang halaman.'
                                      : _members.isEmpty
                                          ? 'Tambahkan data anggota terlebih dahulu untuk mencatat pembayaran.'
                                          : 'Catat pembayaran anggota; sistem akan mengalokasikannya ke tagihan tertua.',
                              style: const TextStyle(
                                color: _muted,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          FilledButton.icon(
                            onPressed:
                                _loading || _error != null || _members.isEmpty
                                    ? null
                                    : _recordPayment,
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('Input pembayaran'),
                            style: FilledButton.styleFrom(
                              backgroundColor: _forest,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_loading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (_error != null)
                    _ErrorPanel(message: _error!, onRetry: _load)
                  else ...[
                    _DataPanel(
                      title: 'Tagihan iuran',
                      child: _DuesTable(dues: _dues),
                    ),
                    if (widget.canManage) ...[
                      const SizedBox(height: 16),
                      _DataPanel(
                        title: 'Pembayaran terbaru',
                        child: _PaymentsTable(payments: _payments),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DuesTable extends StatelessWidget {
  const _DuesTable({required this.dues});
  final List<Map<String, dynamic>> dues;
  @override
  Widget build(BuildContext context) {
    if (dues.isEmpty) return const Text('Belum ada tagihan.');
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: const [
          DataColumn(label: Text('PERIODE')),
          DataColumn(label: Text('ANGGOTA')),
          DataColumn(label: Text('TAGIHAN')),
          DataColumn(label: Text('DIBAYAR')),
          DataColumn(label: Text('SISA')),
          DataColumn(label: Text('STATUS')),
        ],
        rows: [
          for (final due in dues)
            DataRow(cells: [
              DataCell(Text(due['period'] as String)),
              DataCell(Text(
                '${due['memberNumber'] ?? ''} ${due['memberName'] ?? ''}'
                    .trim(),
              )),
              DataCell(Text(_rupiah(due['amount'] as int))),
              DataCell(Text(_rupiah(due['paidAmount'] as int))),
              DataCell(Text(_rupiah(due['remaining'] as int))),
              DataCell(_StatusLabel(status: due['status'] as String)),
            ]),
        ],
      ),
    );
  }
}

class _PaymentsTable extends StatelessWidget {
  const _PaymentsTable({required this.payments});
  final List<Map<String, dynamic>> payments;
  @override
  Widget build(BuildContext context) {
    if (payments.isEmpty) return const Text('Belum ada pembayaran masuk.');
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: const [
          DataColumn(label: Text('TANGGAL')),
          DataColumn(label: Text('NO. TRANSAKSI')),
          DataColumn(label: Text('ANGGOTA')),
          DataColumn(label: Text('METODE')),
          DataColumn(label: Text('NOMINAL')),
        ],
        rows: [
          for (final payment in payments)
            DataRow(cells: [
              DataCell(Text(payment['receivedAt'] as String)),
              DataCell(Text(payment['transactionNo'] as String)),
              DataCell(Text(payment['memberName'] as String)),
              DataCell(Text(
                payment['method'] == 'transfer' ? 'Transfer' : 'Tunai',
              )),
              DataCell(Text(_rupiah(payment['amount'] as int))),
            ]),
        ],
      ),
    );
  }
}

class _PaymentDialog extends StatefulWidget {
  const _PaymentDialog({required this.members});
  final List<Map<String, dynamic>> members;
  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  int? _memberId;
  String _method = 'cash';

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Catat pembayaran iuran'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                value: _memberId,
                decoration: const InputDecoration(labelText: 'Anggota'),
                items: [
                  for (final member in widget.members)
                    DropdownMenuItem(
                      value: member['id'] as int,
                      child: Text(
                        '${member['number']} - ${member['name']}',
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _memberId = value),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _amount,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Nominal diterima (Rp)',
                  hintText: 'Contoh: 25000',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _method,
                decoration: const InputDecoration(labelText: 'Metode'),
                items: const [
                  DropdownMenuItem(value: 'cash', child: Text('Tunai')),
                  DropdownMenuItem(value: 'transfer', child: Text('Transfer')),
                ],
                onChanged: (value) => setState(() => _method = value ?? 'cash'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _note,
                decoration:
                    const InputDecoration(labelText: 'Catatan (opsional)'),
              ),
              const SizedBox(height: 10),
              const Text(
                'Pembayaran dialokasikan ke tagihan tertua terlebih dahulu. '
                'Setiap Rp25.000 dibagi Rp10.000, Rp10.000, dan Rp5.000 ke tiga pos dana.',
                style: TextStyle(color: _muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            final amount = int.tryParse(_amount.text.replaceAll('.', ''));
            if (_memberId == null || amount == null || amount <= 0) return;
            Navigator.pop(context, {
              'memberId': _memberId,
              'amount': amount,
              'method': _method,
              'note': _note.text.trim(),
              'receivedAt': DateTime.now().toIso8601String().substring(0, 10),
            });
          },
          style: FilledButton.styleFrom(backgroundColor: _forest),
          child: const Text('Simpan pembayaran'),
        ),
      ],
    );
  }
}

class _StatusLabel extends StatelessWidget {
  const _StatusLabel({required this.status});
  final String status;
  @override
  Widget build(BuildContext context) {
    final label = status == 'paid'
        ? 'Lunas'
        : status == 'partial'
            ? 'Sebagian'
            : 'Belum bayar';
    final color = status == 'paid'
        ? _forest
        : status == 'partial'
            ? const Color(0xFFB8791D)
            : const Color(0xFF9A5A50);
    return Text(
      label,
      style: TextStyle(
        color: color,
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class ExpensesPage extends StatefulWidget {
  const ExpensesPage({required this.api, super.key});
  final ApiService api;
  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _expenses = [];
  List<Map<String, dynamic>> _funds = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final expenses = await widget.api.expenses();
      final dashboard = await widget.api.dashboard();
      if (!mounted) return;
      setState(() {
        _expenses = expenses;
        _funds = (dashboard['funds'] as List).cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _addExpense() async {
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ExpenseDialog(funds: _funds),
    );
    if (data == null) return;
    try {
      await widget.api.createExpense(data);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pengeluaran berhasil dibukukan.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _PageHeading(
                    title: 'Iuran keluar',
                    subtitle:
                        'Catat pengeluaran dan bebankan ke satu atau beberapa pos dana.',
                    action: FilledButton.icon(
                      onPressed: _funds.isEmpty ? null : _addExpense,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Catat pengeluaran'),
                      style: FilledButton.styleFrom(backgroundColor: _forest),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_loading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (_error != null)
                    _ErrorPanel(message: _error!, onRetry: _load)
                  else
                    _DataPanel(
                      title: 'Riwayat pengeluaran',
                      child: _ExpensesTable(expenses: _expenses),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpensesTable extends StatelessWidget {
  const _ExpensesTable({required this.expenses});
  final List<Map<String, dynamic>> expenses;
  @override
  Widget build(BuildContext context) {
    if (expenses.isEmpty) return const Text('Belum ada pengeluaran tercatat.');
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: const [
          DataColumn(label: Text('TANGGAL')),
          DataColumn(label: Text('KATEGORI')),
          DataColumn(label: Text('URAIAN')),
          DataColumn(label: Text('SUMBER DANA')),
          DataColumn(label: Text('NOMINAL')),
        ],
        rows: [
          for (final expense in expenses)
            DataRow(cells: [
              DataCell(Text(expense['spentAt'] as String)),
              DataCell(Text(expense['category'] as String)),
              DataCell(Text(expense['description'] as String)),
              DataCell(Text(
                (expense['allocations'] as List)
                    .map((item) => (item as Map)['fund'] as String)
                    .join(', '),
              )),
              DataCell(Text(_rupiah(expense['totalAmount'] as int))),
            ]),
        ],
      ),
    );
  }
}

class _ExpenseDialog extends StatefulWidget {
  const _ExpenseDialog({required this.funds});
  final List<Map<String, dynamic>> funds;
  @override
  State<_ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends State<_ExpenseDialog> {
  final _description = TextEditingController();
  final _category = TextEditingController();
  final _note = TextEditingController();
  late final List<TextEditingController> _amounts =
      List.generate(widget.funds.length, (_) => TextEditingController());
  String? _error;

  @override
  void dispose() {
    _description.dispose();
    _category.dispose();
    _note.dispose();
    for (final amount in _amounts) {
      amount.dispose();
    }
    super.dispose();
  }

  int _amountAt(int index) =>
      int.tryParse(_amounts[index].text.replaceAll('.', '')) ?? 0;

  @override
  Widget build(BuildContext context) {
    final total = List<int>.generate(widget.funds.length, _amountAt)
        .fold<int>(0, (sum, value) => sum + value);
    return AlertDialog(
      title: const Text('Catat pengeluaran'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _description,
                decoration: const InputDecoration(labelText: 'Uraian'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _category,
                decoration: const InputDecoration(labelText: 'Kategori'),
              ),
              const SizedBox(height: 12),
              for (var index = 0; index < widget.funds.length; index++) ...[
                TextField(
                  controller: _amounts[index],
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() => _error = null),
                  decoration: InputDecoration(
                    labelText:
                        '${widget.funds[index]['name']} (saldo ${_rupiah(widget.funds[index]['balance'] as int)})',
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _note,
                decoration: const InputDecoration(labelText: 'Catatan'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Total pengeluaran: ${_rupiah(total)}',
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Setiap pos harus memiliki saldo cukup. Jika satu pos tidak cukup, transaksi ditolak seluruhnya.',
                style: TextStyle(color: _muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            final allocations = <Map<String, int>>[];
            for (var index = 0; index < widget.funds.length; index++) {
              final amount = _amountAt(index);
              if (amount > 0) {
                allocations.add({
                  'fundId': widget.funds[index]['id'] as int,
                  'amount': amount,
                });
              }
            }
            if (_description.text.trim().isEmpty ||
                _category.text.trim().isEmpty ||
                allocations.isEmpty) {
              setState(() => _error =
                  'Uraian, kategori, dan minimal satu alokasi wajib diisi.');
              return;
            }
            Navigator.pop(context, {
              'description': _description.text.trim(),
              'category': _category.text.trim(),
              'totalAmount': total,
              'spentAt': DateTime.now().toIso8601String().substring(0, 10),
              'note': _note.text.trim(),
              'allocations': allocations,
            });
          },
          style: FilledButton.styleFrom(backgroundColor: _forest),
          child: const Text('Simpan pengeluaran'),
        ),
      ],
    );
  }
}

class ReportsPage extends StatefulWidget {
  const ReportsPage({required this.api, super.key});
  final ApiService api;
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  late DateTime _from;
  late DateTime _to;
  Map<String, dynamic>? _report;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _to = DateTime.now();
    _from = DateTime(_to.year, _to.month);
    _load();
  }

  String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final report = await widget.api.reports(_date(_from), _date(_to));
      if (!mounted) return;
      setState(() {
        _report = report;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _pickDate({required bool start}) async {
    final date = await showDatePicker(
      context: context,
      initialDate: start ? _from : _to,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (date == null) return;
    setState(() {
      if (start) {
        _from = date;
      } else {
        _to = date;
      }
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final funds =
        (report?['funds'] as List? ?? const []).cast<Map<String, dynamic>>();
    final incomeByPeriod = (report?['duesIncomeByPeriod'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    final expenses = (report?['expenseTransactions'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _PageHeading(
                    title: 'Laporan keuangan',
                    subtitle:
                        'Kas masuk mengikuti tanggal penerimaan; pendapatan iuran mengikuti periode tagihan.',
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _pickDate(start: true),
                        icon: const Icon(Icons.calendar_today, size: 16),
                        label: Text('Dari ${_date(_from)}'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _pickDate(start: false),
                        icon: const Icon(Icons.event, size: 16),
                        label: Text('Sampai ${_date(_to)}'),
                      ),
                      FilledButton(
                        onPressed: _load,
                        style: FilledButton.styleFrom(backgroundColor: _forest),
                        child: const Text('Tampilkan'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_loading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (_error != null)
                    _ErrorPanel(message: _error!, onRetry: _load)
                  else ...[
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth > 700 ? 3 : 1;
                        return GridView.count(
                          crossAxisCount: columns,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: columns == 1 ? 3 : 1.8,
                          children: [
                            _MetricCard(
                              title: 'Kas masuk',
                              value: _rupiah(report!['cashReceived'] as int),
                              change: 'Berdasarkan tanggal diterima',
                              icon: Icons.south_west_rounded,
                              positive: true,
                            ),
                            _MetricCard(
                              title: 'Pendapatan iuran',
                              value: _rupiah(incomeByPeriod.fold<int>(
                                0,
                                (sum, item) => sum + (item['amount'] as int),
                              )),
                              change: 'Berdasarkan periode tagihan',
                              icon: Icons.receipt_long_outlined,
                              positive: true,
                            ),
                            _MetricCard(
                              title: 'Pengeluaran',
                              value: _rupiah(report['expenses'] as int),
                              change: 'Berdasarkan tanggal transaksi',
                              icon: Icons.north_east_rounded,
                              positive: false,
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    _DataPanel(
                      title: 'Saldo dan mutasi per pos',
                      child: _FundReportTable(funds: funds),
                    ),
                    const SizedBox(height: 16),
                    _DataPanel(
                      title: 'Pendapatan berdasarkan periode iuran',
                      child: _PeriodIncomeTable(income: incomeByPeriod),
                    ),
                    const SizedBox(height: 16),
                    _DataPanel(
                      title: 'Rincian pengeluaran',
                      child: _ExpenseReportTable(expenses: expenses),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PageHeading extends StatelessWidget {
  const _PageHeading({
    required this.title,
    required this.subtitle,
    this.action,
  });
  final String title;
  final String subtitle;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 14,
      runSpacing: 12,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                color: _ink,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
          ],
        ),
        if (action != null) action!,
      ],
    );
  }
}

class _DataPanel extends StatelessWidget {
  const _DataPanel({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: _ink,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) {
    return _DataPanel(
      title: 'Tidak dapat memuat data',
      child: Row(
        children: [
          Expanded(
            child: Text(message, style: const TextStyle(color: Colors.red)),
          ),
          TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ),
    );
  }
}

class _FundReportTable extends StatelessWidget {
  const _FundReportTable({required this.funds});
  final List<Map<String, dynamic>> funds;
  @override
  Widget build(BuildContext context) {
    if (funds.isEmpty) return const Text('Data saldo belum tersedia.');
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: const [
          DataColumn(label: Text('POS DANA')),
          DataColumn(label: Text('SALDO SAAT INI')),
          DataColumn(label: Text('PEMASUKAN PERIODE')),
          DataColumn(label: Text('PENGELUARAN PERIODE')),
        ],
        rows: [
          for (final fund in funds)
            DataRow(cells: [
              DataCell(Text(fund['name'] as String)),
              DataCell(Text(_rupiah(fund['balance'] as int))),
              DataCell(Text(_rupiah(fund['income'] as int))),
              DataCell(Text(_rupiah(fund['expense'] as int))),
            ]),
        ],
      ),
    );
  }
}

class _PeriodIncomeTable extends StatelessWidget {
  const _PeriodIncomeTable({required this.income});
  final List<Map<String, dynamic>> income;
  @override
  Widget build(BuildContext context) {
    if (income.isEmpty) {
      return const Text(
          'Belum ada pembayaran yang dialokasikan pada periode ini.');
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in income)
          Chip(
            label: Text(
              '${item['period']}: ${_rupiah(item['amount'] as int)}',
            ),
          ),
      ],
    );
  }
}

class _ExpenseReportTable extends StatelessWidget {
  const _ExpenseReportTable({required this.expenses});
  final List<Map<String, dynamic>> expenses;
  @override
  Widget build(BuildContext context) {
    if (expenses.isEmpty) {
      return const Text('Tidak ada pengeluaran pada rentang ini.');
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: const [
          DataColumn(label: Text('TANGGAL')),
          DataColumn(label: Text('KATEGORI')),
          DataColumn(label: Text('URAIAN')),
          DataColumn(label: Text('PENCATAT')),
          DataColumn(label: Text('NOMINAL')),
        ],
        rows: [
          for (final expense in expenses)
            DataRow(cells: [
              DataCell(Text(expense['spentAt'] as String)),
              DataCell(Text(expense['category'] as String)),
              DataCell(Text(expense['description'] as String)),
              DataCell(Text(expense['recordedBy'] as String)),
              DataCell(Text(_rupiah(expense['amount'] as int))),
            ]),
        ],
      ),
    );
  }
}

class _AddMemberDialog extends StatefulWidget {
  const _AddMemberDialog();
  @override
  State<_AddMemberDialog> createState() => _AddMemberDialogState();
}

class _AddMemberDialogState extends State<_AddMemberDialog> {
  final _number = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();

  @override
  void dispose() {
    _number.dispose();
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tambah anggota'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _number,
                decoration: const InputDecoration(labelText: 'Nomor anggota'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Nama lengkap'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _phone,
                decoration: const InputDecoration(labelText: 'Nomor HP'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _address,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Alamat'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            if (_number.text.trim().isEmpty || _name.text.trim().isEmpty) {
              return;
            }
            Navigator.pop(context, {
              'number': _number.text.trim(),
              'name': _name.text.trim(),
              'phone': _phone.text.trim(),
              'address': _address.text.trim(),
              'joinedAt': DateTime.now().toIso8601String().substring(0, 10),
            });
          },
          style: FilledButton.styleFrom(backgroundColor: _forest),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

class _InactiveReasonDialog extends StatelessWidget {
  const _InactiveReasonDialog();
  @override
  Widget build(BuildContext context) {
    final reason = TextEditingController();
    return AlertDialog(
      title: const Text('Nonaktifkan anggota'),
      content: TextField(
        controller: reason,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'Alasan nonaktif',
          hintText: 'Wajib diisi',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, reason.text),
          style: FilledButton.styleFrom(backgroundColor: _forest),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

class UsersPage extends StatefulWidget {
  const UsersPage({required this.api, super.key});
  final ApiService api;
  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  bool _loading = true;
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _members = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final users = await widget.api.users();
      final members = await widget.api.members();
      if (!mounted) return;
      setState(() {
        _users = users;
        _members = members;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _addUser() async {
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _AddUserDialog(
        members: _members.where((member) {
          return !_users.any((user) => user['memberId'] == member['id']);
        }).toList(),
      ),
    );
    if (data == null) return;
    try {
      await widget.api.createUser(data);
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pengguna dan hak akses',
                            style: TextStyle(
                              color: _ink,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Kelola Super Admin, Admin, dan User',
                            style: TextStyle(color: _muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _addUser,
                      icon: const Icon(Icons.person_add_alt_1, size: 18),
                      label: const Text('Tambah pengguna'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _forest,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null)
                  _ErrorPanel(message: _error!, onRetry: _load)
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('NAMA')),
                        DataColumn(label: Text('EMAIL')),
                        DataColumn(label: Text('HAK AKSES')),
                      ],
                      rows: [
                        for (final user in _users)
                          DataRow(cells: [
                            DataCell(Text(user['name'] as String)),
                            DataCell(Text(user['email'] as String)),
                            DataCell(
                              _RoleBadge(role: user['role'] as String),
                            ),
                          ]),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ApiUser {
  const ApiUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
  });

  final int id;
  final String name;
  final String email;
  final String role;

  factory ApiUser.fromJson(Map<String, dynamic> json) => ApiUser(
        id: json['id'] as int,
        name: json['name'] as String,
        email: json['email'] as String,
        role: json['role'] as String,
      );

  String get roleLabel {
    if (role == 'super_admin') return 'Super Admin';
    if (role == 'admin') return 'Admin';
    return 'User';
  }
}

class ApiException implements Exception {
  ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

class ApiService {
  ApiService(this.token);
  String? token;

  Map<String, String> get _headers => {
        'content-type': 'application/json',
        if (token != null) 'authorization': 'Bearer $token',
      };

  Future<ApiUser> login(String email, String password) async {
    final response = await http.post(
      Uri.parse('$_apiBaseUrl/api/auth/login'),
      headers: const {'content-type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    final body = _decode(response);
    if (response.statusCode != 200) throw ApiException(body['error'] as String);
    token = body['token'] as String;
    return ApiUser.fromJson(body['user'] as Map<String, dynamic>);
  }

  Future<void> logout() async {
    await http.post(
      Uri.parse('$_apiBaseUrl/api/auth/logout'),
      headers: _headers,
    );
  }

  Future<Map<String, dynamic>> dashboard() async {
    final response = await http.get(Uri.parse('$_apiBaseUrl/api/dashboard'),
        headers: _headers);
    final body = _decode(response);
    if (response.statusCode != 200) throw ApiException(body['error'] as String);
    return body;
  }

  Future<List<Map<String, dynamic>>> members() async {
    final response = await http.get(Uri.parse('$_apiBaseUrl/api/members'),
        headers: _headers);
    final body = _decode(response);
    if (response.statusCode != 200) throw ApiException(body['error'] as String);
    return (body as List).cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> dues() async {
    final response =
        await http.get(Uri.parse('$_apiBaseUrl/api/dues'), headers: _headers);
    final body = _decode(response);
    if (response.statusCode != 200) throw ApiException(body['error'] as String);
    return (body as List).cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> payments() async {
    final response = await http.get(
      Uri.parse('$_apiBaseUrl/api/payments'),
      headers: _headers,
    );
    final body = _decode(response);
    if (response.statusCode != 200) throw ApiException(body['error'] as String);
    return (body as List).cast<Map<String, dynamic>>();
  }

  Future<void> createPayment(Map<String, dynamic> data) async {
    final response = await http.post(
      Uri.parse('$_apiBaseUrl/api/payments'),
      headers: _headers,
      body: jsonEncode(data),
    );
    final body = _decode(response);
    if (response.statusCode != 201) throw ApiException(body['error'] as String);
  }

  Future<List<Map<String, dynamic>>> expenses() async {
    final response = await http.get(
      Uri.parse('$_apiBaseUrl/api/expenses'),
      headers: _headers,
    );
    final body = _decode(response);
    if (response.statusCode != 200) throw ApiException(body['error'] as String);
    return (body as List).cast<Map<String, dynamic>>();
  }

  Future<void> createExpense(Map<String, dynamic> data) async {
    final response = await http.post(
      Uri.parse('$_apiBaseUrl/api/expenses'),
      headers: _headers,
      body: jsonEncode(data),
    );
    final body = _decode(response);
    if (response.statusCode != 201) throw ApiException(body['error'] as String);
  }

  Future<Map<String, dynamic>> reports(String from, String to) async {
    final uri = Uri.parse('$_apiBaseUrl/api/reports').replace(
      queryParameters: {'from': from, 'to': to},
    );
    final response = await http.get(uri, headers: _headers);
    final body = _decode(response);
    if (response.statusCode != 200) throw ApiException(body['error'] as String);
    return body;
  }

  Future<void> createMember(Map<String, dynamic> data) async {
    final response = await http.post(
      Uri.parse('$_apiBaseUrl/api/members'),
      headers: _headers,
      body: jsonEncode(data),
    );
    final body = _decode(response);
    if (response.statusCode != 201) throw ApiException(body['error'] as String);
  }

  Future<void> updateMember(int id, bool isActive, [String? reason]) async {
    final response = await http.patch(
      Uri.parse('$_apiBaseUrl/api/members/$id'),
      headers: _headers,
      body: jsonEncode({'isActive': isActive, 'inactiveReason': reason}),
    );
    final body = _decode(response);
    if (response.statusCode != 200) throw ApiException(body['error'] as String);
  }

  Future<List<Map<String, dynamic>>> users() async {
    final response =
        await http.get(Uri.parse('$_apiBaseUrl/api/users'), headers: _headers);
    final body = _decode(response);
    if (response.statusCode != 200) throw ApiException(body['error'] as String);
    return (body as List).cast<Map<String, dynamic>>();
  }

  Future<void> createUser(Map<String, dynamic> data) async {
    final response = await http.post(
      Uri.parse('$_apiBaseUrl/api/users'),
      headers: _headers,
      body: jsonEncode(data),
    );
    final body = _decode(response);
    if (response.statusCode != 201) throw ApiException(body['error'] as String);
  }

  dynamic _decode(http.Response response) => jsonDecode(response.body);
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final ApiService _api = ApiService(null);
  ApiUser? _user;
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString('jadi_rukun.token');
    final name = preferences.getString('jadi_rukun.user_name');
    final email = preferences.getString('jadi_rukun.user_email');
    final role = preferences.getString('jadi_rukun.user_role');
    if (!mounted) return;
    if (token != null && name != null && email != null && role != null) {
      _api.token = token;
      setState(() {
        _user = ApiUser(id: 0, name: name, email: email, role: role);
        _checking = false;
      });
    } else {
      setState(() => _checking = false);
    }
  }

  Future<void> _login(ApiUser user, String token) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('jadi_rukun.token', token);
    await preferences.setString('jadi_rukun.user_name', user.name);
    await preferences.setString('jadi_rukun.user_email', user.email);
    await preferences.setString('jadi_rukun.user_role', user.role);
    setState(() => _user = user);
  }

  Future<void> _logout() async {
    await _api.logout();
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove('jadi_rukun.token');
    await preferences.remove('jadi_rukun.user_name');
    await preferences.remove('jadi_rukun.user_email');
    await preferences.remove('jadi_rukun.user_role');
    setState(() => _user = null);
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_user == null) {
      return LoginPage(
        api: _api,
        onLogin: _login,
      );
    }
    return DashboardAppShell(
      api: _api,
      user: _user!,
      onLogout: _logout,
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({required this.api, required this.onLogin, super.key});
  final ApiService api;
  final Future<void> Function(ApiUser user, String token) onLogin;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final preferences = await SharedPreferences.getInstance();
      final response = await http.post(
        Uri.parse('$_apiBaseUrl/api/auth/login'),
        headers: const {'content-type': 'application/json'},
        body: jsonEncode({
          'email': _email.text,
          'password': _password.text,
        }),
      );
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 200) {
        throw ApiException(body['error'] as String);
      }
      final token = body['token'] as String;
      final user = ApiUser.fromJson(body['user'] as Map<String, dynamic>);
      widget.api.token = token;
      await preferences.setString('jadi_rukun.token', token);
      await widget.onLogin(user, token);
    } on ApiException catch (error) {
      setState(() => _error = error.message);
    } catch (_) {
      setState(() => _error =
          'Backend tidak dapat dihubungi. Pastikan server API sudah dijalankan.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFF4D6), Color(0xFFFAF6EC)],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: const BorderSide(color: _line),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(30),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _BrandMark(size: 42),
                          SizedBox(width: 12),
                          Text(
                            'Jadi Rukun',
                            style: TextStyle(
                              color: _ink,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),
                      const Text(
                        'Masuk ke dashboard',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _ink,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Kelola anggota dan keuangan paguyuban',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: _muted),
                      ),
                      const SizedBox(height: 24),
                      TextField(
                        controller: _email,
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _password,
                        obscureText: _obscure,
                        decoration: InputDecoration(
                          labelText: 'Kata sandi',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
                            icon: Icon(_obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined),
                          ),
                        ),
                        onSubmitted: (_) => _submit(),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ],
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: _loading ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: _forest,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                        child: _loading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('Masuk'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _rupiah(int value) {
  final digits = value.toString();
  final buffer = StringBuffer('Rp');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

class MembersPage extends StatefulWidget {
  const MembersPage({required this.api, required this.canManage, super.key});
  final ApiService api;
  final bool canManage;
  @override
  State<MembersPage> createState() => _MembersPageState();
}

class _MembersPageState extends State<MembersPage> {
  List<Map<String, dynamic>> _members = [];
  bool _loading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final members = await widget.api.members();
      if (!mounted) return;
      setState(() {
        _members = members;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _addMember() async {
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _AddMemberDialog(),
    );
    if (data == null) return;
    try {
      await widget.api.createMember(data);
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  Future<void> _toggleStatus(Map<String, dynamic> member) async {
    String? reason;
    final isActive = member['isActive'] as bool;
    if (isActive) {
      reason = await showDialog<String>(
        context: context,
        builder: (_) => const _InactiveReasonDialog(),
      );
      if (reason == null || reason.trim().isEmpty) return;
    }
    await widget.api.updateMember(member['id'] as int, !isActive, reason);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _members.where((member) {
      final query = _query.trim().toLowerCase();
      if (query.isEmpty) return true;
      return '${member['number']} ${member['name']} ${member['phone']}'
          .toLowerCase()
          .contains(query);
    }).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _line),
            ),
            child: Column(
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Data anggota',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Kelola peserta aktif dan riwayat kepesertaan',
                          style: TextStyle(color: _muted, fontSize: 12),
                        ),
                      ],
                    ),
                    SizedBox(
                      width: 280,
                      child: TextField(
                        onChanged: (value) => setState(() => _query = value),
                        decoration: const InputDecoration(
                          hintText: 'Cari nama, ID, atau nomor HP',
                          prefixIcon: Icon(Icons.search, size: 20),
                          isDense: true,
                        ),
                      ),
                    ),
                    if (widget.canManage)
                      FilledButton.icon(
                        onPressed: _addMember,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Tambah anggota'),
                        style: FilledButton.styleFrom(
                          backgroundColor: _forest,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(40),
                    child: CircularProgressIndicator(),
                  )
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      headingRowHeight: 44,
                      columnSpacing: 28,
                      columns: const [
                        DataColumn(label: Text('ANGGOTA')),
                        DataColumn(label: Text('NOMOR HP')),
                        DataColumn(label: Text('BERGABUNG')),
                        DataColumn(label: Text('STATUS')),
                        DataColumn(label: Text('AKSI')),
                      ],
                      rows: [
                        for (final member in visible)
                          DataRow(cells: [
                            DataCell(
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    member['name'] as String,
                                    style: const TextStyle(
                                      color: _ink,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    member['number'] as String,
                                    style: const TextStyle(
                                      color: _muted,
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            DataCell(Text(member['phone'] as String? ?? '-')),
                            DataCell(
                                Text(member['joinedAt'] as String? ?? '-')),
                            DataCell(
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: (member['isActive'] as bool)
                                      ? const Color(0xFFFFF3D1)
                                      : const Color(0xFFF9EEEC),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  (member['isActive'] as bool)
                                      ? 'Aktif'
                                      : 'Nonaktif',
                                  style: TextStyle(
                                    color: (member['isActive'] as bool)
                                        ? _forest
                                        : const Color(0xFF9A5A50),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            DataCell(
                              widget.canManage
                                  ? TextButton(
                                      onPressed: () => _toggleStatus(member),
                                      child: Text(
                                        (member['isActive'] as bool)
                                            ? 'Nonaktifkan'
                                            : 'Aktifkan',
                                      ),
                                    )
                                  : const Text('-'),
                            ),
                          ]),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleBadge extends StatelessWidget {
  const _RoleBadge({required this.role});
  final String role;
  @override
  Widget build(BuildContext context) {
    final label = role == 'super_admin'
        ? 'Super Admin'
        : role == 'admin'
            ? 'Admin'
            : 'User';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: role == 'super_admin'
            ? const Color(0xFFFFF1D6)
            : role == 'admin'
                ? const Color(0xFFFFF3D1)
                : const Color(0xFFF1E9DD),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: _ink,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _AddUserDialog extends StatefulWidget {
  const _AddUserDialog({required this.members});
  final List<Map<String, dynamic>> members;
  @override
  State<_AddUserDialog> createState() => _AddUserDialogState();
}

class _AddUserDialogState extends State<_AddUserDialog> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String _role = 'user';
  int? _memberId;
  String? _error;
  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tambah pengguna'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Nama')),
            const SizedBox(height: 12),
            TextField(
                controller: _email,
                decoration: const InputDecoration(labelText: 'Email')),
            const SizedBox(height: 12),
            TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Kata sandi')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _role,
              decoration: const InputDecoration(labelText: 'Hak akses'),
              items: const [
                DropdownMenuItem(
                    value: 'super_admin', child: Text('Super Admin')),
                DropdownMenuItem(value: 'admin', child: Text('Admin')),
                DropdownMenuItem(value: 'user', child: Text('User')),
              ],
              onChanged: (value) => setState(() => _role = value ?? 'user'),
            ),
            if (_role == 'user') ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                value: _memberId,
                decoration: const InputDecoration(labelText: 'Tautkan anggota'),
                items: [
                  for (final member in widget.members)
                    DropdownMenuItem(
                      value: member['id'] as int,
                      child: Text(
                        '${member['number']} - ${member['name']}',
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _memberId = value),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal')),
        FilledButton(
          onPressed: () {
            if (_name.text.trim().isEmpty ||
                _email.text.trim().isEmpty ||
                _password.text.length < 8 ||
                (_role == 'user' && _memberId == null)) {
              setState(() => _error =
                  'Lengkapi semua data. Kata sandi minimal 8 karakter dan User harus ditautkan ke anggota.');
              return;
            }
            Navigator.pop(context, {
              'name': _name.text.trim(),
              'email': _email.text.trim(),
              'password': _password.text,
              'role': _role,
              if (_role == 'user') 'memberId': _memberId,
            });
          },
          style: FilledButton.styleFrom(backgroundColor: _forest),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

class ComingSoonPage extends StatelessWidget {
  const ComingSoonPage({
    required this.icon,
    required this.title,
    required this.description,
    super.key,
  });
  final IconData icon;
  final String title;
  final String description;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 520,
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.all(30),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _line),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: _purple),
            const SizedBox(height: 14),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              description,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted),
            ),
          ],
        ),
      ),
    );
  }
}
