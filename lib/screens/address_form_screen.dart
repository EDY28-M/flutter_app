import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/app_theme.dart';
import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import '../services/address_service.dart';
import '../services/geo_service.dart';
import 'location_picker_screen.dart';
import 'package:maplibre/maplibre.dart';
import '../widgets/fastgo_ui.dart';

/// New / edit delivery address. The street, reference and who receives
/// come first; the zone is pre-filled for Tingo María and folds away.
class AddressFormScreen extends StatefulWidget {
  final Map<String, dynamic>? address;

  const AddressFormScreen({super.key, this.address});

  @override
  State<AddressFormScreen> createState() => _AddressFormScreenState();
}

class _AddressFormScreenState extends State<AddressFormScreen> {
  static const _quickLabels = ['Casa', 'Trabajo'];

  final _formKey = GlobalKey<FormState>();
  final _labelCtrl = TextEditingController();
  final _contactNameCtrl = TextEditingController();
  final _contactPhoneCtrl = TextEditingController();
  final _regionCtrl = TextEditingController();
  final _provinceCtrl = TextEditingController();
  final _districtCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _addressLine1Ctrl = TextEditingController();
  final _addressLine2Ctrl = TextEditingController();
  final _referenceCtrl = TextEditingController();
  bool _isDefault = false;
  bool _saving = false;
  bool _editZone = false;
  Geographic? _location;
  bool get _isEdit => widget.address != null;

  @override
  void initState() {
    super.initState();
    final a = widget.address;
    _location = GeoService.point(a);
    if (a != null) {
      _labelCtrl.text = a['label'] as String? ?? '';
      _contactNameCtrl.text = a['contact_name'] as String? ?? '';
      _contactPhoneCtrl.text = a['contact_phone'] as String? ?? '';
      _regionCtrl.text = a['region'] as String? ?? '';
      _provinceCtrl.text = a['province'] as String? ?? '';
      _districtCtrl.text = a['district'] as String? ?? '';
      _cityCtrl.text = a['city'] as String? ?? '';
      _addressLine1Ctrl.text = a['address_line1'] as String? ?? '';
      _addressLine2Ctrl.text = a['address_line2'] as String? ?? '';
      _referenceCtrl.text = a['reference'] as String? ?? '';
      _isDefault = a['is_default'] == true;
      _editZone = [
        _regionCtrl,
        _provinceCtrl,
        _districtCtrl,
        _cityCtrl,
      ].any((c) => c.text.trim().isEmpty);
    } else {
      _regionCtrl.text = 'Huánuco';
      _provinceCtrl.text = 'Leoncio Prado';
      _districtCtrl.text = 'Rupa-Rupa';
      _cityCtrl.text = 'Tingo María';
    }
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _contactNameCtrl.dispose();
    _contactPhoneCtrl.dispose();
    _regionCtrl.dispose();
    _provinceCtrl.dispose();
    _districtCtrl.dispose();
    _cityCtrl.dispose();
    _addressLine1Ctrl.dispose();
    _addressLine2Ctrl.dispose();
    _referenceCtrl.dispose();
    super.dispose();
  }

  String? _optional(TextEditingController c) {
    final text = c.text.trim();
    return text.isEmpty ? null : text;
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) {
      // A required zone field may be folded away: open it so the error shows.
      if ([
        _regionCtrl,
        _provinceCtrl,
        _districtCtrl,
        _cityCtrl,
      ].any((c) => c.text.trim().isEmpty)) {
        setState(() => _editZone = true);
      }
      return;
    }

