import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../admin/admin_dashboard_screen.dart';
import '../home/home_screen.dart';
import '../profile/update_password_screen.dart';
import 'login_screen.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  StreamSubscription<AuthState>? _authSubscription;

  late Future<String> _destinationFuture;

  bool _isPasswordRecovery = false;
  bool _authInitialized = false;

  @override
  void initState() {
    super.initState();

    _destinationFuture = _initializeDestination();

    _authSubscription =
        Supabase.instance.client.auth.onAuthStateChange.listen(
      (authState) {
        if (!mounted) return;

        debugPrint(
          'Evento de autenticación: ${authState.event}',
        );

        debugPrint(
          'Sesión disponible: ${authState.session != null}',
        );

        if (authState.event ==
            AuthChangeEvent.passwordRecovery) {
          setState(() {
            _authInitialized = true;
            _isPasswordRecovery = true;
          });

          return;
        }

        if (_isPasswordRecovery) {
          return;
        }

        setState(() {
          _authInitialized = true;
          _destinationFuture = _getDestination();
        });
      },
      onError: (error, stackTrace) {
        debugPrint(
          'Error escuchando autenticación: $error',
        );

        if (!mounted) return;

        setState(() {
          _authInitialized = true;
          _destinationFuture = _getDestination();
        });
      },
    );
  }

  Future<String> _initializeDestination() async {
    /*
     * Damos tiempo a Supabase para procesar el deep link
     * cuando la aplicación se abre desde el correo.
     */
    await Future<void>.delayed(
      const Duration(milliseconds: 1200),
    );

    _authInitialized = true;

    return _getDestination();
  }

  Future<String> _getDestination() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;

    debugPrint(
      'Usuario actual en AuthGate: ${user?.email}',
    );

    if (user == null) {
      return 'home';
    }

    try {
      final profile = await client
          .from('profiles')
          .select('role_id')
          .eq('id', user.id)
          .maybeSingle();

      if (profile == null) {
        return 'home';
      }

      final roleId = profile['role_id'];

      if (roleId == null) {
        return 'home';
      }

      final role = await client
          .from('roles')
          .select('name')
          .eq('id', roleId)
          .maybeSingle();

      final roleName = role?['name']
          ?.toString()
          .trim()
          .toLowerCase();

      if (roleName == 'administrador') {
        return 'admin';
      }

      return 'home';
    } catch (error) {
      debugPrint(
        'Error verificando rol: $error',
      );

      return 'home';
    }
  }

  void _finishPasswordRecovery() {
    if (!mounted) return;

    setState(() {
      _isPasswordRecovery = false;
      _destinationFuture = _getDestination();
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isPasswordRecovery) {
      return UpdatePasswordScreen(
        onPasswordUpdated:
            _finishPasswordRecovery,
      );
    }

    if (!_authInitialized) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    return FutureBuilder<String>(
      future: _destinationFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState ==
            ConnectionState.waiting) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        if (snapshot.data == 'admin') {
          return const AdminDashboardScreen();
        }

        if (snapshot.data == 'login') {
          return const LoginScreen();
        }

        return const HomeScreen();
      },
    );
  }
}