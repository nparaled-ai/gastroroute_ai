import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../providers/expense_service.dart';

/// Añadir o editar un gasto. Al guardar devuelve el grupo recalculado a la pantalla anterior.
class ExpenseFormScreen extends StatefulWidget {
  final Map<String, dynamic> group;
  final Map<String, dynamic>? expense;
  const ExpenseFormScreen({super.key, required this.group, this.expense});

  @override
  State<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends State<ExpenseFormScreen> {
  final _concept = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  int? _paidBy;
  String _category = 'other';
  String _mode = 'equal';
  DateTime _date = DateTime.now();
  bool _saving = false;
  final Set<int> _in = {};
  final Map<int, int> _weight = {};
  final Map<int, TextEditingController> _exact = {};

  List<Map> get _members => (widget.group['members'] as List).cast<Map>();
  String get _cur => '${(widget.group['group'] as Map)['currency']}';
  bool get _editing => widget.expense != null;

  @override
  void initState() {
    super.initState();
    for (final m in _members) {
      _exact[m['id'] as int] = TextEditingController();
      _weight[m['id'] as int] = 1;
    }
    if (widget.expense == null) {
      _paidBy = widget.group['me'] as int?;
      _in.addAll(_members.map((m) => m['id'] as int));
    }
  }

  bool _loadedExpense = false;

  /// Al editar se rellena aquí y no en initState: formatear el importe necesita el idioma (el contexto), que
  /// todavía no se puede leer en initState.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final e = widget.expense;
    if (e == null || _loadedExpense) return;
    _loadedExpense = true;
    String eur(int c) => (c / 100).toStringAsFixed(2).replaceAll('.', context.locale.languageCode == 'en' ? '.' : ',');
    _concept.text = '${e['concept']}';
    _amount.text = eur(e['amount_cents'] as int);
    _note.text = '${e['note'] ?? ''}';
    _paidBy = e['paid_by'] as int;
    _category = '${e['category']}';
    _mode = '${e['split_mode']}';
    _date = DateTime.tryParse('${e['spent_on']}') ?? DateTime.now();
    for (final s in (e['shares'] as List).cast<Map>()) {
      final id = s['member_id'] as int;
      _in.add(id);
      _weight[id] = s['weight'] as int;
      _exact[id]!.text = eur(s['amount_cents'] as int);
    }
  }

  @override
  void dispose() {
    _concept.dispose();
    _amount.dispose();
    _note.dispose();
    for (final c in _exact.values) { c.dispose(); }
    super.dispose();
  }

  String _name(Map m) => m['deleted'] == true ? 'expenses.ex_rider'.tr() : '${m['name']}';

  int get _total => Money.parse(_amount.text) ?? 0;
  int get _exactSum => _in.fold(0, (a, id) => a + (Money.parse(_exact[id]!.text) ?? 0));

