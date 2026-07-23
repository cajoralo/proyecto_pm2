import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CustomerProfileScreen extends StatefulWidget {
  const CustomerProfileScreen({super.key});

  @override
  State<CustomerProfileScreen> createState() =>
      _CustomerProfileScreenState();
}

class _CustomerProfileScreenState
    extends State<CustomerProfileScreen> {
  final SupabaseClient _client = Supabase.instance.client;

  bool _isLoading = true;
  bool _isSendingRecovery = false;

  String _fullName = 'Cliente';
  String _email = 'Sin correo';
  String _phone = 'No disponible';
  String _identification = 'No disponible';
  String _address = 'No disponible';
  String _createdAt = 'No disponible';

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final user = _client.auth.currentUser;

    if (user == null) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
      });

      return;
    }

    try {
      final profile = await _client
          .from('profiles')
          .select('full_name, created_at')
          .eq('id', user.id)
          .maybeSingle();

      final email = user.email?.trim() ?? '';

      Map<String, dynamic>? customer;

      if (email.isNotEmpty) {
        customer = await _client
            .from('customers')
            .select(
              'full_name, identification, email, phone, address, created_at',
            )
            .eq('email', email)
            .maybeSingle();
      }

      final profileName =
          profile?['full_name']?.toString().trim();

      final customerName =
          customer?['full_name']?.toString().trim();

      final metadataName = user.userMetadata?['full_name']
          ?.toString()
          .trim();

      String resolvedName = 'Cliente';

      if (profileName != null && profileName.isNotEmpty) {
        resolvedName = profileName;
      } else if (customerName != null &&
          customerName.isNotEmpty) {
        resolvedName = customerName;
      } else if (metadataName != null &&
          metadataName.isNotEmpty) {
        resolvedName = metadataName;
      }

      if (!mounted) return;

      setState(() {
        _fullName = resolvedName;
        _email = email.isNotEmpty ? email : 'Sin correo';

        _phone = _valueOrFallback(
          customer?['phone'],
        );

        _identification = _valueOrFallback(
          customer?['identification'],
        );

        _address = _valueOrFallback(
          customer?['address'],
        );

        _createdAt = _formatDate(
          profile?['created_at']?.toString() ??
              customer?['created_at']?.toString() ??
              user.createdAt,
        );

        _isLoading = false;
      });
    } catch (error) {
      debugPrint('Error cargando perfil del cliente: $error');

      if (!mounted) return;

      final metadataName = user.userMetadata?['full_name']
          ?.toString()
          .trim();

      setState(() {
        _fullName =
            metadataName != null && metadataName.isNotEmpty
                ? metadataName
                : 'Cliente';

        _email = user.email ?? 'Sin correo';
        _createdAt = _formatDate(user.createdAt);
        _isLoading = false;
      });
    }
  }

  String _valueOrFallback(dynamic value) {
    final text = value?.toString().trim() ?? '';

    return text.isNotEmpty ? text : 'No disponible';
  }

  String _formatDate(String? value) {
    if (value == null || value.isEmpty) {
      return 'No disponible';
    }

    final date = DateTime.tryParse(value);

    if (date == null) {
      return 'No disponible';
    }

    final localDate = date.toLocal();

    final day = localDate.day.toString().padLeft(2, '0');
    final month = localDate.month.toString().padLeft(2, '0');

    return '$day/$month/${localDate.year}';
  }

  Future<void> _sendPasswordRecovery() async {
    if (_email.isEmpty || _email == 'Sin correo') {
      return;
    }

    setState(() {
      _isSendingRecovery = true;
    });

    try {
      final redirectUrl = kIsWeb
          ? '${Uri.base.origin}/?recovery=true'
          : 'farmaservices://reset-password';

      await _client.auth.resetPasswordForEmail(
        _email,
        redirectTo: redirectUrl,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Se envió un enlace para cambiar la contraseña.',
          ),
          backgroundColor: Colors.green,
        ),
      );
    } on AuthApiException catch (error) {
      if (!mounted) return;

      String message =
          'No se pudo enviar el enlace: ${error.message}';

      if (error.statusCode == 429 ||
          error.code == 'over_email_send_rate_limit') {
        message =
            'Se enviaron demasiados correos. Espera un momento antes de intentarlo nuevamente.';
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
        SnackBar(
          content: Text(
            'No se pudo enviar el enlace: $error',
          ),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSendingRecovery = false;
        });
      }
    }
  }


  Future<void> _openEditProfile() async {
    final nameController = TextEditingController(
      text: _fullName,
    );

    final phoneController = TextEditingController(
      text: _phone == 'No disponible' ? '' : _phone,
    );

    final identificationController = TextEditingController(
      text: _identification == 'No disponible'
          ? ''
          : _identification,
    );

    final addressController = TextEditingController(
      text: _address == 'No disponible' ? '' : _address,
    );

    final formKey = GlobalKey<FormState>();
    bool isSaving = false;

    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> saveChanges() async {
              if (!(formKey.currentState?.validate() ?? false)) {
                return;
              }

              setDialogState(() {
                isSaving = true;
              });

              try {
                final user = _client.auth.currentUser;

                if (user == null) {
                  throw Exception(
                    'No se encontró el usuario autenticado.',
                  );
                }

                final email = user.email?.trim();

                await _client
                    .from('profiles')
                    .update({
                      'full_name': nameController.text.trim(),
                    })
                    .eq('id', user.id);

                if (email != null && email.isNotEmpty) {
                  final existingCustomer = await _client
                      .from('customers')
                      .select('id')
                      .eq('email', email)
                      .maybeSingle();

                  final customerData = {
                    'full_name': nameController.text.trim(),
                    'identification':
                        identificationController.text.trim(),
                    'phone': phoneController.text.trim(),
                    'address': addressController.text.trim(),
                  };

                  if (existingCustomer != null) {
                    await _client
                        .from('customers')
                        .update(customerData)
                        .eq('id', existingCustomer['id']);
                  }
                }

                await _client.auth.updateUser(
                  UserAttributes(
                    data: {
                      'full_name': nameController.text.trim(),
                      'phone': phoneController.text.trim(),
                    },
                  ),
                );

                if (!dialogContext.mounted) return;

                Navigator.pop(dialogContext, true);
              } catch (error) {
                setDialogState(() {
                  isSaving = false;
                });

                if (!dialogContext.mounted) return;

                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  SnackBar(
                    content: Text(
                      'No se pudieron guardar los cambios: $error',
                    ),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            }

            return AlertDialog(
              title: const Text('Editar información'),
              content: SizedBox(
                width: 520,
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextFormField(
                          controller: nameController,
                          textCapitalization:
                              TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Nombre completo',
                            prefixIcon:
                                Icon(Icons.person_outline),
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value == null ||
                                value.trim().isEmpty) {
                              return 'Ingresa tu nombre';
                            }

                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: identificationController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10),
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Cédula',
                            prefixIcon:
                                Icon(Icons.badge_outlined),
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            final text = value?.trim() ?? '';

                            if (text.length != 10) {
                              return 'La cédula debe tener 10 dígitos';
                            }

                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: phoneController,
                          keyboardType: TextInputType.phone,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10),
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Teléfono',
                            prefixIcon:
                                Icon(Icons.phone_outlined),
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            final text = value?.trim() ?? '';

                            if (text.length != 10) {
                              return 'El teléfono debe tener 10 dígitos';
                            }

                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: addressController,
                          textCapitalization:
                              TextCapitalization.sentences,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Dirección',
                            prefixIcon: Icon(
                              Icons.location_on_outlined,
                            ),
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value == null ||
                                value.trim().isEmpty) {
                              return 'Ingresa tu dirección';
                            }

                            return null;
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving
                      ? null
                      : () {
                          Navigator.pop(
                            dialogContext,
                            false,
                          );
                        },
                  child: const Text('Cancelar'),
                ),
                FilledButton.icon(
                  onPressed: isSaving ? null : saveChanges,
                  icon: isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(
                    isSaving
                        ? 'Guardando...'
                        : 'Guardar cambios',
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();
    phoneController.dispose();
    identificationController.dispose();
    addressController.dispose();

    if (updated == true) {
      await _loadProfile();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Información actualizada correctamente.',
          ),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xffF8FAF9),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xffE8F7F2),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              icon,
              color: const Color(0xff146C43),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xff6B7280),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Color(0xff1F2937),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Mi perfil',
          style: TextStyle(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(
                child: CircularProgressIndicator(),
              )
            : RefreshIndicator(
                onRefresh: _loadProfile,
                child: ListView(
                  physics:
                      const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(
                    18,
                    24,
                    18,
                    28,
                  ),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: 760,
                        ),
                        child: Column(
                          children: [
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(24),
                              decoration: BoxDecoration(
                                gradient:
                                    const LinearGradient(
                                  colors: [
                                    Color(0xffEAF8F3),
                                    Color(0xffF8FCFA),
                                  ],
                                ),
                                borderRadius:
                                    BorderRadius.circular(24),
                              ),
                              child: Column(
                                children: [
                                  Container(
                                    width: 90,
                                    height: 90,
                                    padding:
                                        const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius:
                                          BorderRadius.circular(
                                        24,
                                      ),
                                    ),
                                    child: Image.asset(
                                      'assets/images/logoapp.png',
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    _fullName,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 24,
                                      fontWeight:
                                          FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 7),
                                  Container(
                                    padding:
                                        const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          const Color(0xffDDF4EA),
                                      borderRadius:
                                          BorderRadius.circular(
                                        30,
                                      ),
                                    ),
                                    child: const Text(
                                      'Cliente',
                                      style: TextStyle(
                                        color:
                                            Color(0xff146C43),
                                        fontWeight:
                                            FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 22),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius:
                                    BorderRadius.circular(22),
                                border: Border.all(
                                  color:
                                      const Color(0xffE3ECE8),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black
                                        .withOpacity(0.05),
                                    blurRadius: 16,
                                    offset:
                                        const Offset(0, 7),
                                  ),
                                ],
                              ),
                              child: Column(
                                children: [
                                  _buildInfoRow(
                                    icon:
                                        Icons.person_outline,
                                    label: 'Nombre completo',
                                    value: _fullName,
                                  ),
                                  const SizedBox(height: 12),
                                  _buildInfoRow(
                                    icon:
                                        Icons.email_outlined,
                                    label:
                                        'Correo electrónico',
                                    value: _email,
                                  ),
                                  const SizedBox(height: 12),
                                  _buildInfoRow(
                                    icon:
                                        Icons.badge_outlined,
                                    label: 'Cédula',
                                    value: _identification,
                                  ),
                                  const SizedBox(height: 12),
                                  _buildInfoRow(
                                    icon:
                                        Icons.phone_outlined,
                                    label: 'Teléfono',
                                    value: _phone,
                                  ),
                                  const SizedBox(height: 12),
                                  _buildInfoRow(
                                    icon: Icons
                                        .location_on_outlined,
                                    label: 'Dirección',
                                    value: _address,
                                  ),
                                  const SizedBox(height: 12),
                                  _buildInfoRow(
                                    icon: Icons
                                        .calendar_month_outlined,
                                    label:
                                        'Fecha de registro',
                                    value: _createdAt,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 22),
                            SizedBox(
                              width: double.infinity,
                              height: 54,
                              child: OutlinedButton.icon(
                                onPressed: _openEditProfile,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor:
                                      const Color(0xff146C43),
                                  side: const BorderSide(
                                    color: Color(0xff146C43),
                                    width: 1.4,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(16),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.edit_outlined,
                                ),
                                label: const Text(
                                  'Editar información',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              height: 54,
                              child: FilledButton.icon(
                                onPressed:
                                    _isSendingRecovery
                                        ? null
                                        : _sendPasswordRecovery,
                                style:
                                    FilledButton.styleFrom(
                                  backgroundColor:
                                      const Color(0xff146C43),
                                  shape:
                                      RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(
                                      16,
                                    ),
                                  ),
                                ),
                                icon: _isSendingRecovery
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
                                        Icons
                                            .lock_reset_outlined,
                                      ),
                                label: Text(
                                  _isSendingRecovery
                                      ? 'Enviando...'
                                      : 'Cambiar contraseña',
                                ),
                              ),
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
  }
}
