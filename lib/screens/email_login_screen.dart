import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/fastgo_type.dart';
import '../providers/auth_provider.dart';

class _Colors {
  static const primary = Color(0xFFFFE5D1);
  static const primaryMid = Color(0xFFFAF5EF);
  static const backgroundDark = Color(0xFFFAF5EF);
  static const buttonGreen = Color(0xFFD3420C);
}

class EmailLoginScreen extends StatefulWidget {
  const EmailLoginScreen({super.key});

  @override
  State<EmailLoginScreen> createState() => _EmailLoginScreenState();
}

class _EmailLoginScreenState extends State<EmailLoginScreen> {
  static final RegExp _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isRegister = false;
  final _nameController = TextEditingController();
  final _lastNameController = TextEditingController();
  late final TapGestureRecognizer _termsRecognizer = TapGestureRecognizer()
    ..onTap = () {};
  late final TapGestureRecognizer _privacyRecognizer = TapGestureRecognizer()
    ..onTap = () {};

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    _lastNameController.dispose();
    _termsRecognizer.dispose();
    _privacyRecognizer.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final auth = context.read<AuthProvider>();

    if (_isRegister) {
      final success = await auth.registerWithEmail(
        _emailController.text.trim(),
        _passwordController.text,
        _nameController.text.trim(),
        _lastNameController.text.trim(),
      );
      if (mounted && success) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } else {
      final success = await auth.loginWithEmail(
        _emailController.text.trim(),
        _passwordController.text,
      );
      if (mounted && success) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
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
              _Colors.primary,
              _Colors.primaryMid,
              _Colors.backgroundDark,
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
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: 32),
                            Text(
                              _isRegister ? 'Crea tu cuenta' : 'Ingresa tu correo',
                              style: FastGoType.publicSans(
                                color: const Color(0xFF241B17),
                                fontSize: 36,
                                fontWeight: FontWeight.bold,
                                letterSpacing: -0.5,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _isRegister
                                  ? 'Regístrate con tu correo electrónico y contraseña'
                                  : 'Inicia sesión con tu correo y contraseña',
                              style: FastGoType.publicSans(
                                color: const Color(0xFF655A54),
                                fontSize: 18,
                              ),
                            ),
                            const SizedBox(height: 40),
                            Selector<AuthProvider, String?>(
                              selector: (_, auth) => auth.error,
                              builder: (_, error, _) {
                                if (error == null) return const SizedBox.shrink();
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 20),
                                  child: _buildErrorBanner(error),
                                );
                              },
                            ),
                            if (_isRegister) ...[
                              _buildInput(
                                controller: _nameController,
                                label: 'Nombre',
                                hint: 'Juan',
                                icon: Icons.person_outline,
                                validator: (v) =>
                                    (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                              ),
                              const SizedBox(height: 16),
                              _buildInput(
                                controller: _lastNameController,
                                label: 'Apellido',
                                hint: 'Pérez',
                                icon: Icons.person_outline,
                              ),
                              const SizedBox(height: 16),
                            ],
                            _buildInput(
                              controller: _emailController,
                              label: 'Correo electrónico',
                              hint: 'tu@correo.com',
                              icon: Icons.mail_outline,
                              keyboardType: TextInputType.emailAddress,
                              validator: (v) {
                                if (v == null || v.trim().isEmpty) return 'Requerido';
                                if (!_emailRe.hasMatch(v.trim())) {
                                  return 'Correo inválido';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 16),
                            _buildInput(
                              controller: _passwordController,
                              label: _isRegister ? 'Contraseña (mín. 6 caracteres)' : 'Contraseña',
                              hint: '••••••••',
                              icon: Icons.lock_outline,
                              obscureText: true,
                              validator: (v) {
                                if (v == null || v.isEmpty) return 'Requerido';
                                if (_isRegister && v.length < 6) {
                                  return 'Mínimo 6 caracteres';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 24),
                            _buildSubmitButton(),
                            const SizedBox(height: 20),
                            _buildToggleMode(),
                          ],
                        ),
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
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFFFFFCF9),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFFE8DED5)),
              ),
              child: const Center(
                child: Icon(Icons.arrow_back, color: Color(0xFF241B17), size: 24),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(String error) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFCE8E5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE8DED5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFB3261E), size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              error,
              style: FastGoType.publicSans(color: const Color(0xFF241B17), fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInput({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    bool obscureText = false,
    String? Function(String?)? validator,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8DED5)),
      ),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        obscureText: obscureText,
        validator: validator,
        cursorColor: const Color(0xFFD3420C),
        style: FastGoType.publicSans(color: const Color(0xFF241B17), fontSize: 17),
        decoration: InputDecoration(
          filled: false,
          labelText: label,
          hintText: hint,
          labelStyle: FastGoType.publicSans(color: const Color(0xFF655A54)),
          floatingLabelStyle: FastGoType.publicSans(color: const Color(0xFFC23A0B)),
          hintStyle: FastGoType.publicSans(color: const Color(0xFF655A54)),
          prefixIcon: Icon(
            icon,
            color: const Color(0xFF655A54),
            size: 22,
          ),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          errorStyle: FastGoType.publicSans(color: const Color(0xFFB3261E), fontSize: 12),
        ),
      ),
    );
  }

  Widget _buildSubmitButton() {
    return Selector<AuthProvider, bool>(
      selector: (_, auth) => auth.isLoading,
      builder: (_, isLoading, _) {
        return Material(
          color: _Colors.buttonGreen,
          borderRadius: BorderRadius.circular(16),
          elevation: 8,
          shadowColor: _Colors.buttonGreen.withValues(alpha: 0.3),
          child: InkWell(
            onTap: isLoading ? null : _submit,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              height: 64,
              alignment: Alignment.center,
              child: isLoading
                  ? const SizedBox(
                      height: 28,
                      width: 28,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _isRegister ? 'Registrarme' : 'Continuar',
                          style: FastGoType.publicSans(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.arrow_forward, color: Colors.white, size: 22),
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildToggleMode() {
    return TextButton(
      onPressed: () {
        setState(() => _isRegister = !_isRegister);
        context.read<AuthProvider>().clearError();
      },
      child: Text(
        _isRegister
            ? '¿Ya tienes cuenta? Inicia sesión'
            : '¿No tienes cuenta? Regístrate',
        style: FastGoType.publicSans(
          color: const Color(0xFFC23A0B),
          fontSize: 15,
          decoration: TextDecoration.underline,
          decorationColor: const Color(0xFF655A54),
        ),
      ),
    );
  }

  Widget _buildFooter() {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: RichText(
        textAlign: TextAlign.center,
        text: TextSpan(
          style: FastGoType.publicSans(color: const Color(0xFF655A54), fontSize: 12),
          children: [
            const TextSpan(text: 'Al continuar, aceptas nuestros '),
            TextSpan(
              text: 'Términos y Condiciones',
              style: FastGoType.publicSans(decoration: TextDecoration.underline),
              recognizer: _termsRecognizer,
            ),
            const TextSpan(text: ' y nuestra '),
            TextSpan(
              text: 'Política de Privacidad',
              style: FastGoType.publicSans(decoration: TextDecoration.underline),
              recognizer: _privacyRecognizer,
            ),
            const TextSpan(text: '.'),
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
      for (var x = 0.0; x < size.width; x += spacing) {
        final offset = ((y / spacing).floor() + (x / spacing).floor()) % 2 == 0 ? 0.0 : spacing / 2;
        canvas.drawCircle(Offset(x + offset, y), 2, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
