import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  final SupabaseClient _supabase =
      Supabase.instance.client;

  User? get currentUser =>
      _supabase.auth.currentUser;

  bool get isLoggedIn =>
      currentUser != null;

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    return await _supabase.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String identification,
    required String address,
  }) async {
    return await _supabase.auth.signUp(
      email: email.trim(),
      password: password,
      data: {
        'full_name': fullName.trim(),
        'phone': phone.trim(),
        'identification':
            identification.trim(),
        'address': address.trim(),
      },
    );
  }

  Future<void> sendPasswordRecovery({
    required String email,
  }) async {
    final String redirectUrl;

    if (kIsWeb) {
      redirectUrl =
          '${Uri.base.origin}/?recovery=true';
    } else {
      redirectUrl =
          'farmaservices://reset-password/';
    }

    await _supabase.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: redirectUrl,
    );
  }

  Future<void> signOut() async {
    await _supabase.auth.signOut();
  }
}