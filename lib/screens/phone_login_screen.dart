import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/fastgo_type.dart';
import '../providers/auth_provider.dart';
import '../services/auth_service.dart';
import '../widgets/fastgo_ui.dart';

class _Colors {
  static const peach = Color(0xFFFFE5D1);
  static const cream = Color(0xFFFAF5EF);
  static const accent = Color(0xFFD3420C);
  static const peruRed = Color(0xFFD91023);
}

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  bool _otpSent = false;
  bool _sendingOtp = false;
  String? _otpError;

  @override
  void dispose() {
    _phoneController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  static const String _defaultCountryCode = '51';
  static final RegExp _nonDigitsRe = RegExp(r'\D');

  String _formatPhone(String value) {
    final digits = value.replaceAll(_nonDigitsRe, '');
    if (digits.isEmpty) return '';
    if (digits.length <= 3) return digits;
    if (digits.length <= 6) return '${digits.substring(0, 3)} ${digits.substring(3)}';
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
      setState(() => _otpError = 'Ingresa un número de 9 dígitos (ej: 987 654 321)');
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
        // Development mode: backend returns dev_code when OTP_PROVIDER=local.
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
    final success = await auth.loginWithOtp(phone, code);

    if (mounted && success) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    } else if (mounted && auth.error != null) {
      setState(() => _otpError = auth.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              _Colors.peach,
              _Colors.cream,
              _Colors.cream,
            ],
          ),
        ),
        child: Stack(
          children: [
            _buildOverlay(),
            SafeArea(
              child: Column(
                children: [
                  _buildTopNav(),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 400),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                          const SizedBox(height: 32),
                          Text(
                            'Ingresa tu celular',
                            style: FastGoType.publicSans(
                              color: const Color(0xFF241B17),
                              fontSize: 36,
                              fontWeight: FontWeight.bold,
                              letterSpacing: -0.5,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Te enviaremos un código de verificación por SMS',
                            style: FastGoType.publicSans(
                              color: const Color(0xFF655A54),
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(height: 40),
                          _buildPhoneInput(),
                          if (_otpSent) ...[
                            const SizedBox(height: 24),
                            _buildOtpInput(),
                            const SizedBox(height: 12),
                            TextButton(
                              onPressed: _sendingOtp ? null : _sendOtp,
                              child: Text(
                                _sendingOtp ? 'Enviando...' : 'Reenviar código',
                                style: FastGoType.publicSans(color: const Color(0xFFC23A0B)),
                              ),
                            ),
                          ],
                          if (_otpError != null) ...[
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFCE8E5),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                _otpError!,
                                style: FastGoType.publicSans(color: const Color(0xFF241B17), fontSize: 14),
                              ),
                            ),
                          ],
                          const SizedBox(height: 32),
                          _buildContinueButton(),
                        ],
                      ),
                    ),
                  ),
                ),
                ),
                  _buildFooter(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverlay() {
    return const Positioned.fill(
      child: RepaintBoundary(
        child: IgnorePointer(
          child: CustomPaint(
            painter: _DotPatternPainter(),
          ),
        ),
      ),
    );
  }

  Widget _buildTopNav() {
    return const Padding(
      padding: EdgeInsets.all(24),
      child: Row(
        children: [
          FastGoBackButton(),
        ],
      ),
    );
  }

  Widget _buildPhoneInput() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8DED5)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              border: Border(
                right: BorderSide(color: const Color(0xFFE8DED5)),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _PeruFlagIcon(width: 24, height: 16),
                const SizedBox(width: 10),
                Text(
                  '+51',
                  style: FastGoType.publicSans(
                    color: const Color(0xFF241B17),
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              enabled: !_otpSent,
              cursorColor: const Color(0xFFD3420C),
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                TextInputFormatter.withFunction((old, newText) {
                  final digits = newText.text.replaceAll(_nonDigitsRe, '');
                  if (digits.length > 9) return old;
                  final formatted = _formatPhone(digits);
                  return TextEditingValue(
                    text: formatted,
                    selection: TextSelection.collapsed(offset: formatted.length),
                  );
                }),
              ],
              style: FastGoType.publicSans(color: const Color(0xFF241B17), fontSize: 20),
              decoration: InputDecoration(
                filled: false,
                hintText: 'Número de teléfono',
                hintStyle: FastGoType.publicSans(color: const Color(0xFF655A54), fontSize: 18),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOtpInput() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8DED5)),
      ),
      child: TextField(
        controller: _otpController,
        keyboardType: TextInputType.number,
        maxLength: 6,
        cursorColor: const Color(0xFFD3420C),
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: FastGoType.publicSans(
          color: const Color(0xFF241B17),
          fontSize: 24,
          letterSpacing: 12,
          fontWeight: FontWeight.w600,
        ),
        textAlign: TextAlign.center,
        decoration: InputDecoration(
          filled: false,
          hintText: '000000',
          hintStyle: FastGoType.publicSans(
            color: const Color(0xFF655A54),
            letterSpacing: 12,
          ),
          counterText: '',
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 20),
        ),
      ),
    );
  }

  Widget _buildContinueButton() {
    final isOtpStep = _otpSent;
    return Selector<AuthProvider, bool>(
      selector: (_, auth) => auth.isLoading,
      builder: (_, authLoading, _) {
        final busy = _sendingOtp || authLoading;
        return Material(
          color: _Colors.accent,
          borderRadius: BorderRadius.circular(16),
          elevation: 8,
          shadowColor: _Colors.accent.withValues(alpha: 0.3),
          child: InkWell(
            onTap: busy
                ? null
                : () {
                    if (isOtpStep) {
                      _verifyAndLogin();
                    } else {
                      _sendOtp();
                    }
                  },
            borderRadius: BorderRadius.circular(16),
            child: Container(
              height: 64,
              alignment: Alignment.center,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _sendingOtp
                        ? 'Enviando...'
                        : authLoading
                            ? 'Verificando...'
                            : isOtpStep
                                ? 'Verificar y continuar'
                                : 'Continuar',
                    style: FastGoType.publicSans(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (!busy) ...[
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_forward, color: Colors.white, size: 22),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFooter() {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Text(
        'Al continuar, aceptas nuestros Términos y Condiciones y nuestra Política de Privacidad.',
        textAlign: TextAlign.center,
        style: FastGoType.publicSans(
          color: const Color(0xFF655A54),
          fontSize: 12,
        ),
      ),
    );
  }
}

class _PeruFlagIcon extends StatelessWidget {
  final double width;
  final double height;

  const _PeruFlagIcon({this.width = 24, this.height = 16});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: SizedBox(
        width: width,
        height: height,
        child: Row(
          children: [
            Expanded(child: Container(color: _Colors.peruRed)),
            Expanded(child: Container(color: Colors.white)),
            Expanded(child: Container(color: _Colors.peruRed)),
          ],
        ),
      ),
    );
  }
}

class _DotPatternPainter extends CustomPainter {
  const _DotPatternPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFF0A77C).withValues(alpha: 0.12);
    const spacing = 28.0;
    for (var y = 0.0; y < size.height * 0.4; y += spacing) {
      final offset = (y ~/ spacing).isOdd ? spacing * 0.5 : 0.0;
      for (var x = 0.0; x < size.width; x += spacing) {
        canvas.drawCircle(Offset(x + offset, y), 2, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
