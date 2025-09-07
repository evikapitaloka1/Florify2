// wishlist_page.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; // Import Supabase
import 'package:cached_network_image/cached_network_image.dart'; // Pastikan ini diimpor

class WishlistPage extends StatefulWidget {
  const WishlistPage({
    super.key,
  });

  @override
  State<WishlistPage> createState() => _WishlistPageState();
}

class _WishlistPageState extends State<WishlistPage> with TickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  List<Map<String, dynamic>> _wishlistItems = [];
  bool _isLoading = true;
  String? _error;

  // Tidak perlu _cartItems lagi di sini karena akan langsung berinteraksi dengan Supabase
  // List<String> _cartItems = [];

  final SupabaseClient supabase = Supabase.instance.client;

  // Tambahkan state untuk daftar ID produk yang ada di keranjang,
  // agar `isInCart` di `WishlistItemCard` bisa berfungsi
  Set<String> _productIdsInCart = {};

  @override
  void initState() {
    super.initState();

    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _animationController, curve: Curves.easeInOut));

    _slideAnimation = Tween<Offset>(
            begin: const Offset(0, 0.3), end: Offset.zero)
        .animate(CurvedAnimation(
            parent: _animationController, curve: Curves.easeOutCubic));

    _fetchWishlistItems();
    _fetchProductIdsInCart(); // Ambil ID produk yang ada di keranjang saat init
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  // Fungsi untuk mengambil data wishlist dari Supabase
  Future<void> _fetchWishlistItems() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final User? user = supabase.auth.currentUser;

      if (user == null) {
        setState(() {
          _wishlistItems = [];
          _isLoading = false;
          _error = 'Anda harus login untuk melihat wishlist Anda.';
        });
        return;
      }

      final List<Map<String, dynamic>> data = await supabase
          .from('wishlists')
          .select('id, created_at, product_id, user_id, products(id, name, price, image, category_id, categories(name))')
          .eq('user_id', user.id)
          .order('created_at', ascending: false);

      List<Map<String, dynamic>> fetchedList = [];
      for (var item in data) {
        if (item['products'] != null) {
          final product = item['products'];
          final categoryName = product['categories'] != null
              ? product['categories']['name']
              : 'Uncategorized';

          fetchedList.add({
            'wishlist_id': item['id'],
            'id': product['id'],
            'name': product['name'],
            'price': product['price'],
            'image': product['image'],
            'category': categoryName,
          });
        }
      }

      setState(() {
        _wishlistItems = fetchedList;
        _isLoading = false;
        _animationController.forward(from: 0.0);
      });
    } catch (e) {
      setState(() {
        _error = 'Gagal memuat wishlist: ${e.toString()}';
        _isLoading = false;
      });
      print('Error fetching wishlist: $e');
    }
  }

  // Fungsi untuk mengambil semua product_id yang ada di keranjang user
  Future<void> _fetchProductIdsInCart() async {
    try {
      final User? user = supabase.auth.currentUser;
      if (user == null) {
        if(mounted) setState(() => _productIdsInCart = {});
        return;
      }

      final List<Map<String, dynamic>> cartData = await supabase
          .from('carts')
          .select('product_id')
          .eq('user_id', user.id);

      final Set<String> idsInCart = cartData.map((e) => e['product_id'].toString()).toSet();
      if(mounted) {
        setState(() {
          _productIdsInCart = idsInCart;
        });
      }
    } catch (e) {
      print('Error fetching product IDs in cart: $e');
    }
  }

  void _removeFromWishlist(String productId, String productName) async {
    try {
      final User? user = supabase.auth.currentUser;
      if (user == null) {
        _showSnackBar('Anda harus login untuk menghapus item dari wishlist.', Icons.error_outline);
        return;
      }

      await supabase
          .from('wishlists')
          .delete()
          .eq('product_id', productId)
          .eq('user_id', user.id);

      setState(() {
        _wishlistItems.removeWhere((item) => item['id'] == productId);
      });
      _showSnackBar('$productName dihapus dari Wishlist', Icons.favorite_outline);
    } catch (e) {
      _showSnackBar('Gagal menghapus $productName dari Wishlist', Icons.error_outline);
      print('Error removing from wishlist: $e');
    }
  }

  // Fungsi _addToCart yang sudah terintegrasi dengan Supabase
  void _addToCart(String productId, String productName) async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) {
      _showSnackBar('Anda harus login untuk menambahkan ke keranjang', Icons.error_outline);
      return;
    }

    try {
      final existingCartItem = await supabase
          .from('carts')
          .select('id, quantity')
          .eq('user_id', userId)
          .eq('product_id', productId)
          .maybeSingle(); // Menggunakan maybeSingle untuk menangani 0 atau 1 hasil

      if (existingCartItem != null) {
        // Jika produk sudah ada, tambahkan kuantitasnya
        final currentQuantity = existingCartItem['quantity'] as int;
        await supabase
            .from('carts')
            .update({'quantity': currentQuantity + 1})
            .eq('id', existingCartItem['id']);
        _showSnackBar('Jumlah $productName di keranjang ditambahkan!', Icons.check_circle_outline);
      } else {
        // Jika produk belum ada, tambahkan sebagai item baru
        await supabase.from('carts').insert({
          'user_id': userId,
          'product_id': productId,
          'quantity': 1,
        });
        _showSnackBar('$productName ditambahkan ke Keranjang!', Icons.shopping_cart_checkout_rounded);
      }
      
      // Setelah berhasil ditambahkan/diperbarui, perbarui state _productIdsInCart
      _fetchProductIdsInCart();

      // Navigasi ke halaman keranjang setelah berhasil
      // Menggunakan pushReplacementNamed agar pengguna tidak bisa kembali ke wishlist via tombol back dari halaman cart
      Navigator.pushReplacementNamed(context, '/cart');

    } catch (e) {
      _showSnackBar('Gagal menambahkan $productName ke Keranjang: ${e.toString()}', Icons.error_outline);
      print('Error adding to cart: $e');
    }
  }

  void _showSnackBar(String message, IconData icon) {
    if(!mounted) return; // Pastikan widget masih mounted sebelum menggunakan context
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(icon, color: Colors.white, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFFE91E63),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _formatPrice(dynamic price) {
    final formatCurrency = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    if (price is int) {
      return formatCurrency.format(price);
    } else if (price is double) {
      return formatCurrency.format(price);
    }
    return 'Rp 0';
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFFFE0E6),
              Color(0xFFFFF0F3),
              Color(0xFFFFE4E8),
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Header Section
              Container(
                padding: EdgeInsets.only(
                  left: screenWidth * 0.05,
                  right: screenWidth * 0.05,
                  top: 16,
                  bottom: 16,
                ),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFFE91E63), Color(0xFFAD1457)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Wishlist',
                            style: TextStyle(
                              fontSize: screenWidth * 0.06,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${_wishlistItems.length} item favorit',
                            style: TextStyle(
                              fontSize: screenWidth * 0.035,
                              color: Colors.white.withOpacity(0.9),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: const Icon(
                        Icons.favorite_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ],
                ),
              ),

              // Content Section
              Expanded(
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(32),
                      topRight: Radius.circular(32),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x1A000000),
                        blurRadius: 20,
                        offset: Offset(0, -5),
                      ),
                    ],
                  ),
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator(color: Color(0xFFE91E63)))
                      : _error != null
                          ? Center(
                              child: Padding(
                                padding: EdgeInsets.all(screenWidth * 0.05),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.error_outline, size: 60, color: Colors.red),
                                    const SizedBox(height: 16),
                                    Text(
                                      _error!,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontSize: screenWidth * 0.04, color: Colors.red),
                                    ),
                                    const SizedBox(height: 16),
                                    ElevatedButton(
                                      onPressed: _fetchWishlistItems,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFFE91E63),
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                      ),
                                      child: const Text('Coba Lagi'),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : _wishlistItems.isEmpty
                              ? _buildEmptyWishlist(screenWidth)
                              : FadeTransition(
                                  opacity: _fadeAnimation,
                                  child: SlideTransition(
                                    position: _slideAnimation,
                                    child: ListView.builder(
                                      padding: EdgeInsets.fromLTRB(
                                          screenWidth * 0.05, 24, screenWidth * 0.05, screenWidth * 0.05),
                                      itemCount: _wishlistItems.length,
                                      itemBuilder: (context, index) {
                                        final item = _wishlistItems[index];
                                        return Padding(
                                          padding: const EdgeInsets.only(bottom: 16),
                                          child: WishlistItemCard(
                                            productId: item['id'].toString(),
                                            productName: item['name'],
                                            price: _formatPrice(item['price']),
                                            image: item['image'],
                                            category: item['category'] ?? 'Uncategorized',
                                            // Menggunakan _productIdsInCart untuk menentukan isInCart
                                            isInCart: _productIdsInCart.contains(item['id'].toString()),
                                            onRemove: () => _removeFromWishlist(item['id'].toString(), item['name']),
                                            onAddToCart: () => _addToCart(item['id'].toString(), item['name']),
                                            screenWidth: screenWidth,
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyWishlist(double screenWidth) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(screenWidth * 0.1),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFFB6C1), Color(0xFFE91E63)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(60),
              ),
              child: const Icon(Icons.favorite_border_rounded, size: 60, color: Colors.white),
            ),
            const SizedBox(height: 32),
            Text(
              'Wishlist Kosong',
              style: TextStyle(
                fontSize: screenWidth * 0.06,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF1A1A1A),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Belum ada bunga favorit yang disimpan.\nMulai jelajahi koleksi kami!',
              style: TextStyle(
                fontSize: screenWidth * 0.04,
                color: Colors.grey[600],
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () {
                // Asumsi '/home' akan kembali ke DashboardPage atau halaman utama
                Navigator.pop(context); // Kembali ke halaman sebelumnya (Dashboard)
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE91E63),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                elevation: 0,
              ),
              child: Text(
                'Jelajahi Bunga',
                style: TextStyle(fontSize: screenWidth * 0.04, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Widget untuk setiap item di dalam wishlist
class WishlistItemCard extends StatelessWidget {
  final String productId;
  final String productName;
  final String price;
  final String image;
  final String category;
  final bool isInCart;
  final VoidCallback onRemove;
  final VoidCallback onAddToCart;
  final double screenWidth;

  const WishlistItemCard({
    super.key,
    required this.productId,
    required this.productName,
    required this.price,
    required this.image,
    required this.category,
    required this.isInCart,
    required this.onRemove,
    required this.onAddToCart,
    required this.screenWidth,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFE91E63).withOpacity(0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            // Product Image
            Container(
              width: 90,
              height: 100,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: const Color(0xFFF8F9FA),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: image.isNotEmpty // Pastikan image URL tidak kosong
                    ? CachedNetworkImage( // Menggunakan CachedNetworkImage
                        imageUrl: image,
                        fit: BoxFit.cover,
                        placeholder: (context, url) => const Center(child: CircularProgressIndicator(color: Color(0xFFE91E63))),
                        errorWidget: (context, url, error) {
                          print('Error loading image for $productName: $error'); // Debugging
                          return const Icon(
                            Icons.local_florist_rounded,
                            size: 40,
                            color: Color(0xFFE91E63),
                          );
                        },
                      )
                    : const Icon( // Jika URL kosong
                        Icons.local_florist_rounded,
                        size: 40,
                        color: Color(0xFFE91E63),
                      ),
              ),
            ),

            const SizedBox(width: 16),

            // Product Info
            Expanded(
              child: SizedBox(
                height: 100,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          productName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF1A1A1A),
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE91E63).withOpacity(0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            category,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFE91E63),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      price,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFE91E63),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Action Buttons
            SizedBox(
              height: 100,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GestureDetector(
                    onTap: onRemove,
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.red.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Icon(
                        Icons.delete_outline_rounded,
                        size: 20,
                        color: Colors.red,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: onAddToCart,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: isInCart ? const Color(0xFF1A1A1A) : const Color(0xFFE91E63), // Warna tombol disesuaikan
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Icon(
                        isInCart ? Icons.shopping_cart : Icons.add_shopping_cart_rounded,
                        size: 20,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}