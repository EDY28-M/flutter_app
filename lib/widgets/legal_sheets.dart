import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';

/// Shared Terms, Privacy Policy, and Support modal sheets used across login,
/// customer account, and rider profile screens.
class LegalSheets {
  LegalSheets._();

  static const String supportEmail = String.fromEnvironment(
    'SUPPORT_EMAIL',
    defaultValue: 'junior.matias@unas.edu.pe',
  );

  static Future<void> showTerms(BuildContext context) {
    return _showSheet(
      context,
      title: 'Términos y Condiciones',
      body:
          'FastGo conecta a usuarios en Tingo María con comercios locales y repartidores independientes para entregas de productos físicos.\n\n'
          '• Pedidos y pagos: los precios y costos de envío se muestran antes de confirmar el pedido. El pago se realiza al recibir el pedido según los métodos disponibles.\n\n'
          '• Soporte y cancelaciones: si necesitas ayuda con un pedido o cancelación, contáctanos por correo desde Ayuda y soporte.\n\n'
          '• Uso adecuado: debes proporcionar direcciones reales y datos de contacto válidos para coordinar la entrega.',
    );
  }

  static Future<void> showPrivacy(BuildContext context) {
    return _showSheet(
      context,
      title: 'Política de Privacidad',
      body:
          'En FastGo protegemos tus datos personales y los usamos únicamente para operar el servicio de entregas:\n\n'
          '• Datos recopilados: nombre, correo o teléfono para autenticar tu cuenta, direcciones de entrega, ubicación precisa cuando autorizas el permiso para seleccionar tu dirección o compartir tu ruta si eres repartidor, e historial de pedidos.\n\n'
          '• Sin rastreo publicitario: FastGo no vende ni comparte tus datos con redes de publicidad o rastreo entre aplicaciones.\n\n'
          '• Eliminación de cuenta: puedes eliminar tu cuenta de forma permanente en cualquier momento desde Cuenta > Eliminar cuenta o escribiendo a $supportEmail.',
    );
  }

  static Future<void> showSupport(BuildContext context) {
    return _showSheet(
      context,
      title: 'Ayuda y soporte',
      body:
          '¿Tienes problemas con un pedido, tu cuenta o la aplicación?\n\n'
          'Escríbenos directamente a nuestro correo de soporte:\n'
          '$supportEmail',
      actionLabel: 'Escribir a soporte',
      onAction: () async {
        final messenger = ScaffoldMessenger.maybeOf(context);
        final uri = Uri(
          scheme: 'mailto',
          path: supportEmail,
          query: 'subject=Soporte FastGo',
        );
        try {
          if (await canLaunchUrl(uri)) {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
            return;
          }
        } catch (_) {}
        messenger?.showSnackBar(
          const SnackBar(
            content: Text(
              'No pudimos abrir una app de correo. Escríbenos a $supportEmail',
            ),
          ),
        );
      },
    );
  }

  static Future<void> _showSheet(
    BuildContext context, {
    required String title,
    required String body,
    String? actionLabel,
    Future<void> Function()? onAction,
  }) {
    final colors = FastGoColors.of(context);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surfaceRaised,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: FastGoType.shopDisplay(22, color: colors.text),
                ),
                const SizedBox(height: 14),
                Text(
                  body,
                  style: FastGoType.text(
                    14,
                    height: 1.5,
                    color: colors.textSecondary,
                  ),
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton(
                      onPressed: onAction,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.accentText,
                        side: BorderSide(color: colors.line),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        actionLabel,
                        style: FastGoType.text(
                          14,
                          weight: FontWeight.w600,
                          color: colors.accentText,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.accent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'Entendido',
                      style: FastGoType.text(
                        15,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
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

/// Shared clickable Terms & Privacy footer used across login screens.
class LegalLinksText extends StatefulWidget {
  final bool compact;
  final Color linkColor;
  final Color textColor;

  const LegalLinksText({
    super.key,
    this.compact = false,
    this.linkColor = const Color(0xFFC23A0B),
    this.textColor = const Color(0xFF655A54),
  });

  @override
  State<LegalLinksText> createState() => _LegalLinksTextState();
}

class _LegalLinksTextState extends State<LegalLinksText> {
  late final TapGestureRecognizer _termsRecognizer = TapGestureRecognizer()
    ..onTap = () => LegalSheets.showTerms(context);
  late final TapGestureRecognizer _privacyRecognizer = TapGestureRecognizer()
    ..onTap = () => LegalSheets.showPrivacy(context);

  @override
  void dispose() {
    _termsRecognizer.dispose();
    _privacyRecognizer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        style: FastGoType.text(12, color: widget.textColor, height: 1.45),
        children: [
          TextSpan(
            text: widget.compact
                ? 'Al continuar, aceptas: '
                : 'Al continuar, aceptas nuestros ',
          ),
          TextSpan(
            text: widget.compact ? 'Términos' : 'Términos y Condiciones',
            style: FastGoType.text(
              12,
              weight: FontWeight.w600,
              color: widget.compact ? widget.textColor : widget.linkColor,
              height: 1.45,
              decoration: TextDecoration.underline,
              decorationColor:
                  (widget.compact ? widget.textColor : widget.linkColor)
                      .withValues(alpha: 0.55),
            ),
            recognizer: _termsRecognizer,
          ),
          TextSpan(text: widget.compact ? ' y ' : ' y nuestra '),
          TextSpan(
            text: widget.compact ? 'Privacidad' : 'Política de Privacidad',
            style: FastGoType.text(
              12,
              weight: FontWeight.w600,
              color: widget.compact ? widget.textColor : widget.linkColor,
              height: 1.45,
              decoration: TextDecoration.underline,
              decorationColor:
                  (widget.compact ? widget.textColor : widget.linkColor)
                      .withValues(alpha: 0.55),
            ),
            recognizer: _privacyRecognizer,
          ),
          const TextSpan(text: '.'),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}
