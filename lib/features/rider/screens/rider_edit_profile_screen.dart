import 'dart:async';
import 'dart:io';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/api/api_client.dart';
import '../../../core/labels.dart';
import '../../../core/storage/auth_storage.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/rider_avatar.dart';
import '../providers/avatar_service.dart';
import '../providers/rider_profile_service.dart';

class RiderEditProfileScreen extends StatefulWidget {
  final Map<String, dynamic> profile;
  const RiderEditProfileScreen({super.key, required this.profile});

  @override
  State<RiderEditProfileScreen> createState() => _RiderEditProfileScreenState();
}

class _RiderEditProfileScreenState extends State<RiderEditProfileScreen> {
  late TextEditingController _firstNameController;
  late TextEditingController _lastNameController;
  late TextEditingController _nicknameController;
  late TextEditingController _bioController;
  late TextEditingController _provinceController;
  String? _experienceLevel;
  String  _language = 'es';
  String? _gender;
  bool _loading = false;
  bool _uploadingAvatar = false;
  String? _error;
  String? _avatarUrl;
  File? _localAvatar;
  int _notificationRadius = 100;
  bool _notifyPublicRoutes = false;

  List<Map<String, dynamic>> _locationSuggestions = [];
  bool _loadingLocation = false;
  bool _locationValidated = false;
  bool _detectingLocation = false;
  final _locationFocusNode = FocusNode();

  final _levels = ['novato', 'intermedio', 'experto'];
  final _languages = [
    {'code': 'es', 'flag': '🇪🇸', 'name': 'Español'},
    {'code': 'en', 'flag': '🇬🇧', 'name': 'English'},
    {'code': 'fr', 'flag': '🇫🇷', 'name': 'Français'},
    {'code': 'de', 'flag': '🇩🇪', 'name': 'Deutsch'},
    {'code': 'it', 'flag': '🇮🇹', 'name': 'Italiano'},
    {'code': 'pt', 'flag': '🇵🇹', 'name': 'Português'},
    {'code': 'ca', 'flag': '🏳️', 'name': 'Català'},
  ];

  @override
  void initState() {
    super.initState();
    _firstNameController = TextEditingController(text: widget.profile['first_name'] ?? '');
    _lastNameController  = TextEditingController(text: widget.profile['last_name'] ?? '');
    _nicknameController  = TextEditingController(text: widget.profile['nickname']);
    _bioController      = TextEditingController(text: widget.profile['bio'] ?? '');
    _provinceController = TextEditingController(text: widget.profile['province'] ?? '');
    _experienceLevel    = widget.profile['experience_level'] ?? 'novato';
    // Sin idioma guardado (cuenta nueva) se parte del de la pantalla, no de «es»: antes, al guardar el perfil sin
    // tocar nada, toda la app pasaba a castellano aunque se estuviera usando en inglés.
    _language           = widget.profile['language'] ?? ApiClient.appLanguage ?? 'es';
    _gender             = widget.profile['gender'];
    _avatarUrl          = widget.profile['avatar_url'];
    _notificationRadius = (widget.profile['notification_radius_km'] as num?)?.toInt() ?? 100;
    // El servidor manda 0/1 (o true/false): `!= false` leía el 0 como «activado» y guardar el perfil encendía los avisos sin pedirlo.
    _notifyPublicRoutes  = widget.profile['notify_public_routes'] == true || widget.profile['notify_public_routes'] == 1;
    // Si ya tiene ubicación guardada se considera validada
    _locationValidated  = (widget.profile['province'] ?? '').isNotEmpty;
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _nicknameController.dispose();
    _bioController.dispose();
    _provinceController.dispose();
    _locationDebounce?.cancel();
    _locationFocusNode.dispose();
    super.dispose();
  }

