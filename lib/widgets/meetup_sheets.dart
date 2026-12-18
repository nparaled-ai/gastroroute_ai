import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;

import '../core/theme/app_theme.dart';
import '../features/rider/providers/route_share_service.dart';
import 'place_sheet.dart';

/// Lo que el creador de una ruta con apuntados puede hacer con la quedada (decidido el 18-12-2026):
/// cambiar la salida y avisar al grupo. Las dos hojas devuelven el mensaje del servidor si se hizo algo.

String _two(int n) => n.toString().padLeft(2, '0');

double? _num(dynamic v) => switch (v) {
      num n => n.toDouble(),
      String s => double.tryParse(s),
      _ => null,
    };

/// «Editar la salida»: día, hora, cuántos minutos antes se queda y dónde. Avisa a los apuntados.
Future<String?> showEditMeetupSheet(BuildContext context, Map<String, dynamic> route) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => _EditMeetupSheet(route: route),
  );
}

class _EditMeetupSheet extends StatefulWidget {
  final Map<String, dynamic> route;
  const _EditMeetupSheet({required this.route});

  @override
  State<_EditMeetupSheet> createState() => _EditMeetupSheetState();
}

class _EditMeetupSheetState extends State<_EditMeetupSheet> {
  static const _antelaciones = [0, 10, 15, 20, 30, 45];

