import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class Product {
  final String id;
  final String name;
  final String description;
  final String imageUrl;
  final double price;

  Product({
    required this.id,
    required this.name,
    required this.description,
    required this.imageUrl,
    required this.price,
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    return Product(
      id: json['id'] as String,
      name: json['name'] as String,
      description: json['description'] as String? ?? 'No description available.',
      imageUrl: json['image'] as String? ?? 'https://via.placeholder.com/400x400?text=No+Image',
      price: (json['price'] as num).toDouble(),
    );
  }
}

class ProductDetailPage extends StatefulWidget {
  const ProductDetailPage({super.key});

  @override
  State<ProductDetailPage> createState() => _ProductDetailPageState();
}

class _ProductDetailPageState extends State<ProductDetailPage> {
  late Future<Product?> _productDetailFuture;
  String? _productId;
  int _quantity = 1;
  bool _isFavorite = false;
  int _cartQuantity = 0;
  final _supabase = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _fetchCartQuantity();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _productId = ModalRoute.of(context)?.settings.arguments as String?;
    if (_productId != null) {
      _productDetailFuture = _fetchProductDetail(_productId!);
      _checkWishlistStatus();
    } else {
      _productDetailFuture = Future.value(null);
    }
  }

  Future<void> _fetchCartQuantity() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    try {
      final response = await _supabase
          .from('carts')
          .select('quantity')
          .eq('user_id', userId);

      final totalQuantity = response.fold(0, (sum, item) => sum + (item['quantity'] as int));
      if (mounted) {
        setState(() => _cartQuantity = totalQuantity);
      }
    } catch (e) {
      debugPrint('Error fetching cart quantity: $e');
    }
  }

  Future<void> _checkWishlistStatus() async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null || _productId == null) return;

      final existingWishlistItem = await _supabase
          .from('wishlists')
          .select('id')
          .eq('user_id', userId)
          .eq('product_id', _productId!)
          .maybeSingle();

      if (mounted) {
        setState(() => _isFavorite = existingWishlistItem != null);
      }
    } catch (e) {
      debugPrint('Error checking wishlist status: $e');
    }
  }

  Future<Product?> _fetchProductDetail(String productId) async {
    try {
      final response = await _supabase
          .from('products')
          .select()
          .eq('id', productId)
          .single();

      return Product.fromJson(response);
    } catch (e) {
      debugPrint('Error fetching product detail: $e');
      return null;
    }
  }

  Future<void> _addToWishlist(Product product) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) {
      _showSnackBar('Please login to add to wishlist', Colors.red);
      return;
    }

    try {
      final productId = product.id;
      final existingWishlistItem = await _supabase
          .from('wishlists')
          .select('id')
          .eq('user_id', userId)
          .eq('product_id', productId)
          .maybeSingle();

      if (existingWishlistItem != null) {
        await _supabase.from('wishlists').delete().match({'id': existingWishlistItem['id']});
        _showSnackBar('${product.name} removed from Wishlist', Colors.grey.shade700);
        setState(() => _isFavorite = false);
      } else {
        await _supabase.from('wishlists').insert({
          'user_id': userId,
          'product_id': productId,
        });
        _showSnackBarWithIcon(
          '${product.name} added to Wishlist',
          const Icon(Icons.favorite, color: Colors.white),
          const Color(0xFFE91E63),
        );
        setState(() => _isFavorite = true);
      }
    } catch (e) {
      _showSnackBar('Failed to update Wishlist: $e', Colors.red);
    }
  }

  Future<void> _addToCart(Product product) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) {
      _showSnackBar('Please login to add to cart', Colors.red);
      return;
    }

    try {
      final productId = product.id;
      final existingCartItem = await _supabase
          .from('carts')
          .select('id, quantity')
          .eq('user_id', userId)
          .eq('product_id', productId)
          .maybeSingle();

      if (existingCartItem != null) {
        await _supabase
            .from('carts')
            .update({'quantity': existingCartItem['quantity'] + _quantity})
            .eq('id', existingCartItem['id']);
      } else {
        await _supabase.from('carts').insert({
          'user_id': userId,
          'product_id': productId,
          'quantity': _quantity,
        });
      }
      await _fetchCartQuantity();
      _showSnackBarWithIcon(
        '${product.name} added to Cart',
        const Icon(Icons.shopping_cart, color: Colors.white),
        const Color(0xFFE91E63),
      );
      Navigator.pushNamed(context, '/cart').then((_) => _fetchCartQuantity());
    } catch (e) {
      _showSnackBar('Failed to add to Cart: $e', Colors.red);
    }
  }

  Future<void> _buyNow(Product product) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) {
      _showSnackBar('Please login to proceed to checkout', Colors.red);
      return;
    }

    try {
      final productId = product.id;
      final existingCartItem = await _supabase
          .from('carts')
          .select('id, quantity')
          .eq('user_id', userId)
          .eq('product_id', productId)
          .maybeSingle();

      if (existingCartItem != null) {
        await _supabase
            .from('carts')
            .update({'quantity': existingCartItem['quantity'] + _quantity})
            .eq('id', existingCartItem['id']);
      } else {
        await _supabase.from('carts').insert({
          'user_id': userId,
          'product_id': productId,
          'quantity': _quantity,
        });
      }
      await _fetchCartQuantity();
      _showSnackBarWithIcon(
        '${product.name} added to Cart',
        const Icon(Icons.shopping_cart, color: Colors.white),
        const Color(0xFFE91E63),
      );
      Navigator.pushNamed(context, '/checkout').then((_) => _fetchCartQuantity());
    } catch (e) {
      _showSnackBar('Failed to proceed to checkout: $e', Colors.red);
    }
  }

  void _showSnackBar(String message, Color backgroundColor) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  void _showSnackBarWithIcon(String message, Icon icon, Color backgroundColor) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            icon,
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  Widget _buildQuantitySelector() {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: _quantity > 1
                ? () {
                    setState(() {
                      _quantity--;
                    });
                  }
                : null,
            icon: const Icon(Icons.remove, size: 18),
            padding: const EdgeInsets.all(8),
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              _quantity.toString(),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            onPressed: () {
              setState(() {
                _quantity++;
              });
            },
            icon: const Icon(Icons.add, size: 18),
            padding: const EdgeInsets.all(8),
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureCard(IconData icon, String title, String subtitle) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Icon(icon, color: const Color(0xFFE91E63), size: 24),
          const SizedBox(height: 4),
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          ),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 10,
              color: Colors.grey.shade600,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: _productId == null
          ? const Center(child: Text('ID Produk tidak valid.'))
          : FutureBuilder<Product?>(
              future: _productDetailFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: Color(0xFFE91E63)));
                } else if (snapshot.hasError || !snapshot.hasData || snapshot.data == null) {
                  return const Center(child: Text('Produk tidak ditemukan atau terjadi kesalahan.'));
                } else {
                  final product = snapshot.data!;
                  return CustomScrollView(
                    slivers: [
                      SliverAppBar(
                        expandedHeight: 400,
                        pinned: true,
                        backgroundColor: Colors.white,
                        elevation: 0,
                        leading: Container(
                          margin: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.9),
                            shape: BoxShape.circle,
                          ),
                          child: IconButton(
                            icon: const Icon(Icons.arrow_back, color: Colors.black),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ),
                        actions: [
                          Container(
                            margin: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.9),
                              shape: BoxShape.circle,
                            ),
                            child: IconButton(
                              icon: Icon(
                                _isFavorite ? Icons.favorite : Icons.favorite_border,
                                color: _isFavorite ? Colors.red : Colors.black,
                              ),
                              onPressed: () => _addToWishlist(product),
                            ),
                          ),
                          Container(
                            margin: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.9),
                              shape: BoxShape.circle,
                            ),
                            child: Stack(
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.shopping_cart_outlined, color: Colors.black),
                                  onPressed: () {
                                    Navigator.pushNamed(context, '/cart')
                                        .then((_) => _fetchCartQuantity());
                                    _showSnackBarWithIcon(
                                      'Cart opened',
                                      const Icon(Icons.shopping_cart, color: Colors.white),
                                      const Color(0xFFE91E63),
                                    );
                                  },
                                ),
                                if (_cartQuantity > 0)
                                  Positioned(
                                    right: 8,
                                    top: 8,
                                    child: Container(
                                      padding: const EdgeInsets.all(2),
                                      decoration: const BoxDecoration(
                                        color: Colors.red,
                                        shape: BoxShape.circle,
                                      ),
                                      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                                      child: Text(
                                        _cartQuantity.toString(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                        flexibleSpace: FlexibleSpaceBar(
                          background: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.grey.shade100,
                                  Colors.white,
                                ],
                              ),
                            ),
                            child: Image.network(
                              product.imageUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) {
                                return Container(
                                  color: Colors.grey[300],
                                  child: const Center(
                                    child: Icon(Icons.image_not_supported, size: 80, color: Colors.grey),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Container(
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.only(
                              topLeft: Radius.circular(20),
                              topRight: Radius.circular(20),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(20.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        product.name,
                                        style: const TextStyle(
                                          fontSize: 24.0,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.black87,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.green.shade50,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: Colors.green.shade200),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.star, color: Colors.amber, size: 16),
                                          const SizedBox(width: 4),
                                          Text(
                                            '4.5',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.green.shade700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.green.shade50,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: Colors.green.shade200),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.check_circle, color: Colors.green, size: 16),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Tersedia',
                                        style: TextStyle(
                                          color: Colors.green.shade700,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Row(
                                  children: [
                                    Text(
                                      'Rp ${product.price.toStringAsFixed(0)}',
                                      style: const TextStyle(
                                        fontSize: 28.0,
                                        color: Color(0xFFE91E63),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.red.shade50,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        '20% OFF',
                                        style: TextStyle(
                                          color: Colors.red.shade700,
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 20),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _buildFeatureCard(
                                        Icons.local_shipping,
                                        'Gratis Ongkir',
                                        'Min. Rp 50k',
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: _buildFeatureCard(
                                        Icons.verified_user,
                                        'Garansi',
                                        '7 Hari',
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: _buildFeatureCard(
                                        Icons.support_agent,
                                        'Support',
                                        '24/7',
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 24),
                                const Text(
                                  'Deskripsi Produk',
                                  style: TextStyle(
                                    fontSize: 18.0,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.black87,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  product.description,
                                  style: TextStyle(
                                    fontSize: 16.0,
                                    height: 1.6,
                                    color: Colors.grey.shade700,
                                  ),
                                ),
                                const SizedBox(height: 24),
                                Row(
                                  children: [
                                    const Text(
                                      'Jumlah:',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    _buildQuantitySelector(),
                                  ],
                                ),
                                const SizedBox(height: 100),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                }
              },
            ),
      bottomNavigationBar: _productId == null
          ? null
          : FutureBuilder<Product?>(
              future: _productDetailFuture,
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const SizedBox.shrink();

                final product = snapshot.data!;
                return Container(
                  padding: const EdgeInsets.all(16.0),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.grey.withOpacity(0.2),
                        spreadRadius: 1,
                        blurRadius: 10,
                        offset: const Offset(0, -2),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _addToCart(product),
                            icon: const Icon(Icons.add_shopping_cart, size: 20),
                            label: const Text('Keranjang'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              side: const BorderSide(color: Color(0xFFE91E63), width: 2),
                              foregroundColor: const Color(0xFFE91E63),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton.icon(
                            onPressed: () => _buyNow(product),
                            icon: const Icon(Icons.payment_rounded, size: 20),
                            label: const Text('Beli Sekarang'),
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              backgroundColor: const Color(0xFFE91E63),
                              foregroundColor: Colors.white,
                              elevation: 2,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}