  Future<void> _detectCurrentLocation() async {
    setState(() => _detectingLocation = true);
    try {
      // Verificar permisos
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          setState(() => _detectingLocation = false);
          return;
        }
      }
      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('common.location_permission_hint'.tr()),
            backgroundColor: AppColors.error,
          ));
        }
        setState(() => _detectingLocation = false);
        return;
      }

      // Obtener posición
      // Con tope de tiempo: sin satélites a la vista se quedaba esperando para siempre.
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 15)),
      );

      // Geocodificación inversa via backend
      final response = await ApiClient.dio.get('/location/search', queryParameters: {
        'q':    '${position.latitude},${position.longitude}',
        'lang': _language,
        'reverse': '1',
      });

      final List data = response.data as List? ?? [];
      if (data.isNotEmpty) {
        setState(() {
          // Solo localidad y provincia: el perfil se ve en público y la calle y el número sobran.
          _provinceController.text = (data[0]['area'] ?? data[0]['description']) as String;
          _locationValidated = true;
          _locationSuggestions = [];
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('common.location_failed'.tr()),
          backgroundColor: AppColors.error,
        ));
      }
    }
    if (mounted) setState(() => _detectingLocation = false);
  }

  /// Un fallo del formulario se ve desde donde esté el motero: el recuadro rojo está al FINAL del formulario, fuera
  /// de la vista (visto el 01-12-2026: pulsar Guardar sin nombre no enseñaba nada). Así que además sale una barra.
  void _fail(String msg) {
    setState(() => _error = msg);
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: AppColors.error));
  }

  /// Número de la última búsqueda: una respuesta vieja que llega tarde no pisa a la nueva.
  int _locationSeq = 0;

  /// Se espera a que pare de escribir: antes salía una búsqueda por letra.
  Timer? _locationDebounce;
  void _onLocationChanged(String q) {
    _locationDebounce?.cancel();
    _locationDebounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) _searchLocation(q);
    });
  }

  Future<void> _searchLocation(String query) async {
    final seq = ++_locationSeq;
    setState(() { _locationValidated = false; _locationSuggestions = []; });
    if (query.length < 3) { setState(() => _loadingLocation = false); return; }
    setState(() => _loadingLocation = true);
    try {
      final response = await ApiClient.dio.get('/location/search', queryParameters: {
        'q':    query,
        'lang': _language,
      });
      if (!mounted || seq != _locationSeq || _locationValidated) return;
      final List data = response.data as List? ?? [];
      if (data.isNotEmpty) {
        setState(() {
          _locationSuggestions = data.map<Map<String, dynamic>>((p) => {
            'description': p['description'] as String,
            'place_id':    p['place_id'] as String,
          }).toList();
        });
      }
    } catch (_) {}
    if (mounted && seq == _locationSeq) setState(() => _loadingLocation = false);
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: source, imageQuality: 80, maxWidth: 800);
    if (picked == null) return;
    final file = File(picked.path);
    setState(() { _uploadingAvatar = true; _localAvatar = file; _error = null; });
    final result = await AvatarService.uploadAvatar(file);
    if (!mounted) return;
    setState(() => _uploadingAvatar = false);
    if (result['error'] != null) {
      setState(() { _localAvatar = null; });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('profile.avatar_upload_error'.tr()), backgroundColor: AppColors.error));
    } else {
      setState(() => _avatarUrl = result['avatar_url']);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('profile.avatar_updated'.tr()),
            backgroundColor: Colors.green, duration: const Duration(seconds: 2)));
    }
  }

  void _showImageSourceDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            left: 24, right: 24, top: 24,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(child: Container(width: 40, height: 4,
                decoration: BoxDecoration(color: AppColors.greyDark, borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(Icons.camera_alt, color: AppColors.orange),
                title: Text('motos.photo_camera'.tr(), style: const TextStyle(color: AppColors.white)),
                onTap: () { Navigator.pop(ctx); _pickImage(ImageSource.camera); },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library, color: AppColors.cyan),
                title: Text('motos.photo_gallery'.tr(), style: const TextStyle(color: AppColors.white)),
                onTap: () { Navigator.pop(ctx); _pickImage(ImageSource.gallery); },
              ),
              if (_avatarUrl != null)
                ListTile(
                  leading: const Icon(Icons.delete_outline, color: AppColors.error),
                  title: Text('motos.photo_remove'.tr(), style: const TextStyle(color: AppColors.error)),
                  onTap: () async {
                    Navigator.pop(ctx);
                    setState(() { _avatarUrl = null; _localAvatar = null; });
                    await AvatarService.deleteAvatar();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (_firstNameController.text.trim().isEmpty) {
      _fail('profile.err_first_name'.tr());
      return;
    }
    if (_lastNameController.text.trim().isEmpty) {
      _fail('profile.err_last_name'.tr());
      return;
    }
    if (_provinceController.text.trim().isEmpty) {
      _fail('profile.err_location'.tr());
      return;
    }
    if (_provinceController.text.trim().isNotEmpty && !_locationValidated) {
      _fail('profile.err_location_pick'.tr());
      return;
    }
    setState(() { _loading = true; _error = null; });
    final result = await RiderProfileService.updateProfile({
      'first_name':       _firstNameController.text.trim(),
      'last_name':        _lastNameController.text.trim(),
      'nickname':         _nicknameController.text.trim(),
      'bio':              _bioController.text.trim(),
      'province':         _provinceController.text.trim(),
      'experience_level': _experienceLevel,
      'language':         _language,
      'gender':           _gender,
      'notification_radius_km': _notificationRadius,
      'notify_public_routes':   _notifyPublicRoutes,
    });
    if (!mounted) return;
    setState(() => _loading = false);
    if (result['error'] != null) {
      _fail(result['error']);
      return;
    }
    await AuthStorage.saveLanguage(_language);
    if (!mounted) return;
    await context.setLocale(Locale(_language));
    if (!mounted) return;
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: AppColors.white),
          onPressed: () => context.pop(),
        ),
        title: Text('profile.edit_title'.tr(),
            style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w700)),
        actions: [
          TextButton(
            onPressed: _loading ? null : _save,
            child: _loading
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(color: AppColors.orange, strokeWidth: 2))
                : Text('common.save'.tr(),
                    style: const TextStyle(color: AppColors.orange, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Avatar
            Center(
              child: GestureDetector(
                onTap: _showImageSourceDialog,
                child: Stack(children: [
                  _uploadingAvatar
                      ? Container(width: 90, height: 90,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.surface,
                              border: Border.all(color: AppColors.orange, width: 2)),
                          child: const Center(child: CircularProgressIndicator(color: AppColors.orange, strokeWidth: 2)))
                      : _localAvatar != null
                          ? Container(width: 90, height: 90,
                              decoration: BoxDecoration(shape: BoxShape.circle,
                                  border: Border.all(color: AppColors.orange, width: 2),
                                  image: DecorationImage(image: FileImage(_localAvatar!), fit: BoxFit.cover)))
                          : RiderAvatar(avatarUrl: _avatarUrl, level: _experienceLevel ?? 'novato', size: 90),
                  Positioned(bottom: 0, right: 0,
                    child: Container(width: 28, height: 28,
                      decoration: const BoxDecoration(color: AppColors.orange, shape: BoxShape.circle),
                      child: const Icon(Icons.camera_alt, color: Colors.white, size: 16))),
                ]),
              ),
            ),

            const SizedBox(height: 32),

            // Email (inmodificable)
            Text('auth.email'.tr(), style: TextStyle(color: AppColors.grey, fontSize: 13)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.greyDark.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.greyDark),
              ),
              child: Row(children: [
                const Icon(Icons.email_outlined, color: AppColors.grey, size: 18),
                const SizedBox(width: 12),
                Text(
                  widget.profile['email'] ?? '',
                  style: const TextStyle(color: AppColors.grey, fontSize: 14),
                ),
                const Spacer(),
                const Icon(Icons.lock_outline, color: AppColors.greyDark, size: 16),
              ]),
            ),

            const SizedBox(height: 20),

            // Nombre
            Row(children: [
              Text('profile.first_name'.tr(), style: TextStyle(color: AppColors.grey, fontSize: 13)),
              const SizedBox(width: 4),
              const Text('*', style: TextStyle(color: AppColors.error, fontSize: 13)),
            ]),
            const SizedBox(height: 8),
            TextFormField(
              controller: _firstNameController,
              style: const TextStyle(color: AppColors.white),
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.person_outlined, color: AppColors.grey),
                hintText: 'profile.first_name_hint'.tr(),
              ),
            ),

            const SizedBox(height: 16),

            // Apellidos
            Row(children: [
              Text('profile.last_name'.tr(), style: TextStyle(color: AppColors.grey, fontSize: 13)),
              const SizedBox(width: 4),
              const Text('*', style: TextStyle(color: AppColors.error, fontSize: 13)),
            ]),
            const SizedBox(height: 8),
            TextFormField(
              controller: _lastNameController,
              style: const TextStyle(color: AppColors.white),
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.person_outlined, color: AppColors.grey),
                hintText: 'profile.last_name_hint'.tr(),
              ),
            ),

            const SizedBox(height: 20),

            // Nickname
            Text('auth.nickname'.tr(), style: TextStyle(color: AppColors.grey, fontSize: 13)),
            const SizedBox(height: 8),
            TextFormField(
              controller: _nicknameController,
              style: const TextStyle(color: AppColors.white),
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.person_outlined, color: AppColors.grey)),
            ),

            const SizedBox(height: 20),

            // Bio
            Text('profile.bio'.tr(), style: TextStyle(color: AppColors.grey, fontSize: 13)),
            const SizedBox(height: 8),
            TextFormField(
              controller: _bioController,
              style: const TextStyle(color: AppColors.white),
              maxLines: 3, maxLength: 500,
              // «Hecho» cierra el teclado: antes la tecla metía saltos de línea y no había forma de cerrarlo.
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                  hintText: 'profile.about_me'.tr(),
                  counterStyle: const TextStyle(color: AppColors.grey)),
            ),

            const SizedBox(height: 20),

            // Ubicación con autocompletado
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text('profile.location'.tr(),
                      style: const TextStyle(color: AppColors.grey, fontSize: 13)),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _detectingLocation ? null : _detectCurrentLocation,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.cyan.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.cyan.withValues(alpha: 0.4)),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      _detectingLocation
                          ? const SizedBox(width: 12, height: 12,
                              child: CircularProgressIndicator(color: AppColors.cyan, strokeWidth: 2))
                          : const Icon(Icons.my_location, color: AppColors.cyan, size: 13),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text('planner.use_my_location'.tr(),
                            style: TextStyle(color: AppColors.cyan, fontSize: 11, fontWeight: FontWeight.w600)),
                      ),
                    ]),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _provinceController,
              focusNode: _locationFocusNode,
              style: const TextStyle(color: AppColors.white),
              onChanged: _onLocationChanged,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.location_on_outlined, color: AppColors.grey),
                suffixIcon: _loadingLocation
                    ? const SizedBox(width: 16, height: 16,
                        child: Padding(padding: EdgeInsets.all(12),
                          child: CircularProgressIndicator(color: AppColors.orange, strokeWidth: 2)))
                    : _provinceController.text.isNotEmpty
                        ? _locationValidated
                            ? const Icon(Icons.check_circle, color: Colors.green, size: 20)
                            : IconButton(
                                icon: const Icon(Icons.clear, color: AppColors.grey, size: 18),
                                onPressed: () => setState(() {
                                  _provinceController.clear();
                                  _locationSuggestions = [];
                                  _locationValidated = false;
                                }))
                        : null,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: _provinceController.text.isNotEmpty && !_locationValidated
                        ? AppColors.error
                        : AppColors.greyDark,
                  ),
                ),
              ),
            ),
            if (_locationSuggestions.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.greyDark)),
                child: Column(
                  children: _locationSuggestions.map((s) => ListTile(
                    dense: true,
                    leading: const Icon(Icons.location_city, color: AppColors.grey, size: 18),
                    title: Text(s['description'],
                        style: const TextStyle(color: AppColors.white, fontSize: 13)),
                    onTap: () {
                      setState(() {
                        _provinceController.text = s['description'];
                        _locationSuggestions = [];
                        _locationValidated = true; // validado por Google
                      });
                      _locationFocusNode.unfocus();
                    },
                  )).toList(),
                ),
              ),

            const SizedBox(height: 20),

            // Género
            Text('profile.i_am'.tr(), style: TextStyle(color: AppColors.grey, fontSize: 13)),
            const SizedBox(height: 8),
            Row(children: [
              _GenderChip(
                label: 'profile.gender_male'.tr(),
                emoji: '🔵',
                icon: Icons.two_wheeler,
                selected: _gender == 'motero',
                color: AppColors.cyan,
                onTap: () => setState(() => _gender = _gender == 'motero' ? null : 'motero'),
              ),
              const SizedBox(width: 12),
              _GenderChip(
                label: 'profile.gender_female'.tr(),
                emoji: '🟠',
                icon: Icons.two_wheeler,
                selected: _gender == 'motera',
                color: AppColors.orange,
                onTap: () => setState(() => _gender = _gender == 'motera' ? null : 'motera'),
              ),
            ]),

            const SizedBox(height: 20),

            // Nivel
            Text('profile.level_label'.tr(), style: TextStyle(color: AppColors.grey, fontSize: 13)),
            const SizedBox(height: 8),
            Row(
              children: _levels.map((level) {
                final isSelected = _experienceLevel == level;
                Color color;
                switch (level) {
                  case 'experto':    color = AppColors.gold; break;
                  case 'intermedio': color = AppColors.cyan; break;
                  default:           color = AppColors.grey;
                }
                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _experienceLevel = level),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                      decoration: BoxDecoration(
                        color: isSelected ? color.withValues(alpha: 0.15) : AppColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: isSelected ? color : AppColors.greyDark, width: isSelected ? 2 : 1),
                      ),
                      // Una sola línea que encoge si no cabe: con letra grande partía «INTERMED / IATE».
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(levelLabel(level),
                            maxLines: 1,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: isSelected ? color : AppColors.grey,
                                fontSize: 13, fontWeight: isSelected ? FontWeight.w700 : FontWeight.normal)),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),

            const SizedBox(height: 24),

            // Idioma
            Text('profile.language'.tr(), style: const TextStyle(color: AppColors.grey, fontSize: 13)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8, runSpacing: 8,
              children: _languages.map((lang) {
                final isSelected = _language == lang['code'];
                return GestureDetector(
                  onTap: () => setState(() => _language = lang['code']!),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected ? AppColors.orange.withValues(alpha: 0.15) : AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: isSelected ? AppColors.orange : AppColors.greyDark, width: isSelected ? 2 : 1),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(lang['flag']!, style: const TextStyle(fontSize: 16)),
                      const SizedBox(width: 6),
                      Text(lang['name']!,
                          style: TextStyle(color: isSelected ? AppColors.orange : AppColors.grey,
                              fontSize: 12, fontWeight: isSelected ? FontWeight.w700 : FontWeight.normal)),
                    ]),
                  ),
                );
              }).toList(),
            ),

            const SizedBox(height: 24),

            // Notificaciones de rutas públicas
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.greyDark),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.public, color: AppColors.orange, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('profile.zone_routes'.tr(),
                          style: TextStyle(color: AppColors.white, fontWeight: FontWeight.w600, fontSize: 14)),
                      Text('profile.zone_routes_desc'.tr(),
                          style: TextStyle(color: AppColors.grey, fontSize: 11, height: 1.4)),
                    ]),
                  ),
                  Switch(
                    value: _notifyPublicRoutes,
                    activeThumbColor: AppColors.orange,
                    onChanged: (v) => setState(() => _notifyPublicRoutes = v),
                  ),
                ]),

                // Slider de radio (solo si está activado)
                if (_notifyPublicRoutes) ...[  
                  const SizedBox(height: 12),
                  const Divider(color: AppColors.greyDark),
                  const SizedBox(height: 8),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text('profile.notify_radius'.tr(),
                        style: TextStyle(color: AppColors.grey, fontSize: 12)),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.orange.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text('$_notificationRadius km',
                          style: const TextStyle(
                              color: AppColors.orange,
                              fontWeight: FontWeight.w700,
                              fontSize: 14)),
                    ),
                  ]),
                  Slider(
                    value: _notificationRadius.toDouble(),
                    min: 25,
                    max: 500,
                    divisions: 19,
                    activeColor: AppColors.orange,
                    inactiveColor: AppColors.greyDark,
                    label: '$_notificationRadius km',
                    onChanged: (v) => setState(() => _notificationRadius = v.toInt()),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: const [
                      Text('25 km', style: TextStyle(color: AppColors.grey, fontSize: 11)),
                      Text('500 km', style: TextStyle(color: AppColors.grey, fontSize: 11)),
                    ]),
                  ),
                ],
              ]),
            ),

            // (El apartado «Privacidad» se quitó el 26-11-2026: no controlaba nada visible en la app. La columna
            // privacy_level sigue en la base de datos para cuando exista «ver el perfil de otro motero».)

            if (_error != null) ...[
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.error.withValues(alpha: 0.3))),
                child: Row(children: [
                  const Icon(Icons.error_outline, color: AppColors.error, size: 18),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 13))),
                ]),
              ),
            ],

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}

class _GenderChip extends StatelessWidget {
  final String label;
  final String emoji;
  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  const _GenderChip({
    required this.label,
    required this.emoji,
    required this.icon,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.15) : AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? color : AppColors.greyDark, width: selected ? 2 : 1),
            boxShadow: selected ? [BoxShadow(color: color.withValues(alpha: 0.2), blurRadius: 8, spreadRadius: 1)] : null,
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: selected ? 0.2 : 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: selected ? color : AppColors.greyDark, size: 24),
            ),
            const SizedBox(height: 8),
            Text(label,
                style: TextStyle(
                    color: selected ? color : AppColors.grey,
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.normal)),
            if (selected) ...[  
              const SizedBox(height: 4),
              Icon(Icons.check_circle, color: color, size: 16),
            ],
          ]),
        ),
      ),
    );
  }
}