  late DateTime _day;
  late TimeOfDay _time;
  late int _before;
  String? _placeName;
  double? _placeLat;
  double? _placeLng;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final r = widget.route;
    final d = DateTime.tryParse('${r['departure_date']}') ?? DateTime.now();
    _day = DateTime(d.year, d.month, d.day);
    final parts = '${r['departure_time'] ?? '09:00'}'.split(':');
    _time = TimeOfDay(
      hour: int.tryParse(parts.first) ?? 9,
      minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
    );
    _before = (r['meeting_minutes_before'] as num?)?.toInt() ?? 15;
    final place = r['meeting_place'];
    _placeName = (place is String && place.trim().isNotEmpty) ? place : null;
    _placeLat = _num(r['meeting_lat']);
    _placeLng = _num(r['meeting_lng']);
  }

  /// La hora a la que hay que estar, con el mismo cálculo que el servidor (sobre el reloj de pared).
  String get _meetingText {
    final salida = DateTime(_day.year, _day.month, _day.day, _time.hour, _time.minute);
    final q = salida.subtract(Duration(minutes: _before));
    return '${_two(q.hour)}:${_two(q.minute)}';
  }

  Future<void> _pickDay() async {
    final p = await showDatePicker(
      context: context,
      initialDate: _day.isBefore(DateTime.now()) ? DateTime.now() : _day,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (p != null) setState(() => _day = DateTime(p.year, p.month, p.day));
  }

  Future<void> _pickTime() async {
    final p = await showTimePicker(context: context, initialTime: _time);
    if (p != null) setState(() => _time = p);
  }

  Future<void> _pickPlace() async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => PlaceSheet(
        title: 'meetup.place'.tr(),
        initial: (_placeLat != null && _placeLng != null)
            ? LatLng(_placeLat!, _placeLng!)
            : null,
      ),
    );
    if (result == null) return;
    setState(() {
      _placeName = '${result['description'] ?? ''}'.trim();
      _placeLat = _num(result['lat']);
      _placeLng = _num(result['lng']);
    });
  }

  Future<void> _save() async {
    setState(() { _saving = true; _error = null; });

    // El instante real lo calcula el móvil: es el único que sabe en qué huso está el motero.
    final utc = DateTime(_day.year, _day.month, _day.day, _time.hour, _time.minute)
        .toUtc()
        .toIso8601String();

    final res = await RouteShareService.updateMeetup(widget.route['id'] as int, {
      'departure_date': '${_day.year}-${_two(_day.month)}-${_two(_day.day)}',
      'departure_time': '${_two(_time.hour)}:${_two(_time.minute)}',
      'departure_at_utc': utc,
      'meeting_minutes_before': _before,
      // Un nombre vacío devuelve la quedada al origen de la ruta.
      'meeting_place': _placeName ?? '',
      'meeting_lat': _placeName == null ? null : _placeLat,
      'meeting_lng': _placeName == null ? null : _placeLng,
    });

    if (!mounted) return;
    if (res['error'] != null) {
      setState(() { _saving = false; _error = '${res['error']}'; });
      return;
    }
    Navigator.pop(context, '${res['message'] ?? ''}');
  }

  Widget _row(IconData icon, String label, String value, VoidCallback onTap) {
    return InkWell(
      onTap: _saving ? null : onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          Icon(icon, color: AppColors.cyan, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(color: AppColors.greyText, fontSize: 12)),
              const SizedBox(height: 2),
              Text(value,
                  style: const TextStyle(
                      color: AppColors.white, fontSize: 15, fontWeight: FontWeight.w600)),
            ]),
          ),
          const Icon(Icons.chevron_right, color: AppColors.grey),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final date = DateFormat.yMMMMEEEEd(context.locale.toString()).format(_day);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('meetup.edit_title'.tr(),
                  style: const TextStyle(
                      color: AppColors.white, fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              _row(Icons.event, 'meetup.day'.tr(), date, _pickDay),
              _row(Icons.schedule, 'meetup.departure_label'.tr(), _time.format(context), _pickTime),
              const SizedBox(height: 6),
              Text('meetup.arrive_before'.tr(),
                  style: const TextStyle(color: AppColors.greyText, fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in _antelaciones)
                  ChoiceChip(
                    label: Text(m == 0
                        ? 'meetup.on_time'.tr()
                        : 'meetup.minutes'.tr(namedArgs: {'n': '$m'})),
                    selected: _before == m,
                    onSelected: _saving ? null : (_) => setState(() => _before = m),
                    selectedColor: AppColors.orange,
                    backgroundColor: AppColors.card,
                    labelStyle: TextStyle(
                        color: _before == m ? Colors.white : AppColors.greyText,
                        fontWeight: FontWeight.w600),
                  ),
              ]),
              const SizedBox(height: 8),
              Text('meetup.meeting_time'.tr(namedArgs: {'time': _meetingText}),
                  style: const TextStyle(
                      color: AppColors.cyan, fontSize: 14, fontWeight: FontWeight.w700)),
              const Divider(color: AppColors.greyDark, height: 28),
              _row(
                Icons.place_outlined,
                'meetup.place'.tr(),
                _placeName ?? 'meetup.place_origin'.tr(),
                _pickPlace,
              ),
              if (_placeName != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _saving ? null : () => setState(() {
                          _placeName = null;
                          _placeLat = null;
                          _placeLng = null;
                        }),
                    child: Text('meetup.reset_place'.tr()),
                  ),
                ),
              const SizedBox(height: 8),
              Text('meetup.will_notify'.tr(),
                  style: const TextStyle(color: AppColors.greyText, fontSize: 12)),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.orange,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 20, height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text('common.save'.tr(),
                          style: const TextStyle(
                              color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// «Avisar al grupo»: tres frases rápidas (se traducen al idioma de cada apuntado) o un texto libre
/// (no se traduce: es de una persona). Las frases piden confirmación: «Cancelada» no se manda por un toque.
Future<String?> showNoticeSheet(BuildContext context,
    {required int routeId, required int count}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => _NoticeSheet(routeId: routeId, count: count),
  );
}

class _NoticeSheet extends StatefulWidget {
  final int routeId;
  final int count;
  const _NoticeSheet({required this.routeId, required this.count});

  @override
  State<_NoticeSheet> createState() => _NoticeSheetState();
}

class _NoticeSheetState extends State<_NoticeSheet> {
  final _controller = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send(String kind, String shown, {String? text}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('meetup.confirm_title'.tr(),
            style: const TextStyle(color: AppColors.white)),
        content: Text(
            'meetup.confirm_body'.tr(namedArgs: {'text': shown, 'count': '${widget.count}'}),
            style: const TextStyle(color: AppColors.greyText)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('common.cancel'.tr())),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('meetup.send'.tr(),
                  style: const TextStyle(color: AppColors.orange))),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() { _sending = true; _error = null; });
    final res = await RouteShareService.sendNotice(widget.routeId, kind, text: text);
    if (!mounted) return;
    if (res['error'] != null) {
      setState(() { _sending = false; _error = '${res['error']}'; });
      return;
    }
    Navigator.pop(context, '${res['message'] ?? ''}');
  }

  @override
  Widget build(BuildContext context) {
    final quick = [
      ('delay', 'meetup.q_delay'.tr(), Icons.timer_outlined),
      ('place', 'meetup.q_place'.tr(), Icons.place_outlined),
      ('cancelled', 'meetup.q_cancelled'.tr(), Icons.block),
    ];

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('meetup.notice_title'.tr(),
                  style: const TextStyle(
                      color: AppColors.white, fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('meetup.notice_to'.tr(namedArgs: {'count': '${widget.count}'}),
                  style: const TextStyle(color: AppColors.greyText, fontSize: 13)),
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final q in quick)
                  ActionChip(
                    avatar: Icon(q.$3, size: 18, color: AppColors.orange),
                    label: Text(q.$2),
                    onPressed: _sending ? null : () => _send(q.$1, q.$2),
                    backgroundColor: AppColors.card,
                    labelStyle: const TextStyle(
                        color: AppColors.white, fontWeight: FontWeight.w600),
                  ),
              ]),
              const SizedBox(height: 16),
              TextField(
                controller: _controller,
                enabled: !_sending,
                maxLength: 200,
                maxLines: 3,
                minLines: 2,
                style: const TextStyle(color: AppColors.white),
                decoration: InputDecoration(
                  hintText: 'meetup.notice_hint'.tr(),
                  hintStyle: const TextStyle(color: AppColors.greyText),
                  helperText: 'meetup.notice_not_translated'.tr(),
                  helperStyle: const TextStyle(color: AppColors.greyText, fontSize: 11),
                  filled: true,
                  fillColor: AppColors.card,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (_error != null) ...[
                const SizedBox(height: 4),
                Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: (_sending || _controller.text.trim().isEmpty)
                      ? null
                      : () => _send('custom', _controller.text.trim(),
                          text: _controller.text.trim()),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.orange,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _sending
                      ? const SizedBox(
                          width: 20, height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text('meetup.send'.tr(),
                          style: const TextStyle(
                              color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
