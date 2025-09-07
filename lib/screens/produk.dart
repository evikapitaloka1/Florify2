import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Model Produk
class Produk {
  final int id;
  final String name;
  final String description;
  final double price;
  final int stock;
  final int categoryId;
  final String? image;
  final String? createdAt;

  Produk({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.stock,
    required this.categoryId,
    this.image,
    this.createdAt,
  });

  factory Produk.fromMap(Map<String, dynamic> map) {
    return Produk(
      id: map['id'],
      name: map['name'],
      description: map['description'] ?? '',
      price: double.tryParse(map['price'].toString()) ?? 0.0,
      stock: map['stock'] ?? 0,
      categoryId: map['category_id'] ?? 0,
      image: map['image'],
      createdAt: map['created_at'],
    );
  }

  static Future<List<Produk>> fetchAll() async {
    final supabase = Supabase.instance.client;
    try {
      final response = await supabase.from('products').select();
      return (response as List).map((item) => Produk.fromMap(item)).toList();
    } catch (e) {
      print('Error fetching products: $e');
      return [];
    }
  }
}

// Halaman Produk
class ProdukPage extends StatefulWidget {
  const ProdukPage({super.key});

  @override
  State<ProdukPage> createState() => _ProdukPageState();
}

class _ProdukPageState extends State<ProdukPage> {
  late Future<List<Produk>> _produkFuture;

  @override
  void initState() {
    super.initState();
    _produkFuture = Produk.fetchAll();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Daftar Produk')),
      body: FutureBuilder<List<Produk>>(
        future: _produkFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError || !snapshot.hasData || snapshot.data!.isEmpty) {
            return const Center(child: Text('Produk tidak tersedia.'));
          }

          final produkList = snapshot.data!;
          return ListView.builder(
            itemCount: produkList.length,
            itemBuilder: (context, index) {
              final produk = produkList[index];
              print("Image URL: ${produk.image}");

              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                elevation: 3,
                child: ListTile(
                  leading: (produk.image != null && produk.image!.isNotEmpty)
                      ? Image.network(
                          produk.image!,
                          width: 60,
                          height: 60,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              const Icon(Icons.broken_image, size: 60),
                        )
                      : const Icon(Icons.image_not_supported, size: 60),
                  title: Text(produk.name),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(produk.description),
                      const SizedBox(height: 4),
                      Text('Rp ${produk.price.toStringAsFixed(0)}'),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
