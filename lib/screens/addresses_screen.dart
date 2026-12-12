import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import '../services/address_service.dart';
import '../widgets/fastgo_ui.dart';
import 'address_form_screen.dart';

/// Saved delivery addresses: pick the default one, edit or delete.
class AddressesScreen extends StatefulWidget {
  const AddressesScreen({super.key});

  @override
  State<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends State<AddressesScreen> {
  List<Map<String, dynamic>> _addresses = [];
  bool _loading = true;
  bool _failed = false;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _addresses.isEmpty;
      _failed = false;
    });
    try {
      final list = await AddressService.getMyAddresses();
      if (!mounted) return;
      setState(() {
        _addresses = list;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  String _reason(Object e, String fallback) {
    final text = e.toString().replaceFirst('Exception: ', '').trim();
    return text.isEmpty || text.length > 120 ? fallback : text;
  }

  Future<void> _setDefault(String id) async {
    if (_busyId != null) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busyId = id);
    try {
      await AddressService.setDefault(id);
      await _load();
      messenger.showSnackBar(
        const SnackBar(content: Text('Listo, es tu dirección predeterminada.')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(_reason(e, 'No pudimos cambiarla. Intenta de nuevo.')),
        ),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _delete(Map<String, dynamic> address) async {
    if (_busyId != null) return;
    final colors = FastGoColors.of(context);
    final id = address['id'] as String;
    final label = address['label'] as String? ?? 'esta dirección';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          '¿Eliminar $label?',
          style: FastGoType.shopDisplay(22, color: colors.text),
        ),
        content: Text(
          'Dejará de aparecer al confirmar tus pedidos.',
          style: FastGoType.text(14, color: colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Volver'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: colors.cancelled),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted || _busyId != null) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busyId = id);
    try {
      await AddressService.delete(id);
      await _load();
      messenger.showSnackBar(
        const SnackBar(content: Text('Dirección eliminada')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(_reason(e, 'No pudimos eliminarla. Intenta de nuevo.')),
        ),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _openForm({Map<String, dynamic>? address}) async {
    if (_busyId != null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AddressFormScreen(address: address)),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final padding = FastGoUi.pagePadding(context);

    Widget content;
    if (_loading) {
      content = const FastGoLoading();
    } else if (_failed && _addresses.isEmpty) {
      content = FastGoEmptyState(
        icon: LucideIcons.circleAlert,
        title: 'No cargaron tus direcciones',
        message: 'Revisa tu conexión e inténtalo otra vez.',
        onRetry: _load,
      );
    } else if (_addresses.isEmpty) {
      content = const FastGoEmptyState(
        icon: Icons.location_off_outlined,
        title: 'Aún no tienes direcciones',
        message: 'Agrega una para recibir tus pedidos donde estés.',
      );
    } else {
      content = RefreshIndicator(
        onRefresh: _load,
        color: colors.accent,
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(padding.left, 4, padding.right, 24),
          itemCount: _addresses.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, i) {
            final address = _addresses[i];
            final id = address['id'] as String?;
            return _AddressCard(
              key: ValueKey(id ?? i),
              address: address,
              busy: _busyId != null,
              onSetDefault: id == null ? null : () => _setDefault(id),
              onEdit: () => _openForm(address: address),
              onDelete: id == null ? null : () => _delete(address),
            );
          },
        ),
      );
    }

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                padding.left - 4,
                4,
                padding.right,
                0,
              ),
              child: const Align(
                alignment: Alignment.centerLeft,
                child: FastGoBackButton(),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(padding.left, 0, padding.right, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FastGoPageTitle('Tus direcciones', size: 28),
                  const SizedBox(height: 6),
                  Text(
                    'Elige dónde quieres recibir tu pedido.',
                    style: FastGoType.text(14, color: colors.textSecondary),
                  ),
                  if (_failed && _addresses.isNotEmpty)
                    TextButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('No se pudo actualizar. Reintentar'),
                    ),
                ],
              ),
            ),
            Expanded(child: content),
          ],
        ),
      ),
      bottomNavigationBar: _loading
          ? null
          : FastGoBottomBar(
              child: FastGoPrimaryButton(
                label: '+ Agregar nueva dirección',
                onPressed: _busyId == null ? () => _openForm() : null,
              ),
            ),
    );
  }
}

class _AddressCard extends StatelessWidget {
  final Map<String, dynamic> address;
  final bool busy;
  final VoidCallback? onSetDefault;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;

  const _AddressCard({
    super.key,
    required this.address,
    required this.busy,
    required this.onSetDefault,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final label = (address['label'] as String?)?.trim();
    final line = [
      address['address_line1'],
      address['address_line2'],
      address['district'],
      address['city'],
    ].whereType<String>().where((v) => v.trim().isNotEmpty).join(', ');
    final reference = (address['reference'] as String?)?.trim();
    final isDefault = address['is_default'] == true;

    Widget action(String text, VoidCallback? onTap, {Color? color}) {
      return TextButton(
        onPressed: busy ? null : onTap,
        style: TextButton.styleFrom(
          foregroundColor: color ?? colors.accentText,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          minimumSize: const Size(44, 44),
          textStyle: FastGoType.text(14, weight: FontWeight.w600),
        ),
        child: Text(text),
      );
    }

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: busy ? .6 : 1,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 12, 6),
        decoration: BoxDecoration(
          color: isDefault
              ? colors.accent.withValues(alpha: .055)
              : colors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDefault
                ? colors.accent.withValues(alpha: .4)
                : colors.line,
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: colors.accent.withValues(alpha: .08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    label?.toLowerCase() == 'casa'
                        ? LucideIcons.house
                        : label?.toLowerCase() == 'trabajo'
                        ? LucideIcons.briefcaseBusiness
                        : LucideIcons.mapPin,
                    color: colors.accentText,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        label == null || label.isEmpty ? 'Dirección' : label,
                        style: FastGoType.text(
                          16,
                          weight: FontWeight.w600,
                          color: colors.text,
                        ),
                      ),
                      if (isDefault)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: colors.accentText.withValues(alpha: .55),
                            ),
                          ),
                          child: Text(
                            'Predeterminada',
                            style: FastGoType.text(
                              11,
                              weight: FontWeight.w600,
                              color: colors.accentText,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Editar dirección',
                  onPressed: busy ? null : onEdit,
                  icon: Icon(LucideIcons.pencil, color: colors.textSecondary),
                ),
              ],
            ),
            if (line.isNotEmpty) ...[
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                  line,
                  style: FastGoType.text(
                    14,
                    height: 1.4,
                    color: FastGoColors.of(context).textSecondary,
                  ),
                ),
              ),
            ],
            if (reference != null && reference.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                'Ref. $reference',
                style: FastGoType.text(
                  13,
                  color: FastGoColors.of(context).textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 4),
            Wrap(
              alignment: WrapAlignment.end,
              children: [
                if (!isDefault) action('Usar por defecto', onSetDefault),
                action('Eliminar', onDelete, color: colors.cancelled),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
