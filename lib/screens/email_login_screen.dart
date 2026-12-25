import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_kit.dart';
import '../widgets/legal_sheets.dart';

class EmailLoginScreen extends StatefulWidget {
  const EmailLoginScreen({super.key});

  @override
  State<EmailLoginScreen> createState() => _EmailLoginScreenState();
}

class _EmailLoginScreenState extends State<EmailLoginScreen> {
  static const _palette = FastGoColors.light;
  static final RegExp _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();
  final _lastNameController = TextEditingController();

  bool _isRegister = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    _lastNameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final auth = context.read<AuthProvider>();
    if (auth.isLoading) return;
    if (!_formKey.currentState!.validate()) return;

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
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Center(child: AuthEmblem(width: 118)),
                            const SizedBox(height: 18),
                            Text(
                              _isRegister ? 'Crea tu cuenta' : 'Inicia sesión',
                              textAlign: TextAlign.center,
                              style: AuthStyle.headline(30),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              textAlign: TextAlign.center,
                              _isRegister
                                  ? 'Regístrate con tu correo electrónico y contraseña.'
                                  : 'Ingresa con tu correo y contraseña de FastGo.',
                              style: FastGoType.text(
                                15,
                                color: _palette.textTertiary,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 28),
                            Selector<AuthProvider, String?>(
                              selector: (_, auth) => auth.error,
                              builder: (_, error, _) {
                                if (error == null) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 20),
                                  child: AuthErrorBanner(message: error),
                                );
                              },
                            ),
                            if (_isRegister) ...[
                              _buildFieldLabel('Nombre'),
                              const SizedBox(height: 8),
                              _buildInput(
                                controller: _nameController,
                                hint: 'Juan',
                                icon: Icons.person_outline_rounded,
                                textInputAction: TextInputAction.next,
                                validator: (v) =>
                                    (v == null || v.trim().isEmpty)
                                    ? 'Ingresa tu nombre'
                                    : null,
                              ),
                              const SizedBox(height: 16),
                              _buildFieldLabel('Apellido'),
                              const SizedBox(height: 8),
                              _buildInput(
                                controller: _lastNameController,
                                hint: 'Pérez',
                                icon: Icons.person_outline_rounded,
                                textInputAction: TextInputAction.next,
                              ),
                              const SizedBox(height: 16),
                            ],
                            _buildFieldLabel('Correo electrónico'),
                            const SizedBox(height: 8),
                            _buildInput(
                              controller: _emailController,
                              hint: 'tu@correo.com',
                              icon: Icons.mail_outline_rounded,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              validator: (v) {
                                if (v == null || v.trim().isEmpty) {
                                  return 'Ingresa tu correo';
                                }
                                if (!_emailRe.hasMatch(v.trim())) {
                                  return 'Correo inválido';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 16),
                            _buildFieldLabel(
                              _isRegister
                                  ? 'Contraseña (mín. 6 caracteres)'
                                  : 'Contraseña',
                            ),
                            const SizedBox(height: 8),
                            _buildInput(
                              controller: _passwordController,
                              hint: '••••••••',
                              icon: Icons.lock_outline_rounded,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _submit(),
                              suffixIcon: IconButton(
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                                tooltip: _obscurePassword
                                    ? 'Mostrar contraseña'
                                    : 'Ocultar contraseña',
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  size: 20,
                                  color: _palette.textTertiary,
                                ),
                              ),
                              validator: (v) {
                                if (v == null || v.isEmpty) {
                                  return 'Ingresa tu contraseña';
                                }
                                if (_isRegister && v.length < 6) {
                                  return 'Mínimo 6 caracteres';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 28),
                            _buildSubmitButton(),
                            const SizedBox(height: 16),
                            _buildToggleMode(),
                          ],
                        ),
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

  Widget _buildFieldLabel(String text) {
    return Text(
      text,
      style: FastGoType.text(
        FastGoType.shopSupportingSize,
        weight: FontWeight.w600,
        color: _palette.text,
      ),
    );
  }

  OutlineInputBorder _fieldBorder(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(AuthStyle.radius),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  Widget _buildInput({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    bool obscureText = false,
    Widget? suffixIcon,
    void Function(String)? onFieldSubmitted,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      obscureText: obscureText,
      onFieldSubmitted: onFieldSubmitted,
      validator: validator,
      cursorColor: _palette.accent,
      style: FastGoType.text(16, weight: FontWeight.w500, color: _palette.text),
      decoration: InputDecoration(
        filled: true,
        fillColor: Colors.white,
        hintText: hint,
        hintStyle: FastGoType.text(15.5, color: _palette.textTertiary),
        prefixIcon: Icon(icon, color: _palette.textTertiary, size: 20),
        suffixIcon: suffixIcon,
        border: _fieldBorder(AuthStyle.border),
        enabledBorder: _fieldBorder(AuthStyle.border),
        focusedBorder: _fieldBorder(_palette.accent, width: 1.5),
        errorBorder: _fieldBorder(_palette.cancelled),
        focusedErrorBorder: _fieldBorder(_palette.cancelled, width: 1.5),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        errorStyle: FastGoType.text(
          12.5,
          weight: FontWeight.w500,
          color: _palette.cancelled,
        ),
      ),
    );
  }

  Widget _buildSubmitButton() {
    return Selector<AuthProvider, bool>(
      selector: (_, auth) => auth.isLoading,
      builder: (_, isLoading, _) => AuthButton(
        label: _isRegister ? 'Registrarme' : 'Continuar',
        dark: true,
        busy: isLoading,
        onPressed: _submit,
      ),
    );
  }

  Widget _buildToggleMode() {
    return Selector<AuthProvider, bool>(
      selector: (_, auth) => auth.isLoading,
      builder: (_, isLoading, _) => Center(
        child: TextButton(
          onPressed: isLoading
              ? null
              : () {
                  setState(() => _isRegister = !_isRegister);
                  context.read<AuthProvider>().clearError();
                },
          style: TextButton.styleFrom(
            foregroundColor: _palette.accentText,
            minimumSize: const Size(44, 44),
          ),
          child: Text.rich(
            TextSpan(
              style: FastGoType.text(14, color: _palette.textSecondary),
              children: [
                TextSpan(
                  text: _isRegister
                      ? '¿Ya tienes cuenta? '
                      : '¿No tienes cuenta? ',
                ),
                TextSpan(
                  text: _isRegister ? 'Inicia sesión' : 'Regístrate',
                  style: FastGoType.text(
                    14,
                    weight: FontWeight.w700,
                    color: _palette.accentText,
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
