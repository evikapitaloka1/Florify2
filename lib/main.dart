import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'screens/register.dart';
import 'screens/login.dart';
import 'screens/produk.dart';
import 'screens/dashboard.dart';
import 'screens/cart.dart';
import 'screens/wishlist.dart';
import 'screens/checkout.dart';
import 'screens/profile.dart'; // ✅ Tambahkan ini
import 'screens/history.dart'; // ✅ Tambahkan ini
import 'screens/mood_bahagia.dart';
import 'screens/mood_semangat.dart';
import 'screens/mood_romantis.dart';
import 'screens/product_detail_page.dart' as pdp;




void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://oxkpkjmeoxxldjfpeckg.supabase.co',
    anonKey:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im94a3Bram1lb3h4bGRqZnBlY2tnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTAxNTQ2NDksImV4cCI6MjA2NTczMDY0OX0.eRJNVpo_AM9fWrrnT9IFXEq2qoIy5y6KCdgeN3b7At0',
  );
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Produk Florist',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.pink),
        useMaterial3: true,
      ),
      debugShowCheckedModeBanner: false,
      initialRoute: '/register',
      routes: {
        '/register': (context) => const RegisterPage(),
        '/login': (context) => const LoginPage(),
        '/produk': (context) => const ProdukPage(),
        '/dashboard': (context) => const DashboardPage(),
        '/cart': (context) => const CartPage(),
        '/wishlist': (context) => WishlistPage(),
        '/checkout': (context) => CheckoutPage(),
        '/profile': (context) => ProfilePage(), // ✅ Tambahkan ini
        '/history': (context) => HistoryPage(), // ✅ Tambahkan ini
        '/bahagia': (context) => MoodBahagiaPage(),
        '/semangat': (context) => MoodSemangatPage(),
        '/romantis': (context) => MoodRomantisPage(),
        '/product_detail': (context) => pdp.ProductDetailPage(),
      },
    );
  }
}
