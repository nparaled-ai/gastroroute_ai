import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../widgets/expense_widgets.dart';
import '../providers/expense_service.dart';

/// Gastos del grupo: se abre con el id del grupo o, si solo se sabe la ruta, la busca (y ofrece crearlo).
class ExpensesScreen extends StatefulWidget {
  final int? groupId;
  final int? routeId;
  const ExpensesScreen({super.key, this.groupId, this.routeId});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  Map<String, dynamic>? _g;
  bool _loading = true;
  bool _noGroup = false;
  String? _error;
  String _currency = 'EUR';
  List<String> _currencies = const ['EUR'];
  String _routeTitle = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    var id = widget.groupId;
    if (id == null && widget.routeId != null) {
      final r = await ExpenseService.forRoute(widget.routeId!);
      if (!mounted) return;
      if (r['error'] != null) return setState(() { _loading = false; _error = r['error']; });
      final d = r['data'] as Map<String, dynamic>;
      _currencies = List<String>.from(d['currencies'] ?? ['EUR']);
      _routeTitle = '${d['route_title'] ?? ''}';
      id = d['group_id'] as int?;
      if (id == null) return setState(() { _loading = false; _noGroup = true; });
    }
    final r = await ExpenseService.load(id!);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _noGroup = false;
      if (r['error'] != null) { _error = r['error']; } else { _g = r['data']; }
    });
  }

  /// Todas las acciones devuelven el grupo recalculado (o un error que se enseña).
  Future<bool> _apply(Map<String, dynamic> r) async {
    if (!mounted) return false;
    if (r['error'] != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${r['error']}'), backgroundColor: AppColors.error));
      return false;
    }
    setState(() => _g = r['data']);
    return true;
  }

  Future<void> _create() async {
    final r = await ExpenseService.create(widget.routeId!, currency: _currency);
    if (r['error'] != null) { await _apply(r); return; }
    setState(() { _g = r['data']; _noGroup = false; });
  }

  Map<String, dynamic> get _grp => Map<String, dynamic>.from(_g!['group']);
  String get _cur => '${_grp['currency']}';
  bool get _closed => _grp['closed'] == true;
  List get _members => _g!['members'] as List;
  String _m(int? id) {
    final m = _members.cast<Map>().firstWhere((x) => x['id'] == id, orElse: () => {});
    if (m.isEmpty) return '?';
    if (m['deleted'] == true) return 'expenses.ex_rider'.tr();
    return '${m['name']}';
  }

  /// «2026-12-17» -> «17 dic 2026» (o como se escriba en el idioma de la app).
  String _date(String iso) {
    final d = DateTime.tryParse(iso);
    return d == null ? iso : DateFormat.yMMMd(context.locale.toString()).format(d);
  }

  String _fmt(int c) => Money.format(c, _cur, context.locale.toString());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        title: Text(_g != null ? '${_grp['name']}' : 'expenses.title'.tr(),
            style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w700)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_ios, color: AppColors.white), onPressed: () => context.pop()),
        actions: [
          if (_g != null) ...[
            IconButton(icon: const Icon(Icons.ios_share, color: AppColors.cyan), tooltip: 'expenses.share_summary'.tr(), onPressed: _share),
            IconButton(icon: const Icon(Icons.settings_outlined, color: AppColors.grey), tooltip: 'expenses.settings'.tr(), onPressed: _settings),
          ],
        ],
        bottom: _g == null ? null : TabBar(
          controller: _tabs,
          labelColor: AppColors.orange,
          unselectedLabelColor: AppColors.grey,
          indicatorColor: AppColors.orange,
          tabs: [Tab(text: 'expenses.tab_expenses'.tr()), Tab(text: 'expenses.tab_balances'.tr()), Tab(text: 'expenses.tab_members'.tr())],
        ),
      ),
      // Se reconstruye al cambiar de pestaña: antes se decidía solo al pintar la pantalla y, si se llegaba desde
      // Personas, el botón no volvía a salir al pasar a Gastos.
      floatingActionButton: _g == null || _closed
          ? null
          : AnimatedBuilder(
              animation: _tabs,
              builder: (context, child) => _tabs.index != 0
                  ? const SizedBox.shrink()
                  : FloatingActionButton.extended(
                      backgroundColor: AppColors.orange,
                      onPressed: () => _openForm(),
                      icon: const Icon(Icons.add, color: Colors.white),
                      label: Text('expenses.add'.tr(), style: const TextStyle(color: Colors.white)),
                    ),
            ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator(color: AppColors.orange));
    if (_error != null) {
      return Center(child: TextButton(onPressed: _load, child: Text('${_error!}\n${'expenses.load_failed'.tr()}', textAlign: TextAlign.center)));
    }
    if (_noGroup) return _createCard();
    return AnimatedBuilder(
      animation: _tabs,
      builder: (context, child) => Column(children: [
        _closedBanner(),
        Expanded(child: TabBarView(controller: _tabs, children: [_expensesTab(), _balancesTab(), _membersTab()])),
      ]),
    );
  }

  Widget _closedBanner() => !_closed
      ? const SizedBox.shrink()
      : Container(
          width: double.infinity,
          color: AppColors.grey.withValues(alpha: 0.15),
          padding: const EdgeInsets.all(10),
          child: Text('expenses.closed_banner'.tr(), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.grey, fontSize: 13)),
        );

  Widget _createCard() => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.payments_outlined, color: AppColors.orange, size: 56),
          const SizedBox(height: 16),
          Text('expenses.create_title'.tr(), style: const TextStyle(color: AppColors.white, fontSize: 18, fontWeight: FontWeight.w700), textAlign: TextAlign.center),
          if (_routeTitle.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(_routeTitle, style: const TextStyle(color: AppColors.grey))),
          const SizedBox(height: 12),
          Text('expenses.create_body'.tr(), style: const TextStyle(color: AppColors.grey), textAlign: TextAlign.center),
          const SizedBox(height: 20),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('${'expenses.currency'.tr()}: ', style: const TextStyle(color: AppColors.white)),
            DropdownButton<String>(
              value: _currency,
              dropdownColor: AppColors.surface,
              style: const TextStyle(color: AppColors.white),
              items: [for (final c in _currencies) DropdownMenuItem(value: c, child: Text(c))],
              onChanged: (v) => setState(() => _currency = v ?? 'EUR'),
            ),
          ]),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: _create, child: Text('expenses.create_btn'.tr())),
        ]),
      );

  // ───── Gastos ─────

  Widget _expensesTab() {
    final list = (_g!['expenses'] as List).cast<Map>();
    final me = _g!['me'] as int?;
    final saldo = ((_g!['balances'] as List).cast<Map>().firstWhere((b) => b['member_id'] == me, orElse: () => {})['amount_cents'] ?? 0) as int;
    return ListView(padding: EdgeInsets.fromLTRB(16, 12, 16, 96 + MediaQuery.of(context).padding.bottom), children: [
      ExpenseBalanceCard(saldo: saldo, amount: _fmt(saldo.abs())),
      const SizedBox(height: 8),
      if (list.isEmpty)
        Padding(padding: const EdgeInsets.all(32), child: Text('expenses.empty'.tr(), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.grey))),
      for (final e in list)
        Card(
          color: AppColors.surface,
          child: ListTile(
            onTap: () => _openForm(expense: Map<String, dynamic>.from(e)),
            leading: Icon(expenseCategoryIcon('${e['category']}'), color: AppColors.orange),
            title: Text('${e['concept']}', style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w600)),
            subtitle: Text('${'expenses.paid_line'.tr(namedArgs: {'name': _m(e['paid_by'] as int)})} · ${_date('${e['spent_on']}')}', style: const TextStyle(color: AppColors.grey, fontSize: 12)),
            trailing: Text(_fmt(e['amount_cents'] as int), style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w700)),
          ),
        ),
    ]);
  }

  Future<void> _openForm({Map<String, dynamic>? expense}) async {
    final r = await context.push<Map<String, dynamic>>('/rider/expense-form', extra: {'group': _g, 'expense': expense});
    if (r != null) await _apply({'data': r});
  }

  // ───── Saldos y ajustar cuentas ─────

  Widget _balancesTab() {
    final balances = (_g!['balances'] as List).cast<Map>();
    final transfers = (_g!['transfers'] as List).cast<Map>();
    final settlements = (_g!['settlements'] as List).cast<Map>();
    final me = _g!['me'] as int?;
    return ListView(padding: EdgeInsets.fromLTRB(16, 16, 16, 32 + MediaQuery.of(context).padding.bottom), children: [
      Text('${'expenses.total'.tr()}: ${_fmt(_g!['total_cents'] as int)}', style: const TextStyle(color: AppColors.white, fontSize: 16, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      for (final b in balances)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(_m(b['member_id'] as int) + (b['member_id'] == me ? ' (${'expenses.you'.tr()})' : ''), style: const TextStyle(color: AppColors.white)),
          trailing: Text(
            (b['amount_cents'] as int) == 0 ? _fmt(0) : '${(b['amount_cents'] as int) > 0 ? '+' : '-'}${_fmt((b['amount_cents'] as int).abs())}',
            style: TextStyle(fontWeight: FontWeight.w700, color: (b['amount_cents'] as int) > 0 ? AppColors.cyan : ((b['amount_cents'] as int) < 0 ? AppColors.orange : AppColors.grey)),
          ),
        ),
      const Divider(color: AppColors.greyDark, height: 32),
      Text('expenses.settle_up'.tr(), style: const TextStyle(color: AppColors.white, fontSize: 17, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      if (transfers.isEmpty) Text('expenses.settle_none'.tr(), style: const TextStyle(color: AppColors.grey)),
      for (final t in transfers)
        Card(
          color: AppColors.surface,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('expenses.pays_to'.tr(namedArgs: {'from': _m(t['from'] as int), 'amount': _fmt(t['amount_cents'] as int), 'to': _m(t['to'] as int)}),
                  style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w600, fontSize: 15)),
              if (!_closed)
                Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => _markPaid(t), child: Text('expenses.mark_paid'.tr()))),
            ]),
          ),
        ),
      if (settlements.isNotEmpty) ...[
        const Divider(color: AppColors.greyDark, height: 32),
        Text('expenses.payments'.tr(), style: const TextStyle(color: AppColors.white, fontSize: 17, fontWeight: FontWeight.w800)),
        for (final s in settlements)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text('expenses.payment_line'.tr(namedArgs: {'from': _m(s['from'] as int), 'to': _m(s['to'] as int)}), style: const TextStyle(color: AppColors.white)),
            subtitle: Text(_date('${s['settled_on']}'), style: const TextStyle(color: AppColors.grey, fontSize: 12)),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(_fmt(s['amount_cents'] as int), style: const TextStyle(color: AppColors.white)),
              if (s['can_delete'] == true) IconButton(icon: const Icon(Icons.delete_outline, color: AppColors.grey), onPressed: () => _deleteSettlement(s['id'] as int)),
            ]),
          ),
      ],
    ]);
  }

  Future<void> _markPaid(Map t) async {
    final r = await ExpenseService.settle(_grp['id'] as int, from: t['from'] as int, to: t['to'] as int, amountCents: t['amount_cents'] as int);
    if (await _apply(r) && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('expenses.paid_ok'.tr())));
    }
  }

  Future<bool> _confirm(String text) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text('common.cancel'.tr())),
            TextButton(onPressed: () => Navigator.pop(c, true), child: Text('common.delete'.tr())),
          ],
        ),
      ) ??
      false;

  Future<void> _deleteSettlement(int id) async {
    if (!await _confirm('expenses.delete_payment_confirm'.tr())) return;
    await _apply(await ExpenseService.deleteSettlement(_grp['id'] as int, id));
  }

  // ───── Personas ─────

  Widget _membersTab() {
    return ListView(padding: EdgeInsets.fromLTRB(16, 16, 16, 32 + MediaQuery.of(context).padding.bottom), children: [
      for (final m in _members.cast<Map>())
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(m['is_guest'] == true ? Icons.person_outline : Icons.two_wheeler, color: AppColors.cyan),
          title: Text((m['deleted'] == true ? 'expenses.ex_rider'.tr() : '${m['name']}') + (m['is_me'] == true ? ' (${'expenses.you'.tr()})' : ''), style: const TextStyle(color: AppColors.white)),
          subtitle: m['is_guest'] == true ? Text('expenses.guest_tag'.tr(), style: const TextStyle(color: AppColors.grey, fontSize: 12)) : null,
          trailing: m['is_guest'] == true && m['in_use'] != true && _grp['is_manager'] == true && !_closed
              ? IconButton(icon: const Icon(Icons.person_remove_outlined, color: AppColors.grey), tooltip: 'expenses.remove_guest'.tr(), onPressed: () async => _apply(await ExpenseService.removeMember(_grp['id'] as int, m['id'] as int)))
              : null,
        ),
      const SizedBox(height: 12),
      if (!_closed) OutlinedButton.icon(onPressed: _addGuest, icon: const Icon(Icons.person_add_alt), label: Text('expenses.add_guest'.tr())),
    ]);
  }

  Future<void> _addGuest() async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('expenses.add_guest'.tr()),
        content: TextField(controller: c, maxLength: 60, autofocus: true, decoration: InputDecoration(labelText: 'expenses.guest_name'.tr())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: Text('common.cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: Text('common.save'.tr())),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    await _apply(await ExpenseService.addGuest(_grp['id'] as int, name));
  }

  // ───── Ajustes y resumen ─────

  Future<void> _settings() async {
    final manager = _grp['is_manager'] == true;
    await showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text('${'expenses.currency'.tr()}: $_cur', style: const TextStyle(color: AppColors.white)), leading: const Icon(Icons.euro, color: AppColors.cyan)),
          if (manager) ...[
            ListTile(
              leading: Icon(_closed ? Icons.lock_open : Icons.lock_outline, color: AppColors.orange),
              title: Text(_closed ? 'expenses.reopen_group'.tr() : 'expenses.close_group'.tr(), style: const TextStyle(color: AppColors.white)),
              onTap: () async { Navigator.pop(c); await _apply(await ExpenseService.update(_grp['id'] as int, closed: !_closed)); },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: AppColors.error),
              title: Text('expenses.delete_group'.tr(), style: const TextStyle(color: AppColors.error)),
              onTap: () async {
                Navigator.pop(c);
                if (!await _confirm('expenses.delete_group_confirm'.tr())) return;
                final r = await ExpenseService.delete(_grp['id'] as int);
                if (r['error'] != null) { await _apply(r); return; }
                if (mounted) context.pop();
              },
            ),
          ],
        ]),
      ),
    );
  }

  Future<void> _share() async {
    final b = StringBuffer('${'expenses.summary_title'.tr(namedArgs: {'name': '${_grp['name']}'})}\n');
    b.writeln('${'expenses.total'.tr()}: ${_fmt(_g!['total_cents'] as int)}\n');
    for (final x in (_g!['balances'] as List).cast<Map>()) {
      final v = x['amount_cents'] as int;
      b.writeln('${_m(x['member_id'] as int)}: ${v > 0 ? '+' : (v < 0 ? '-' : '')}${_fmt(v.abs())}');
    }
    final tr = (_g!['transfers'] as List).cast<Map>();
    if (tr.isNotEmpty) {
      b.writeln('\n${'expenses.settle_up'.tr()}:');
      for (final t in tr) {
        b.writeln('expenses.share_line'.tr(namedArgs: {'from': _m(t['from'] as int), 'to': _m(t['to'] as int), 'amount': _fmt(t['amount_cents'] as int)}));
      }
    }
    await SharePlus.instance.share(ShareParams(text: b.toString()));
  }
}
