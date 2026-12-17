import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// Icono de cada categoría de gasto.
IconData expenseCategoryIcon(String category) => switch (category) {
      'fuel' => Icons.local_gas_station,
      'food' => Icons.restaurant,
      'lodging' => Icons.hotel,
      'toll' => Icons.toll,
      _ => Icons.receipt_long,
    };

/// «Tu saldo: Te deben 15,00 EUR»: el recuadro que abre la pantalla de gastos y la pestaña de la ruta.
/// [saldo] en céntimos (> 0 = te deben) y [amount] ya formateado con la moneda del grupo.
class ExpenseBalanceCard extends StatelessWidget {
  final int saldo;
  final String amount;
  const ExpenseBalanceCard({super.key, required this.saldo, required this.amount});

  @override
  Widget build(BuildContext context) {
    final color = saldo == 0 ? AppColors.grey : (saldo > 0 ? AppColors.cyan : AppColors.orange);
    final label = saldo == 0 ? 'expenses.all_settled'.tr() : (saldo > 0 ? 'expenses.owed_to_you'.tr() : 'expenses.you_owe'.tr());
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14), border: Border.all(color: color.withValues(alpha: 0.4))),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('expenses.my_balance'.tr(), style: const TextStyle(color: AppColors.grey, fontSize: 12)),
          Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 16)),
        ]),
        Text(saldo == 0 ? '' : amount, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 22)),
      ]),
    );
  }
}
