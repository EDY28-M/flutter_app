import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import '../providers/auth_provider.dart';
import '../services/auth_service.dart';
import '../widgets/auth_kit.dart';
import '../widgets/legal_sheets.dart';

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  static const _palette = FastGoColors.light;
  static const _peruRed = Color(0xFFD91023);
  static const String _defaultCountryCode = '51';
  static final RegExp _nonDigitsRe = RegExp(r'\D');

  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _phoneFocus = FocusNode();
  final _otpFocus = FocusNode();
  final _firstNameFocus = FocusNode();
  final _lastNameFocus = FocusNode();

  bool _otpSent = false;
  bool _askName = false;
  bool _sendingOtp = false;
  String? _otpError;

  @override
  void initState() {
    super.initState();
    for (final node in [
      _phoneFocus,
      _otpFocus,
      _firstNameFocus,
      _lastNameFocus,
    ]) {
      node.addListener(_onFocusChanged);
    }
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final node in [
      _phoneFocus,
      _otpFocus,
      _firstNameFocus,
      _lastNameFocus,
    ]) {
      node.removeListener(_onFocusChanged);
      node.dispose();
    }
    _phoneController.dispose();
    _otpController.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    super.dispose();
  }

  String _formatPhone(String value) {
    final digits = value.replaceAll(_nonDigitsRe, '');
    if (digits.isEmpty) return '';
    if (digits.length <= 3) return digits;
    if (digits.length <= 6) {
      return '${digits.substring(0, 3)} ${digits.substring(3)}';
    }
    return '${digits.substring(0, 3)} ${digits.substring(3, 6)} ${digits.substring(6)}';
  }

  String _toE164(String value) {
    final digits = value.replaceAll(_nonDigitsRe, '');
    if (digits.length != 9) return '';
    return '+$_defaultCountryCode$digits';
  }

  Future<void> _sendOtp() async {
    final digits = _phoneController.text.replaceAll(_nonDigitsRe, '');
    if (digits.length != 9) {
      setState(
        () => _otpError = 'Ingresa un número de 9 dígitos (ej: 987 654 321)',
      );
      return;
    }
    final phone = _toE164(_phoneController.text);

    setState(() {
      _sendingOtp = true;
      _otpError = null;
    });

    try {
      final res = await AuthService.sendOtp(
        target: phone,
        channel: 'sms',
        purpose: 'login',
      );
      if (mounted) {
        setState(() {
          _otpSent = true;
          _sendingOtp = false;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _otpFocus.requestFocus();
        });
        if (kDebugMode) {
          final data = res['data'] is Map<String, dynamic>
              ? res['data'] as Map<String, dynamic>
              : res;
          final devCode = (data['dev_code'] ?? res['dev_code'])?.toString();
          if (devCode != null && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Código OTP (dev): $devCode'),
                duration: const Duration(seconds: 10),
              ),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _otpError = e.toString().replaceFirst('Exception: ', '');
          _sendingOtp = false;
        });
      }
    }
  }

  Future<void> _verifyAndLogin() async {
    final phone = _toE164(_phoneController.text);
    final code = _otpController.text.trim();

    if (code.length != 6) {
      setState(() => _otpError = 'El código debe tener 6 dígitos');
      return;
    }

    setState(() => _otpError = null);

    final auth = context.read<AuthProvider>();
    final isNewUser = await auth.loginWithOtp(phone, code);
    if (!mounted) return;

    if (isNewUser == null) {
      setState(() => _otpError = auth.error);
    } else if (isNewUser) {
      setState(() => _askName = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _firstNameFocus.requestFocus();
      });
    } else {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  Future<void> _saveName() async {
    final auth = context.read<AuthProvider>();
    if (_sendingOtp || auth.isLoading) return;
    final firstName = _firstNameController.text.trim();
    final lastName = _lastNameController.text.trim();
    if (firstName.isEmpty || lastName.isEmpty) {
      setState(() => _otpError = 'Ingresa tu nombre y apellido');
      return;
    }
    setState(() => _otpError = null);

    final saved = await auth.saveName(firstName, lastName);
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    } else {
      setState(() => _otpError = auth.error);
    }
  }

  void _editPhoneNumber() {
    if (_sendingOtp || context.read<AuthProvider>().isLoading) return;
    setState(() {
      _otpSent = false;
      _otpController.clear();
      _otpError = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _phoneFocus.requestFocus();
    });
  }

  Future<void> _signInWithGoogle() async {
    final auth = context.read<AuthProvider>();
    if (_sendingOtp || auth.isLoading) return;
    setState(() => _otpError = null);
    final ok = await auth.signInWithGoogle();
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    } else {
      setState(() => _otpError = auth.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: _palette.surface,
        body: SafeArea(
          child: Column(
            children: [
              const AuthTopBar(),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: AuthEmblem(
                              width: (width * .44).clamp(112.0, 176.0),
                            ),
                          ),
                          const SizedBox(height: 22),
                          Text(
                            _askName
                                ? '¿Cómo te llamas?'
                                : _otpSent
                                ? 'Verifica tu\nnúmero de celular'
                                : 'Ingresa tu\nnúmero de celular',
                            textAlign: TextAlign.center,
                            style: AuthStyle.headline(
                              (width * .078).clamp(24.0, 32.0),
                            ),
                          ),
                          const SizedBox(height: 26),
                          Text(
                            _askName
                                ? 'Así te verán la tienda y el repartidor.'
                                : _otpSent
                                ? 'Ingresa el código de 6 dígitos que enviamos por SMS.'
                                : 'Ingresa tu número para continuar',
                            style: FastGoType.text(
                              15.5,
                              color: _palette.textTertiary,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (_askName) ...[
                            _buildTextInput(
                              controller: _firstNameController,
                              focusNode: _firstNameFocus,
                              hint: 'Nombre',
                              autofocus: true,
                              textInputAction: TextInputAction.next,
                              onSubmitted: (_) => _lastNameFocus.requestFocus(),
                            ),
                            const SizedBox(height: 12),
                            _buildTextInput(
                              controller: _lastNameController,
                              focusNode: _lastNameFocus,
                              hint: 'Apellido',
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _saveName(),
                            ),
                          ] else
                            _buildPhoneInput(),
                          if (_otpSent && !_askName) ...[
                            const SizedBox(height: 12),
                            _buildOtpInput(),
                            Align(
                              alignment: Alignment.centerRight,
                              child: Selector<AuthProvider, bool>(
                                selector: (_, auth) => auth.isLoading,
                                builder: (_, authLoading, _) => TextButton(
                                  onPressed: (_sendingOtp || authLoading)
                                      ? null
                                      : _sendOtp,
                                  style: TextButton.styleFrom(
                                    foregroundColor: _palette.accentText,
                                    minimumSize: const Size(44, 44),
                                  ),
                                  child: Text(
                                    _sendingOtp
                                        ? 'Reenviando...'
                                        : 'Reenviar código',
                                    style: FastGoType.text(
                                      14,
                                      weight: FontWeight.w700,
                                      color: _palette.accentText,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                          if (_otpError != null) ...[
                            const SizedBox(height: 14),
                            AuthErrorBanner(message: _otpError!),
                          ],
                          const SizedBox(height: 28),
                          _buildActions(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 4, 24, 12),
                child: LegalLinksText(compact: true),
              ),
            ],
          ),
        ),
      ),
    );
  }

  BoxDecoration _inputBoxDecoration({
    required bool focused,
    bool disabled = false,
  }) {
    return BoxDecoration(
      color: disabled ? AuthStyle.fieldTint : Colors.white,
      borderRadius: BorderRadius.circular(AuthStyle.radius),
      border: Border.all(
        color: focused ? _palette.accent : AuthStyle.border,
        width: focused ? 1.5 : 1,
      ),
    );
  }

  Widget _buildPhoneInput() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: AuthStyle.buttonHeight + 2,
      clipBehavior: Clip.antiAlias,
      decoration: _inputBoxDecoration(
        focused: _phoneFocus.hasFocus,
        disabled: _otpSent,
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            color: AuthStyle.fieldTint,
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _PeruFlagIcon(width: 30, height: 21),
                const SizedBox(width: 10),
                Text(
                  'PE +51',
                  style: FastGoType.text(
                    16,
                    weight: FontWeight.w600,
                    tabular: true,
                    color: _palette.text,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: TextField(
              controller: _phoneController,
              focusNode: _phoneFocus,
              keyboardType: TextInputType.phone,
              enabled: !_otpSent,
              cursorColor: _palette.accent,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                TextInputFormatter.withFunction((old, newText) {
                  final digits = newText.text.replaceAll(_nonDigitsRe, '');
                  if (digits.length > 9) return old;
                  final formatted = _formatPhone(digits);
                  return TextEditingValue(
                    text: formatted,
                    selection: TextSelection.collapsed(
                      offset: formatted.length,
                    ),
                  );
                }),
              ],
              style: FastGoType.text(
                17,
                weight: FontWeight.w600,
                tabular: true,
                color: _palette.text,
              ),
              decoration: InputDecoration(
                filled: false,
                hintText: '987 654 321',
                hintStyle: FastGoType.text(
                  16.5,
                  tabular: true,
                  color: _palette.textTertiary,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextInput({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String hint,
    bool autofocus = false,
    TextInputAction textInputAction = TextInputAction.next,
    ValueChanged<String>? onSubmitted,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: _inputBoxDecoration(focused: focusNode.hasFocus),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        autofocus: autofocus,
        textCapitalization: TextCapitalization.words,
        textInputAction: textInputAction,
        onSubmitted: onSubmitted,
        maxLength: 100,
        cursorColor: _palette.accent,
        style: FastGoType.text(
          16,
          weight: FontWeight.w500,
          color: _palette.text,
        ),
        decoration: InputDecoration(
          filled: false,
          hintText: hint,
          hintStyle: FastGoType.text(15.5, color: _palette.textTertiary),
          counterText: '',
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
        ),
      ),
    );
  }

  Widget _buildOtpInput() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: _inputBoxDecoration(focused: _otpFocus.hasFocus),
      child: TextField(
        controller: _otpController,
        focusNode: _otpFocus,
        keyboardType: TextInputType.number,
        maxLength: 6,
        cursorColor: _palette.accent,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: FastGoType.text(
          24,
          weight: FontWeight.w700,
          tabular: true,
          color: _palette.text,
          letterSpacing: 10,
        ),
        textAlign: TextAlign.center,
        decoration: InputDecoration(
          filled: false,
          hintText: '000000',
          hintStyle: FastGoType.text(
            24,
            weight: FontWeight.w500,
            tabular: true,
            color: _palette.lineStrong,
            letterSpacing: 10,
          ),
          counterText: '',
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 16),
        ),
      ),
    );
  }

  Widget _buildActions() {
    return Selector<AuthProvider, bool>(
      selector: (_, auth) => auth.isLoading,
      builder: (_, authLoading, _) {
        final busy = _sendingOtp || authLoading;
        final label = _sendingOtp
            ? 'Enviando...'
            : authLoading
            ? (_askName ? 'Guardando...' : 'Verificando...')
            : _askName
            ? 'Guardar y continuar'
            : _otpSent
            ? 'Verificar y continuar'
            : 'Continuar';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AuthButton(
              label: label,
              dark: true,
              busy: busy,
              onPressed: _askName
                  ? _saveName
                  : _otpSent
                  ? _verifyAndLogin
                  : _sendOtp,
            ),
            if (!_askName) ...[
              const SizedBox(height: 12),
              _otpSent
                  ? AuthButton(
                      label: 'Cambiar número',
                      onPressed: busy ? null : _editPhoneNumber,
                    )
                  : AuthButton(
                      label: 'Continuar con Google',
                      leading: const GoogleMark(),
                      onPressed: busy ? null : _signInWithGoogle,
                    ),
            ],
          ],
        );
      },
    );
  }
}

class _PeruFlagIcon extends StatelessWidget {
  final double width;
  final double height;

  const _PeruFlagIcon({this.width = 22, this.height = 15});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          border: Border.all(
            color: const Color(0xFF241B17).withValues(alpha: 0.08),
            width: 0.5,
          ),
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: ColoredBox(color: _PhoneLoginScreenState._peruRed)),
            Expanded(child: ColoredBox(color: Colors.white)),
            Expanded(child: ColoredBox(color: _PhoneLoginScreenState._peruRed)),
          ],
        ),
      ),
    );
  }
}
