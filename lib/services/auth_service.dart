import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  final _supabase = Supabase.instance.client;

  // Mendapatkan pengguna saat ini
  User? get currentUser => _supabase.auth.currentUser;

  // Mendapatkan sesi saat ini
  Session? get currentSession => _supabase.auth.currentSession;

  // Listener untuk perubahan status autentikasi
  Stream<AuthState> get authStateChanges => _supabase.auth.onAuthStateChange;

  // Fungsi untuk login dengan email dan kata sandi
  Future<void> signIn({
    required String email,
    required String password,
    required BuildContext context,
  }) async {
    try {
      final response = await _supabase.auth.signInWithPassword(
        email: email,
        password: password,
      );
      print('Login response: ${response.user}');
      if (response.user != null) {
        print('Login successful, User ID: ${response.user!.id}');
        Navigator.pushReplacementNamed(context, '/dashboard');
      } else {
        print('No user returned from login');
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Login gagal: Tidak ada data pengguna')),
        );
      }
    } catch (e) {
      print('Login error: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Login gagal: ${e.toString()}')),
      );
    }
  }

  // Fungsi untuk signup
  Future<void> signUp({
    required String email,
    required String password,
    required BuildContext context,
  }) async {
    try {
      final response = await _supabase.auth.signUp(
        email: email,
        password: password,
      );
      print('Signup response: ${response.user}');
      if (response.user != null) {
        print('Signup successful, User ID: ${response.user!.id}');
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pendaftaran berhasil! Silakan login.')),
        );
        Navigator.pushNamed(context, '/login');
      } else {
        print('No user returned from signup');
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pendaftaran gagal: Tidak ada data pengguna')),
        );
      }
    } catch (e) {
      print('Signup error: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Pendaftaran gagal: ${e.toString()}')),
      );
    }
  }

  // Fungsi untuk logout
  Future<void> signOut({required BuildContext context}) async {
    try {
      await _supabase.auth.signOut();
      print('Logout successful');
      Navigator.pushReplacementNamed(context, '/login');
    } catch (e) {
      print('Logout error: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal logout: ${e.toString()}')),
      );
    }
  }

  // Fungsi untuk memeriksa sesi
  Future<void> checkSession() async {
    final session = _supabase.auth.currentSession;
    print('Current Session: $session');
    if (session != null) {
      print('Current User: ${_supabase.auth.currentUser?.id}');
    }
  }
}