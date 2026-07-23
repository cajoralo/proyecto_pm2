import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/auth_service.dart';
import '../admin/admin_dashboard_screen.dart';
import '../home/home_screen.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final AuthService _authService = AuthService();

  final GlobalKey<FormState> _formKey =
      GlobalKey<FormState>();

  final TextEditingController _emailController =
      TextEditingController();

  final TextEditingController _passwordController =
      TextEditingController();

  StreamSubscription<AuthState>? _recoverySubscription;

  bool _isLoading = false;
  bool _hidePassword = true;

  @override
  void initState() {
    super.initState();

    _recoverySubscription =
        Supabase.instance.client.auth.onAuthStateChange.listen(
      (authState) {
        if (!mounted) return;

        if (authState.event ==
            AuthChangeEvent.passwordRecovery) {
          Navigator.of(context).popUntil(
            (route) => route.isFirst,
          );
        }
      },
      onError: (error, stackTrace) {
        debugPrint(
          'Error detectando recuperación: $error',
        );
      },
    );
  }

  @override
  void dispose() {
    _recoverySubscription?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    FocusScope.of(context).unfocus();

    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isLoading = true);

    try {
      await _authService.signIn(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );

      final client = Supabase.instance.client;
      final user = client.auth.currentUser;

      if (user == null) {
        throw Exception('No se pudo obtener el usuario.');
      }

      final profile = await client
          .from('profiles')
          .select('roles(name)')
          .eq('id', user.id)
          .maybeSingle();

      final roleData = profile?['roles'];
      String roleName = 'cliente';

      if (roleData is Map) {
        roleName = roleData['name']?.toString().trim().toLowerCase() ??
            'cliente';
      }

      if (!mounted) return;

      final destination = roleName == 'administrador'
          ? const AdminDashboardScreen()
          : const HomeScreen();

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => destination),
        (route) => false,
      );
    } on AuthApiException catch (error) {
      if (!mounted) return;

      String message = 'No se pudo iniciar sesión.';
      final code = error.code?.toLowerCase() ?? '';
      final text = error.message.toLowerCase();

      if (code == 'email_not_confirmed' ||
          text.contains('email not confirmed')) {
        message = 'Debes verificar tu correo antes de iniciar sesión.';
      } else if (code == 'invalid_credentials' ||
          text.contains('invalid login credentials')) {
        message = 'Correo electrónico o contraseña incorrectos.';
      } else if (error.statusCode == 429) {
        message =
            'Demasiados intentos. Espera un momento y vuelve a intentarlo.';
      } else {
        message = error.message;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.red),
      );
    } catch (error) {
      if (!mounted) return;

      final text = error.toString().toLowerCase();
      String message = 'Ocurrió un error. Inténtalo nuevamente.';

      if (text.contains('socketexception') ||
          text.contains('failed host lookup') ||
          text.contains('network')) {
        message = 'No se pudo conectar a Internet.';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _forgotPassword() async {
    final recoveryEmailController = TextEditingController(
      text: _emailController.text.trim(),
    );
    final recoveryFormKey = GlobalKey<FormState>();
    bool isSending = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> sendRecoveryEmail() async {
              if (!(recoveryFormKey.currentState?.validate() ?? false)) {
                return;
              }

              setDialogState(() => isSending = true);

              try {
                await _authService.sendPasswordRecovery(
                  email: recoveryEmailController.text.trim(),
                );

                if (!dialogContext.mounted) return;
                Navigator.pop(dialogContext);

                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Correo enviado. Revisa tu bandeja de entrada y abre el enlace para crear una nueva contraseña.',
                    ),
                    backgroundColor: Colors.green,
                  ),
                );
              } on AuthApiException catch (error) {
                if (!dialogContext.mounted) return;
                setDialogState(() => isSending = false);

                String message =
                    'No se pudo enviar el correo de recuperación.';
                if (error.statusCode == 429) {
                  message =
                      'Demasiados intentos. Espera un momento antes de volver a intentarlo.';
                } else if (error.message.isNotEmpty) {
                  message = error.message;
                }

                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  SnackBar(content: Text(message), backgroundColor: Colors.red),
                );
              } catch (error) {
                if (!dialogContext.mounted) return;
                setDialogState(() => isSending = false);

                final text = error.toString().toLowerCase();
                final message = text.contains('socketexception') ||
                        text.contains('failed host lookup') ||
                        text.contains('network')
                    ? 'No se pudo conectar a Internet.'
                    : 'No se pudo enviar el correo de recuperación.';

                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  SnackBar(content: Text(message), backgroundColor: Colors.red),
                );
              }
            }

            return AlertDialog(
              title: const Text(
                'Recuperar contraseña',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              content: SizedBox(
                width: 430,
                child: Form(
                  key: recoveryFormKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Escribe el correo de tu cuenta. Te enviaremos un enlace para crear una nueva contraseña.',
                        style: TextStyle(color: Color(0xff6B7280)),
                      ),
                      const SizedBox(height: 18),
                      TextFormField(
                        controller: recoveryEmailController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.done,
                        autofocus: true,
                        decoration: InputDecoration(
                          labelText: 'Correo electrónico',
                          prefixIcon: const Icon(
                            Icons.email_outlined,
                            color: Color(0xff146C43),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        validator: (value) {
                          final email = value?.trim() ?? '';
                          if (email.isEmpty) {
                            return 'Ingresa tu correo electrónico';
                          }
                          if (!email.contains('@') || !email.contains('.')) {
                            return 'Ingresa un correo válido';
                          }
                          return null;
                        },
                        onFieldSubmitted: (_) {
                          if (!isSending) sendRecoveryEmail();
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSending
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('Cancelar'),
                ),
                FilledButton.icon(
                  onPressed: isSending ? null : sendRecoveryEmail,
                  icon: isSending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_outlined),
                  label: Text(isSending ? 'Enviando...' : 'Enviar enlace'),
                ),
              ],
            );
          },
        );
      },
    );

    recoveryEmailController.dispose();
  }

  void _openRegister() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const RegisterScreen()),
    );
  }

  InputDecoration _fieldDecoration({
    required String label,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: const Color(0xff146C43)),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: const Color(0xffFAFCFB),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xffD8E3DE)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xff146C43), width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Colors.red),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Colors.red, width: 1.8),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isMobile = constraints.maxWidth < 600;

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                isMobile ? 18 : 24,
                isMobile ? 18 : 32,
                isMobile ? 18 : 24,
                28,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: isMobile ? 460 : 520,
                  ),
                  child: Column(
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton(
                          tooltip: 'Volver',
                          onPressed: () => Navigator.maybePop(context),
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                      ),
                      SizedBox(height: isMobile ? 8 : 24),
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(isMobile ? 22 : 30),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(
                            color: const Color(0xffE3ECE8),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.06),
                              blurRadius: 24,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: Container(
                                  width: isMobile ? 86 : 96,
                                  height: isMobile ? 86 : 96,
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: const Color(0xffEFF7F3),
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                  child: Image.asset(
                                    'assets/images/logoapp.png',
                                    fit: BoxFit.contain,
                                    errorBuilder: (context, error, stackTrace) {
                                      return const Icon(
                                        Icons.local_pharmacy_outlined,
                                        size: 48,
                                        color: Color(0xff146C43),
                                      );
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(height: 18),
                              const Text(
                                'FarmaServices',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xff1F2937),
                                ),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Ingresa a tu cuenta para continuar.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: Color(0xff6B7280),
                                ),
                              ),
                              const SizedBox(height: 26),
                              TextFormField(
                                controller: _emailController,
                                keyboardType: TextInputType.emailAddress,
                                autofillHints: const [AutofillHints.email],
                                textInputAction: TextInputAction.next,
                                decoration: _fieldDecoration(
                                  label: 'Correo electrónico',
                                  icon: Icons.email_outlined,
                                ),
                                validator: (value) {
                                  final email = value?.trim() ?? '';
                                  if (email.isEmpty) {
                                    return 'Ingresa tu correo electrónico';
                                  }
                                  if (!email.contains('@') ||
                                      !email.contains('.')) {
                                    return 'Ingresa un correo válido';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 16),
                              TextFormField(
                                controller: _passwordController,
                                obscureText: _hidePassword,
                                autofillHints: const [AutofillHints.password],
                                textInputAction: TextInputAction.done,
                                decoration: _fieldDecoration(
                                  label: 'Contraseña',
                                  icon: Icons.lock_outline,
                                  suffixIcon: IconButton(
                                    tooltip: _hidePassword
                                        ? 'Mostrar contraseña'
                                        : 'Ocultar contraseña',
                                    onPressed: () {
                                      setState(() {
                                        _hidePassword = !_hidePassword;
                                      });
                                    },
                                    icon: Icon(
                                      _hidePassword
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                  ),
                                ),
                                validator: (value) {
                                  if (value == null || value.isEmpty) {
                                    return 'Ingresa tu contraseña';
                                  }
                                  if (value.length < 6) {
                                    return 'Debe tener al menos 6 caracteres';
                                  }
                                  return null;
                                },
                                onFieldSubmitted: (_) {
                                  if (!_isLoading) _login();
                                },
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed:
                                      _isLoading ? null : _forgotPassword,
                                  child: const Text(
                                    '¿Olvidaste tu contraseña?',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 54,
                                child: FilledButton.icon(
                                  onPressed: _isLoading ? null : _login,
                                  style: FilledButton.styleFrom(
                                    backgroundColor:
                                        const Color(0xff146C43),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  icon: _isLoading
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(Icons.login_rounded),
                                  label: Text(
                                    _isLoading
                                        ? 'Iniciando sesión...'
                                        : 'Iniciar sesión',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Text(
                                    '¿No tienes una cuenta?',
                                    style: TextStyle(
                                      color: Color(0xff6B7280),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed:
                                        _isLoading ? null : _openRegister,
                                    child: const Text(
                                      'Regístrate',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.verified_user_outlined,
                                    size: 17,
                                    color: Color(0xff6B7280),
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'Acceso seguro',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Color(0xff6B7280),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
