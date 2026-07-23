import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class UpdatePasswordScreen extends StatefulWidget {
  final VoidCallback? onPasswordUpdated;

  const UpdatePasswordScreen({
    super.key,
    this.onPasswordUpdated,
  });

  @override
  State<UpdatePasswordScreen> createState() =>
      _UpdatePasswordScreenState();
}

class _UpdatePasswordScreenState
    extends State<UpdatePasswordScreen> {
  final GlobalKey<FormState> _formKey =
      GlobalKey<FormState>();

  final TextEditingController _passwordController =
      TextEditingController();

  final TextEditingController _confirmPasswordController =
      TextEditingController();

  bool _isSaving = false;
  bool _hidePassword = true;
  bool _hideConfirmation = true;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _updatePassword() async {
    FocusScope.of(context).unfocus();

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(
          password: _passwordController.text.trim(),
        ),
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Contraseña actualizada correctamente.',
          ),
          backgroundColor: Colors.green,
        ),
      );

      widget.onPasswordUpdated?.call();
    } on AuthApiException catch (error) {
      if (!mounted) return;

      String message =
          'No se pudo actualizar la contraseña.';

      final errorText = error.message.toLowerCase();

      if (errorText.contains('same password')) {
        message =
            'La nueva contraseña debe ser diferente a la anterior.';
      } else if (errorText.contains('password')) {
        message = error.message;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red,
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ocurrió un error al actualizar la contraseña.',
          ),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  InputDecoration _decoration({
    required String label,
    required bool hidden,
    required VoidCallback onToggle,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: const Icon(
        Icons.lock_outline,
        color: Color(0xff146C43),
      ),
      suffixIcon: IconButton(
        tooltip: hidden
            ? 'Mostrar contraseña'
            : 'Ocultar contraseña',
        onPressed: onToggle,
        icon: Icon(
          hidden
              ? Icons.visibility_outlined
              : Icons.visibility_off_outlined,
        ),
      ),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: Color(0xffD8E3DE),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: Color(0xff146C43),
          width: 2,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: Colors.red,
        ),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: Colors.red,
          width: 2,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text(
          'Nueva contraseña',
          style: TextStyle(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: 520,
              ),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius:
                      BorderRadius.circular(22),
                  border: Border.all(
                    color: const Color(0xffE3ECE8),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color:
                          Colors.black.withOpacity(0.05),
                      blurRadius: 16,
                      offset: const Offset(0, 7),
                    ),
                  ],
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      const Center(
                        child: Icon(
                          Icons.lock_reset_outlined,
                          size: 64,
                          color: Color(0xff146C43),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Center(
                        child: Text(
                          'Crea una nueva contraseña',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Center(
                        child: Text(
                          'Escribe y confirma tu nueva contraseña.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xff6B7280),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      TextFormField(
                        controller:
                            _passwordController,
                        obscureText: _hidePassword,
                        textInputAction:
                            TextInputAction.next,
                        autofillHints: const [
                          AutofillHints.newPassword,
                        ],
                        decoration: _decoration(
                          label: 'Nueva contraseña',
                          hidden: _hidePassword,
                          onToggle: () {
                            setState(() {
                              _hidePassword =
                                  !_hidePassword;
                            });
                          },
                        ),
                        validator: (value) {
                          final password =
                              value?.trim() ?? '';

                          if (password.isEmpty) {
                            return 'Ingrese la nueva contraseña';
                          }

                          if (password.length < 6) {
                            return 'Debe tener al menos 6 caracteres';
                          }

                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller:
                            _confirmPasswordController,
                        obscureText:
                            _hideConfirmation,
                        textInputAction:
                            TextInputAction.done,
                        autofillHints: const [
                          AutofillHints.newPassword,
                        ],
                        decoration: _decoration(
                          label:
                              'Confirmar contraseña',
                          hidden:
                              _hideConfirmation,
                          onToggle: () {
                            setState(() {
                              _hideConfirmation =
                                  !_hideConfirmation;
                            });
                          },
                        ),
                        validator: (value) {
                          final confirmation =
                              value?.trim() ?? '';

                          if (confirmation.isEmpty) {
                            return 'Confirme la contraseña';
                          }

                          if (confirmation !=
                              _passwordController.text
                                  .trim()) {
                            return 'Las contraseñas no coinciden';
                          }

                          return null;
                        },
                        onFieldSubmitted: (_) {
                          if (!_isSaving) {
                            _updatePassword();
                          }
                        },
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        height: 54,
                        child: FilledButton.icon(
                          onPressed: _isSaving
                              ? null
                              : _updatePassword,
                          style: FilledButton.styleFrom(
                            backgroundColor:
                                const Color(
                              0xff146C43,
                            ),
                            shape:
                                RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(
                                16,
                              ),
                            ),
                          ),
                          icon: _isSaving
                              ? const SizedBox(
                                  width: 21,
                                  height: 21,
                                  child:
                                      CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.save_outlined,
                                ),
                          label: Text(
                            _isSaving
                                ? 'Actualizando...'
                                : 'Guardar nueva contraseña',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}