  void _err(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t), backgroundColor: AppColors.error));

  Future<void> _save() async {
    final total = Money.parse(_amount.text);
    if (_concept.text.trim().isEmpty) return _err('${'expenses.concept'.tr()}?');
    if (total == null) return _err('expenses.invalid_amount'.tr());
    if (_in.isEmpty) return _err('expenses.pick_people'.tr());
    if (_mode == 'exact' && _exactSum != total) {
      return _err('expenses.remaining'.tr(namedArgs: {'amount': Money.format(total - _exactSum, _cur, context.locale.toString())}));
    }
    setState(() => _saving = true);
    final body = {
      'concept': _concept.text.trim(),
      'amount_cents': total,
      'paid_by': _paidBy,
      'category': _category,
      'spent_on': DateFormat('yyyy-MM-dd').format(_date),
      'note': _note.text.trim().isEmpty ? null : _note.text.trim(),
      'split_mode': _mode,
      'participants': [
        for (final id in _in)
          {
            'member_id': id,
            if (_mode == 'shares') 'weight': _weight[id],
            if (_mode == 'exact') 'amount_cents': Money.parse(_exact[id]!.text) ?? 0,
          }
      ],
    };
    final gid = (widget.group['group'] as Map)['id'] as int;
    final r = await ExpenseService.saveExpense(gid, body, expenseId: widget.expense?['id'] as int?);
    if (!mounted) return;
    setState(() => _saving = false);
    if (r['error'] != null) return _err('${r['error']}');
    context.pop(r['data']);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text('expenses.delete_confirm'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text('common.cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text('common.delete'.tr())),
        ],
      ),
    );
    if (ok != true) return;
    final gid = (widget.group['group'] as Map)['id'] as int;
    final r = await ExpenseService.deleteExpense(gid, widget.expense!['id'] as int);
    if (!mounted) return;
    if (r['error'] != null) return _err('${r['error']}');
    context.pop(r['data']);
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = !_editing || widget.expense!['can_edit'] == true;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: Text(_editing ? 'expenses.edit'.tr() : 'expenses.add'.tr(), style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w700)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_ios, color: AppColors.white), onPressed: () => context.pop()),
        actions: [
          if (_editing && canEdit) IconButton(icon: const Icon(Icons.delete_outline, color: AppColors.grey), onPressed: _delete),
        ],
      ),
      body: AbsorbPointer(
        absorbing: !canEdit,
        child: ListView(padding: EdgeInsets.fromLTRB(16, 16, 16, 40 + MediaQuery.of(context).padding.bottom), children: [
          TextField(controller: _concept, maxLength: 120, decoration: InputDecoration(labelText: 'expenses.concept'.tr())),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: 'expenses.amount'.tr(), suffixText: _cur),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _paidBy,
            dropdownColor: AppColors.surface,
            decoration: InputDecoration(labelText: 'expenses.paid_by'.tr()),
            items: [for (final m in _members) DropdownMenuItem(value: m['id'] as int, child: Text(_name(m)))],
            onChanged: (v) => setState(() => _paidBy = v),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _category,
            dropdownColor: AppColors.surface,
            decoration: InputDecoration(labelText: 'expenses.category'.tr()),
            items: [for (final c in ['fuel', 'food', 'lodging', 'toll', 'other']) DropdownMenuItem(value: c, child: Text('expenses.cat_$c'.tr()))],
            onChanged: (v) => setState(() => _category = v ?? 'other'),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('expenses.date'.tr(), style: const TextStyle(color: AppColors.grey, fontSize: 12)),
            subtitle: Text(DateFormat.yMMMd(context.locale.toString()).format(_date), style: const TextStyle(color: AppColors.white, fontSize: 16)),
            trailing: const Icon(Icons.calendar_today, color: AppColors.cyan),
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 365)));
              if (d != null) setState(() => _date = d);
            },
          ),
          TextField(controller: _note, maxLength: 500, maxLines: 2, decoration: InputDecoration(labelText: 'expenses.note'.tr())),
          const SizedBox(height: 8),
          Text('expenses.split'.tr(), style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'equal', label: Text('expenses.split_equal'.tr(), style: const TextStyle(fontSize: 11))),
              ButtonSegment(value: 'shares', label: Text('expenses.split_shares'.tr(), style: const TextStyle(fontSize: 11))),
              ButtonSegment(value: 'exact', label: Text('expenses.split_exact'.tr(), style: const TextStyle(fontSize: 11))),
            ],
            selected: {_mode},
            onSelectionChanged: (s) => setState(() => _mode = s.first),
          ),
          const SizedBox(height: 12),
          Text('expenses.who_shares'.tr(), style: const TextStyle(color: AppColors.grey, fontSize: 12)),
          for (final m in _members) _personRow(m),
          if (_mode == 'shares') Padding(padding: const EdgeInsets.only(top: 4), child: Text('expenses.parts'.tr(), style: const TextStyle(color: AppColors.grey, fontSize: 12))),
          if (_mode == 'exact' && _total > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _exactSum == _total ? '✓' : 'expenses.remaining'.tr(namedArgs: {'amount': Money.format(_total - _exactSum, _cur, context.locale.toString())}),
                style: TextStyle(color: _exactSum == _total ? AppColors.cyan : AppColors.orange, fontWeight: FontWeight.w700),
              ),
            ),
          const SizedBox(height: 20),
          if (canEdit)
            ElevatedButton(
              onPressed: _saving ? null : _save,
              child: _saving ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text('common.save'.tr()),
            ),
        ]),
      ),
    );
  }

  Widget _personRow(Map m) {
    final id = m['id'] as int;
    final on = _in.contains(id);
    return Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(children: [
      Checkbox(value: on, activeColor: AppColors.orange, onChanged: (v) => setState(() => v == true ? _in.add(id) : _in.remove(id))),
      Expanded(child: Text(_name(m), style: const TextStyle(color: AppColors.white))),
      if (on && _mode == 'shares') ...[
        IconButton(icon: const Icon(Icons.remove_circle_outline, color: AppColors.grey), onPressed: () => setState(() => _weight[id] = (_weight[id]! - 1).clamp(1, 20))),
        Text('${_weight[id]}', style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w700)),
        IconButton(icon: const Icon(Icons.add_circle_outline, color: AppColors.grey), onPressed: () => setState(() => _weight[id] = (_weight[id]! + 1).clamp(1, 20))),
      ],
      if (on && _mode == 'exact')
        SizedBox(
          width: 90,
          child: TextField(
            controller: _exact[id],
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(isDense: true, hintText: '0'),
          ),
        ),
    ]));
  }
}
