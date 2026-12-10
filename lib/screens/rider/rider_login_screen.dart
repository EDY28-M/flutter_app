import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lottie/lottie.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/fastgo_colors.dart';
import '../../providers/rider_session_provider.dart';
import '../../widgets/fastgo_ui.dart';
import '../../widgets/rider/rider_widgets.dart';
import '../../widgets/rider/rider_type.dart';

/// Email + password sign-in for the rider console. Accounts are created by
/// FastGo operations in the admin panel, so there is no sign-up here.
class RiderLoginScreen extends StatefulWidget {
  const RiderLoginScreen({super.key});

  @override
  State<RiderLoginScreen> createState() => _RiderLoginScreenState();
}

class _RiderLoginScreenState extends State<RiderLoginScreen> {
  static final RegExp _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');

  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<RiderSessionProvider>().clearError();
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final ok = await context.read<RiderSessionProvider>().signIn(
      _email.text,
      _password.text,
    );
    // AuthWrapper swaps to the rider console as soon as the session exists.
    if (ok && mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: AppTheme.rider(),
    child: Builder(builder: _buildPage),
  );

  Widget _buildPage(BuildContext context) {
    final colors = FastGoColors.of(context);

    final top = MediaQuery.paddingOf(context).top;
    final pad = FastGoUi.pagePadding(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: colors.background,
        body: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Hero(topInset: top, padding: pad),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Padding(
                    padding: pad.add(
                      const EdgeInsets.only(top: 28, bottom: 32),
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Selector<RiderSessionProvider, String?>(
                            selector: (_, s) => s.error,
                            builder: (_, error, _) => error == null
                                ? const SizedBox.shrink()
                                : Padding(
                                    padding: const EdgeInsets.only(bottom: 16),
                                    child: _ErrorBanner(message: error),
                                  ),
                          ),
                          _Field(
                            controller: _email,
                            label: 'Correo',
                            icon: LucideIcons.mail,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.username],
                            onSubmitted: (_) => _passwordFocus.requestFocus(),
                            validator: (v) =>
                                _emailRe.hasMatch((v ?? '').trim())
                                ? null
                                : 'Ingresa un correo válido',
                          ),
                          const SizedBox(height: 14),
                          _Field(
                            controller: _password,
                            focusNode: _passwordFocus,
                            label: 'Contraseña',
                            icon: LucideIcons.lock,
                            obscure: _obscure,
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.password],
                            onSubmitted: (_) => _submit(),
                            validator: (v) => (v ?? '').length < 6
                                ? 'Mínimo 6 caracteres'
                                : null,
                            trailing: IconButton(
                              tooltip: _obscure
                                  ? 'Mostrar contraseña'
                                  : 'Ocultar contraseña',
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                              icon: Icon(
                                _obscure ? LucideIcons.eye : LucideIcons.eyeOff,
                                color: colors.textTertiary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          Selector<RiderSessionProvider, bool>(
                            selector: (_, s) => s.isLoading,
                            builder: (_, loading, _) => RiderButton(
                              label: 'Entrar a mi turno',
                              icon: LucideIcons.arrowRight,
                              loading: loading,
                              onPressed: loading ? null : _submit,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              Icon(
                                LucideIcons.headset,
                                size: 18,
                                color: colors.textTertiary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '¿Sin cuenta o la olvidaste? Pídela a '
                                  'operaciones FastGo.',
                                  style: RiderType.text(
                                    13,
                                    color: colors.textTertiary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A compact brand header with the FastGo mark and gold emphasis.
class _Hero extends StatelessWidget {
  const _Hero({required this.topInset, required this.padding});

  final double topInset;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Container(
      padding: EdgeInsets.fromLTRB(
        padding.left - 6,
        topInset + 4,
        padding.right,
        32,
      ),
      decoration: const BoxDecoration(color: FastGoColors.gradientBottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const FastGoBackButton(floating: true),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 24, 0, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const FastGoLogo(height: 28),
                    const SizedBox(width: 10),
                    Text(
                      'FastGo',
                      style: RiderType.title(23, color: Colors.white),
                    ),
                    const Spacer(),
                    ExcludeSemantics(
                      child: Lottie.asset(
                        'assets/animations/delivery_rider.json',
                        width: 96,
                        height: 64,
                        repeat: false,
                        animate: !AppMotion.reduceMotion(context),
                        fit: BoxFit.contain,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Entra como\n'),
                      TextSpan(
                        text: 'repartidor',
                        style: TextStyle(color: colors.discount),
                      ),
                    ],
                  ),
                  style: RiderType.title(38, color: Colors.white, height: 1.08),
                ),
                const SizedBox(height: 12),
                Text(
                  'Usa la cuenta que te entregó FastGo para recibir pedidos '
                  'y compartir tu ruta.',
                  style: RiderType.text(
                    15,
                    color: const Color(0xD9FFFFFF),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    required this.icon,
    required this.validator,
    this.focusNode,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.onSubmitted,
    this.obscure = false,
    this.trailing,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final FormFieldValidator<String> validator;
  final FocusNode? focusNode;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;
  final bool obscure;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: color, width: width),
        );
    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      validator: validator,
      obscureText: obscure,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      autocorrect: false,
      enableSuggestions: !obscure,
      // Credentials are literal: never let iOS curl quotes or merge dashes.
      smartQuotesType: SmartQuotesType.disabled,
      smartDashesType: SmartDashesType.disabled,
      onFieldSubmitted: onSubmitted,
      style: RiderType.text(16, weight: FontWeight.w500, color: colors.text),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: RiderType.text(15, color: colors.textSecondary),
        prefixIcon: Icon(icon, color: colors.textTertiary),
        suffixIcon: trailing,
        filled: true,
        fillColor: colors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
        enabledBorder: border(colors.line),
        focusedBorder: border(colors.accent, 1.6),
        errorBorder: border(colors.cancelled),
        focusedErrorBorder: border(colors.cancelled, 1.6),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.cancelled.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(color: colors.cancelled.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(LucideIcons.circleAlert, color: colors.cancelled),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: RiderType.text(
                  14,
                  weight: FontWeight.w500,
                  color: colors.cancelled,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