    if (_location == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selecciona la ubicación exacta en el mapa'),
        ),
      );
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    try {
      final original = widget.address;
      final dto = {
        'label': _optional(_labelCtrl),
        'contact_name': _optional(_contactNameCtrl),
        'contact_phone': _optional(_contactPhoneCtrl),
        'country_code': 'PE',
        'region': _regionCtrl.text.trim(),
        'province': _provinceCtrl.text.trim(),
        'district': _districtCtrl.text.trim(),
        'city': _cityCtrl.text.trim(),
        'address_line1': _addressLine1Ctrl.text.trim(),
        'address_line2': _optional(_addressLine2Ctrl),
        'reference': _optional(_referenceCtrl),
        'latitude': _location!.lat,
        'longitude': _location!.lon,
        'is_default': _isDefault,
      };

      if (_isEdit) {
        await AddressService.update(original!['id'] as String, dto);
      } else {
        await AddressService.create(dto);
      }

      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _isEdit ? 'Dirección actualizada' : 'Dirección guardada',
          ),
        ),
      );
      navigator.pop(true);
    } catch (e) {
      final reason = e.toString().replaceFirst('Exception: ', '').trim();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            reason.isEmpty || reason.length > 140
                ? 'No pudimos guardarla. Intenta de nuevo.'
                : reason,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final padding = FastGoUi.pagePadding(context);
    final zone = [
      _districtCtrl.text,
      _cityCtrl.text,
      _provinceCtrl.text,
      _regionCtrl.text,
    ].map((v) => v.trim()).where((v) => v.isNotEmpty).join(', ');

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        bottom: false,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: EdgeInsets.fromLTRB(padding.left, 4, padding.right, 28),
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: FastGoBackButton(),
              ),
              FastGoPageTitle(
                _isEdit ? 'Editar dirección' : 'Nueva dirección',
                size: 30,
              ),
              const SizedBox(height: 8),
              Text(
                'Indica el punto exacto y los datos para que encontremos tu puerta.',
                style: FastGoType.text(14, color: colors.textSecondary),
              ),
              const SizedBox(height: 22),
              const _FieldLabel('Nombre'),
              const SizedBox(height: 8),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _labelCtrl,
                builder: (context, value, _) {
                  final selectedLabel = value.text.trim();
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final quick in _quickLabels)
                        _QuickLabel(
                          label: quick,
                          selected: selectedLabel == quick,
                          onTap: () => _labelCtrl.text = quick,
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              _Input(
                controller: _labelCtrl,
                hint: 'O escribe otro: Casa de mamá, Oficina…',
                capitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 22),
              const _FieldLabel('Dirección'),
              const SizedBox(height: 8),
              _Input(
                controller: _addressLine1Ctrl,
                hint: 'Jr., Av. o calle y número',
                capitalization: TextCapitalization.sentences,
                required: true,
              ),
              const SizedBox(height: 10),
              _Input(
                controller: _addressLine2Ctrl,
                hint: 'Piso, dpto. o interior (opcional)',
                capitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 10),
              _Input(
                controller: _referenceCtrl,
                hint: 'Referencia: frente al parque… (opcional)',
                capitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 22),
              OutlinedButton.icon(
                icon: const Icon(LucideIcons.mapPin),
                label: Text(
                  _location == null
                      ? 'Elegir ubicación en el mapa'
                      : 'Revisar ubicación en el mapa',
                ),
                onPressed: _saving
                    ? null
                    : () async {
                        final point = await Navigator.push<Geographic>(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                LocationPickerScreen(initial: _location),
                          ),
                        );
                        if (mounted && point != null) {
                          setState(() => _location = point);
                        }
                      },
              ),
              if (_location != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Ubicación seleccionada. Comprueba el punto antes de guardar.',
                    style: FastGoType.text(12, color: colors.textSecondary),
                  ),
                ),
              const SizedBox(height: 22),
              const _FieldLabel('Quién recibe'),
              const SizedBox(height: 8),
              _Input(
                controller: _contactNameCtrl,
                hint: 'Nombre (opcional)',
                capitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 10),
              _Input(
                controller: _contactPhoneCtrl,
                hint: 'Celular (opcional)',
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  const Expanded(child: _FieldLabel('Zona')),
                  if (!_editZone)
                    TextButton(
                      onPressed: () => setState(() => _editZone = true),
                      style: TextButton.styleFrom(
                        foregroundColor: colors.accentText,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        textStyle: FastGoType.text(14, weight: FontWeight.w700),
                      ),
                      child: const Text('Cambiar'),
                    ),
                ],
              ),
              AnimatedCrossFade(
                duration: const Duration(milliseconds: 220),
                crossFadeState: _editZone
                    ? CrossFadeState.showSecond
                    : CrossFadeState.showFirst,
                firstChild: Text(
                  zone,
                  style: FastGoType.text(
                    15,
                    color: FastGoColors.of(context).textSecondary,
                  ),
                ),
                secondChild: Column(
                  children: [
                    const SizedBox(height: 8),
                    _Input(
                      controller: _districtCtrl,
                      hint: 'Distrito',
                      required: true,
                    ),
                    const SizedBox(height: 10),
                    _Input(
                      controller: _cityCtrl,
                      hint: 'Ciudad',
                      required: true,
                    ),
                    const SizedBox(height: 10),
                    _Input(
                      controller: _provinceCtrl,
                      hint: 'Provincia',
                      required: true,
                    ),
                    const SizedBox(height: 10),
                    _Input(
                      controller: _regionCtrl,
                      hint: 'Región',
                      required: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              FastGoPressable(
                semanticLabel: 'Usar como dirección predeterminada',
                onTap: () => setState(() => _isDefault = !_isDefault),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: FastGoColors.of(context).lineStrong,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Usar como predeterminada',
                          style: FastGoType.text(
                            15,
                            weight: FontWeight.w500,
                            color: colors.text,
                          ),
                        ),
                      ),
                      Switch(
                        value: _isDefault,
                        onChanged: (v) => setState(() => _isDefault = v),
                        activeThumbColor: Colors.white,
                        activeTrackColor: colors.accent,
                        inactiveThumbColor: FastGoColors.of(
                          context,
                        ).textSecondary,
                        inactiveTrackColor: FastGoColors.of(context).surface,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: FastGoBottomBar(
        child: FastGoPrimaryButton(
          label: _isEdit ? 'Guardar cambios' : 'Guardar dirección',
          loading: _saving,
          onPressed: _save,
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;

  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: FastGoType.text(
        14,
        weight: FontWeight.w600,
        color: FastGoColors.of(context).textSecondary,
      ),
    );
  }
}

class _QuickLabel extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _QuickLabel({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Semantics(
      selected: selected,
      child: FastGoPressable(
        onTap: onTap,
        semanticLabel: label,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? colors.accentText.withValues(alpha: .1)
                : FastGoColors.of(context).surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? colors.accentText
                  : FastGoColors.of(context).lineStrong,
              width: 1.5,
            ),
          ),
          child: Text(
            label,
            style: FastGoType.text(
              14,
              weight: FontWeight.w600,
              color: selected ? colors.accentText : colors.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _Input extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final bool required;
  final TextInputType keyboardType;
  final TextCapitalization capitalization;

  const _Input({
    required this.controller,
    required this.hint,
    this.required = false,
    this.keyboardType = TextInputType.text,
    this.capitalization = TextCapitalization.none,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: color, width: width),
        );
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textCapitalization: capitalization,
      style: FastGoType.text(15, color: colors.text),
      cursorColor: colors.accentText,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: FastGoType.text(
          15,
          color: FastGoColors.of(context).textSecondary,
        ),
        errorStyle: FastGoType.text(12, color: colors.cancelled),
        filled: true,
        fillColor: FastGoColors.of(context).surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: border(FastGoColors.of(context).lineStrong),
        enabledBorder: border(FastGoColors.of(context).lineStrong),
        focusedBorder: border(colors.accentText.withValues(alpha: .7), 1.5),
        errorBorder: border(colors.cancelled),
        focusedErrorBorder: border(colors.cancelled, 1.5),
      ),
      validator: required
          ? (v) => v == null || v.trim().isEmpty ? 'Completa este dato' : null
          : null,
    );
  }
}
