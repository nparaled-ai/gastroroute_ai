import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../providers/moderation_service.dart';

/// Cuentas bloqueadas. Al bloquear, sus rutas dejan de ser públicas y desaparecen de «Rutas publicadas»,
/// así que aquí es donde se ven y se desbloquean.
class ModerationBlockedUsersScreen extends StatefulWidget {
  const ModerationBlockedUsersScreen({super.key});

  @override
  State<ModerationBlockedUsersScreen> createState() => _ModerationBlockedUsersScreenState();
}

class _ModerationBlockedUsersScreenState extends State<ModerationBlockedUsersScreen> {
  List<Map<String, dynamic>>? _users;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await ModerationService.blockedUsers();
    if (!mounted) return;
    setState(() {
      _users = r;
      _loading = false;
    });
  }

  Future<void> _unblock(Map<String, dynamic> u) async {
    final nick = '${u['nickname'] ?? '#${u['id']}'}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('moderation.unblock_title'.tr(namedArgs: {'nick': nick})),
        content: Text('moderation.unblock_body'.tr(),
            style: const TextStyle(color: AppColors.greyText, height: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('moderation.unblock'.tr())),
        ],
      ),
    );
    if (ok != true) return;
    final err = await ModerationService.unblockUser(u['id'] as int);
    if (!mounted) return;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err), backgroundColor: AppColors.error));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('moderation.unblocked_ok'.tr())));
    _load();
  }

  String _date(String? iso) {
    final d = DateTime.tryParse(iso ?? '')?.toLocal();
    return d == null ? '' : DateFormat.yMMMd(context.locale.toString()).add_Hm().format(d);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        title: Text('moderation.blocked_accounts'.tr(),
            style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w800)),
        iconTheme: const IconThemeData(color: AppColors.white),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.orange))
          : _users == null
              ? Center(
                  child: Text('common.connection_error'.tr(), style: const TextStyle(color: AppColors.greyText)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _users!.isEmpty
                      ? ListView(children: [
                          const SizedBox(height: 120),
                          Center(
                            child: Text('moderation.blocked_empty'.tr(),
                                style: const TextStyle(color: AppColors.greyText)),
                          ),
                        ])
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: _users!.length,
                          itemBuilder: (_, i) {
                            final u = _users![i];
                            final by = u['blocked_by'];
                            return Card(
                              color: AppColors.card,
                              margin: const EdgeInsets.only(bottom: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('@${u['nickname'] ?? u['id']}',
                                      style: const TextStyle(
                                          color: AppColors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                                  const SizedBox(height: 6),
                                  Text('${u['reason'] ?? ''}',
                                      style: const TextStyle(color: AppColors.greyText, height: 1.3)),
                                  const SizedBox(height: 6),
                                  Text(
                                    by == null
                                        ? _date(u['blocked_at'] as String?)
                                        : '${_date(u['blocked_at'] as String?)} · ${'moderation.blocked_by'.tr(namedArgs: {'nick': '$by'})}',
                                    style: const TextStyle(color: AppColors.greyText, fontSize: 12),
                                  ),
                                  const SizedBox(height: 8),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: OutlinedButton.icon(
                                      onPressed: () => _unblock(u),
                                      icon: const Icon(Icons.lock_open),
                                      label: Text('moderation.unblock'.tr()),
                                    ),
                                  ),
                                ]),
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}
