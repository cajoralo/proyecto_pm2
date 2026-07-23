import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';

class AdminProfileScreen extends StatefulWidget {
  const AdminProfileScreen({super.key});

  @override
  State<AdminProfileScreen> createState() =>
      _AdminProfileScreenState();
}

class _AdminProfileScreenState
    extends State<AdminProfileScreen> {
  final SupabaseClient _client = Supabase.instance.client;

  bool _isLoading = true;
  bool _isSendingRecovery = false;

  String _fullName = 'Administrador';
  String _email = '';
  String _role = 'Administrador';
  String _createdAt = '';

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

      final roleResponse = await _client
          .from('roles')
          .select('name')
          .eq('id', profile?['role_id'] ?? 0)
          .maybeSingle();

      if (!mounted) return;

      setState(() {
        _fullName =
            profile?['full_name']?.toString().trim().isNotEmpty == true
                ? profile!['full_name'].toString().trim()
                : user.userMetadata?['full_name']
                        ?.toString()
                        .trim()
                        .isNotEmpty ==
                    true
                ? user.userMetadata!['full_name'].toString().trim()
                : 'Administrador';

        _email = user.email ?? 'Sin correo';

        _role =
            roleResponse?['name']?.toString().trim().isNotEmpty == true
                ? roleResponse!['name'].toString()
                : 'Administrador';

        _createdAt = _formatDate(
          profile?['created_at']?.toString() ??
              user.createdAt,
        );

        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _email = user.email ?? 'Sin correo';
        _fullName =
            user.userMetadata?['full_name']?.toString() ??
            'Administrador';
        _createdAt = _formatDate(user.createdAt);
        _isLoading = false;
      });
    }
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
            : ListView(
                padding: const EdgeInsets.all(18),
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
                              gradient: const LinearGradient(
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
                                        BorderRadius.circular(24),
                                  ),
                                  child: Image.asset(
                                    'assets/images/logoapp.png',
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  _fullName,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 6),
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
                                        BorderRadius.circular(30),
                                  ),
                                  child: Text(
                                    _role,
                                    style: const TextStyle(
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
                                  icon: Icons.email_outlined,
                                  label: 'Correo electrónico',
                                  value: _email,
                                ),
                                const SizedBox(height: 12),
                                _buildInfoRow(
                                  icon: Icons
                                      .admin_panel_settings_outlined,
                                  label: 'Rol',
                                  value: _role,
                                ),
                                const SizedBox(height: 12),
                                _buildInfoRow(
                                  icon:
                                      Icons.calendar_month_outlined,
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
                                      BorderRadius.circular(16),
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
                                      Icons.lock_reset_outlined,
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
    );
  }
}