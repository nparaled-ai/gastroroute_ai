import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/money.dart';
import '../features/rider/providers/expense_service.dart';
import 'expense_widgets.dart';

/// La pestaña «Gastos» de la ruta: crear el grupo, ver tu saldo, los últimos gastos y añadir uno.
/// Lo demás (saldos de todos, ajustar cuentas, personas, ajustes) vive en la pantalla completa.
class RouteExpensesPane extends StatefulWidget {
  final int routeId;

  /// Cuántos gastos hay apuntados (0 si no hay grupo): lo usa la ruta para el número de la pestaña.
  final ValueChanged<int>? onCount;

  /// ¿Hay ya alguien más en la ruta (confirmados)? Si no, para crear el grupo hay que apuntar a mano a quien va.
  final bool hasOthers;
  const RouteExpensesPane({super.key, required this.routeId, this.onCount, this.hasOthers = true});

  @override
  State<RouteExpensesPane> createState() => _RouteExpensesPaneState();
}

class _RouteExpensesPaneState extends State<RouteExpensesPane> {
  static const _shown = 5;
  Map<String, dynamic>? _g;
  bool _loading = true;
  bool _noGroup = false;
  String? _error;
  String _currency = 'EUR';
  List<String> _currencies = const ['EUR'];
  final _names = <String>[];
  final _nameCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    final r = await ExpenseService.forRoute(widget.routeId);
    if (!mounted) return;
    if (r['error'] != null) return setState(() { _loading = false; _error = '${r['error']}'; });
    final d = r['data'] as Map<String, dynamic>;
    _currencies = List<String>.from(d['currencies'] ?? ['EUR']);
    final id = d['group_id'] as int?;
    if (id == null) {
      widget.onCount?.call(0);
      return setState(() { _loading = false; _noGroup = true; _g = null; });
    }
    final g = await ExpenseService.load(id);
    if (!mounted) return;
    if (g['error'] != null) return setState(() { _loading = false; _error = '${g['error']}'; });
    _set(g['data'] as Map<String, dynamic>);
  }

  void _set(Map<String, dynamic> g) {
    widget.onCount?.call((g['expenses'] as List).length);
    setState(() { _g = g; _loading = false; _noGroup = false; });
  }

  void _addName() {
    final n = _nameCtrl.text.trim();
    if (n.isEmpty) return;
    if (!_names.any((x) => x.toLowerCase() == n.toLowerCase())) setState(() => _names.add(n));
    _nameCtrl.clear();
  }

  Future<void> _create() async {
    _addName(); // lo que haya a medio escribir también cuenta
    if (!widget.hasOthers && _names.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('expenses.need_one'.tr()), backgroundColor: AppColors.error));
      return;
    }
    final r = await ExpenseService.create(widget.routeId, currency: _currency, guests: _names);
    if (!mounted) return;
    if (r['error'] != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${r['error']}'), backgroundColor: AppColors.error));
      return;
    }
    _set(r['data'] as Map<String, dynamic>);
  }

  Map<String, dynamic> get _grp => Map<String, dynamic>.from(_g!['group']);
  bool get _closed => _grp['closed'] == true;
  String _fmt(int c) => Money.format(c, '${_grp['currency']}', context.locale.toString());

  String _who(int? id) {
    final m = (_g!['members'] as List).cast<Map>().firstWhere((x) => x['id'] == id, orElse: () => {});
    if (m.isEmpty) return '?';
    return m['deleted'] == true ? 'expenses.ex_rider'.tr() : '${m['name']}';
  }

  String _date(String iso) {
    final d = DateTime.tryParse(iso);
    return d == null ? iso : DateFormat.yMMMd(context.locale.toString()).format(d);
  }

  Future<void> _openForm({Map<String, dynamic>? expense}) async {
    final r = await context.push<Map<String, dynamic>>('/rider/expense-form', extra: {'group': _g, 'expense': expense});
    if (r != null && mounted) _set(r);
  }

  Future<void> _openFull() async {
    await context.push('/rider/expense-groups/${_grp['id']}');
    if (mounted) _load(); // lo que se haya tocado allí (pagos, cerrar, personas, borrar el grupo)
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator(color: AppColors.orange));
    if (_error != null) {
      return Center(child: TextButton(onPressed: _load, child: Text('$_error\n${'expenses.load_failed'.tr()}', textAlign: TextAlign.center)));
    }
    final bottom = MediaQuery.of(context).padding.bottom;
    if (_noGroup) return _createView(bottom);

    final list = (_g!['expenses'] as List).cast<Map>();
    final me = _g!['me'] as int?;
    final saldo = ((_g!['balances'] as List).cast<Map>().firstWhere((b) => b['member_id'] == me, orElse: () => {})['amount_cents'] ?? 0) as int;
    return ListView(padding: EdgeInsets.fromLTRB(20, 16, 20, 32 + bottom), children: [
      if (_closed)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: AppColors.grey.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)),
          child: Text('expenses.closed_banner'.tr(), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.grey, fontSize: 13)),
        ),
      ExpenseBalanceCard(saldo: saldo, amount: _fmt(saldo.abs())),
      const SizedBox(height: 10),
      Text('${'expenses.total'.tr()}: ${_fmt(_g!['total_cents'] as int)}', style: const TextStyle(color: AppColors.grey, fontSize: 13)),
      const SizedBox(height: 12),
      if (!_closed)
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => _openForm(),
            icon: const Icon(Icons.add),
            label: Text('expenses.add'.tr()),
          ),
        ),
      const SizedBox(height: 8),
      if (list.isEmpty)
        Padding(padding: const EdgeInsets.all(24), child: Text('expenses.empty'.tr(), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.grey))),
      for (final e in list.take(_shown))
        Card(
          color: AppColors.surface,
          child: ListTile(
            onTap: () => _openForm(expense: Map<String, dynamic>.from(e)),
            leading: Icon(expenseCategoryIcon('${e['category']}'), color: AppColors.orange),
            title: Text('${e['concept']}', style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w600)),
            subtitle: Text('${'expenses.paid_line'.tr(namedArgs: {'name': _who(e['paid_by'] as int)})} · ${_date('${e['spent_on']}')}', style: const TextStyle(color: AppColors.grey, fontSize: 12)),
            trailing: Text(_fmt(e['amount_cents'] as int), style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w700)),
          ),
        ),
      const SizedBox(height: 8),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _openFull,
          icon: const Icon(Icons.balance, color: AppColors.cyan),
          label: Text('expenses.see_balances'.tr(), style: const TextStyle(color: AppColors.cyan)),
          style: OutlinedButton.styleFrom(side: const BorderSide(color: AppColors.cyan)),
        ),
      ),
    ]);
  }

  Widget _createView(double bottom) => ListView(
        padding: EdgeInsets.fromLTRB(24, 40, 24, 32 + bottom),
        children: [
          const Icon(Icons.payments_outlined, color: AppColors.orange, size: 56),
          const SizedBox(height: 16),
          Text((widget.hasOthers ? 'expenses.create_title' : 'expenses.solo_title').tr(),
              textAlign: TextAlign.center, style: const TextStyle(color: AppColors.white, fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Text((widget.hasOthers ? 'expenses.create_body' : 'expenses.solo_body').tr(),
              textAlign: TextAlign.center, style: const TextStyle(color: AppColors.grey)),
          const SizedBox(height: 20),
          // Gente sin app (o que aún no se ha apuntado): se escribe a mano. Si ya hay confirmados es opcional.
          Row(children: [
            Expanded(
              child: TextField(
                controller: _nameCtrl,
                maxLength: 60,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _addName(),
                decoration: InputDecoration(labelText: 'expenses.guest_name'.tr(), counterText: ''),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _addName,
              tooltip: 'expenses.add_person'.tr(),
              style: IconButton.styleFrom(backgroundColor: AppColors.orange),
              icon: const Icon(Icons.add, color: Colors.white),
            ),
          ]),
          if (_names.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final n in _names)
                InputChip(
                  label: Text(n),
                  onDeleted: () => setState(() => _names.remove(n)),
                ),
            ]),
          ],
          const SizedBox(height: 16),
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
          SizedBox(width: double.infinity, child: ElevatedButton(onPressed: _create, child: Text('expenses.start_btn'.tr()))),
        ],
      );
}
