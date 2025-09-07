import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:florify/screens/mood_bahagia.dart';
import 'package:florify/screens/mood_semangat.dart';
import 'package:florify/screens/mood_romantis.dart';
import 'package:florify/screens/product_detail_page.dart';

/// Dashboard page displaying categories and products with wishlist and cart functionality
class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> with TickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _products = [];
  List<Map<String, dynamic>> _categories = [];
  bool _isLoading = true;
  String? _error;
  String? _categoryName;
  String? _moodCategoryId;
  int _selectedIndex = 0;
  int _wishlistCount = 0;
  int _cartQuantity = 0;

  late AnimationController _animationController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _initializeAnimations();
    _fetchInitialData();
  }

  void _initializeAnimations() {
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _scaleAnimation = Tween<double>(begin: 0.95, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );

    _animationController.forward();
  }

  Future<void> _fetchInitialData() async {
    await Future.wait([
      _fetchData(),
      _fetchWishlistCount(),
      _fetchCartQuantity(),
    ]);
  }

  Future<void> _fetchData() async {
    setState(() => _isLoading = true);
    try {
      final categoriesResponse = await _supabase.from('categories').select('id, name, image');
      final categoryResponse = await _supabase
          .from('categories')
          .select('id, name, image')
          .eq('name', 'Mood')
          .maybeSingle();

      var productQuery = _supabase.from('products').select('id, name, price, image, description');
      if (_moodCategoryId != null) {
        productQuery = productQuery.eq('category_id', _moodCategoryId!);
      }
      final productResponse = await productQuery;

      setState(() {
        _categories = List<Map<String, dynamic>>.from(categoriesResponse);
        _categoryName = categoryResponse?['name'] as String?;
        _moodCategoryId = categoryResponse?['id'] as String?;
        _products = List<Map<String, dynamic>>.from(productResponse);
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = 'Failed to load data: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _fetchWishlistCount() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    try {
      final response = await _supabase
          .from('wishlists')
          .select('id')
          .eq('user_id', userId);

      setState(() => _wishlistCount = response.length);
    } catch (e) {
      debugPrint('Error fetching wishlist count: $e');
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
      setState(() => _cartQuantity = totalQuantity);
    } catch (e) {
      debugPrint('Error fetching cart quantity: $e');
    }
  }

  void _onItemTapped(int index) {
    setState(() => _selectedIndex = index);
    _animationController.reset();
    _animationController.forward();

    switch (index) {
      case 0:
        _fetchData();
        break;
      case 1:
        Navigator.pushNamed(context, '/cart').then((_) => _fetchCartQuantity());
        break;
      case 2:
        Navigator.pushNamed(context, '/history').then((_) => _fetchData());
        break;
      case 3:
        Navigator.pushNamed(context, '/profile').then((_) => _fetchData());
        break;
    }
  }

  Future<void> _addToWishlist(Map<String, dynamic> product) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) {
      _showSnackBar('Please login to add to wishlist', Colors.red);
      return;
    }

    try {
      final productId = product['id'];
      final existingWishlistItem = await _supabase
          .from('wishlists')
          .select('id')
          .eq('user_id', userId)
          .eq('product_id', productId)
          .maybeSingle();

      if (existingWishlistItem != null) {
        await _supabase.from('wishlists').delete().match({'id': existingWishlistItem['id']});
        _showSnackBar('${product['name']} removed from Wishlist', Colors.grey.shade700);
        setState(() => _wishlistCount--);
      } else {
        await _supabase.from('wishlists').insert({
          'user_id': userId,
          'product_id': productId,
        });
        _showSnackBarWithIcon(
          '${product['name']} added to Wishlist',
          const Icon(Icons.favorite, color: Colors.white),
          const Color(0xFFE91E63),
        );
        setState(() => _wishlistCount++);
      }
      await _fetchWishlistCount();
    } catch (e) {
      _showSnackBar('Failed to update Wishlist: $e', Colors.red);
    }
  }

  Future<void> _addToCart(Map<String, dynamic> product) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) {
      _showSnackBar('Please login to add to cart', Colors.red);
      return;
    }

    try {
      final productId = product['id'];
      final existingCartItem = await _supabase
          .from('carts')
          .select('id, quantity')
          .eq('user_id', userId)
          .eq('product_id', productId)
          .maybeSingle();

      if (existingCartItem != null) {
        await _supabase
            .from('carts')
            .update({'quantity': existingCartItem['quantity'] + 1})
            .eq('id', existingCartItem['id']);
      } else {
        await _supabase.from('carts').insert({
          'user_id': userId,
          'product_id': productId,
          'quantity': 1,
        });
      }
      await _fetchCartQuantity();
      _showSnackBarWithIcon(
        '${product['name']} added to Cart',
        const Icon(Icons.shopping_cart, color: Colors.white),
        const Color(0xFFE91E63),
      );
      Navigator.pushNamed(context, '/cart').then((_) => _fetchCartQuantity());
    } catch (e) {
      _showSnackBar('Failed to add to Cart: $e', Colors.red);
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

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFB6C1), Color(0xFFFF69B4), Color(0xFFE91E63)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(screenHeight, screenWidth),
              Expanded(child: _buildContent(screenHeight, screenWidth)),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _buildBottomNavBar(),
    );
  }

  Widget _buildHeader(double screenHeight, double screenWidth) {
    return Container(
      height: screenHeight * 0.12,
      padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.05, vertical: 16),
      child: Row(
        children: [
          Expanded(child: _buildHeaderText(screenWidth)),
          _buildWishlistButton(),
        ],
      ),
    );
  }

  Widget _buildHeaderText(double screenWidth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'Florify',
          style: TextStyle(
            fontSize: screenWidth * 0.07,
            fontWeight: FontWeight.bold,
            color: Colors.white,
            fontStyle: FontStyle.italic,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Koleksi Bunga Terbaik',
          style: TextStyle(
            fontSize: screenWidth * 0.035,
            color: Colors.white70,
          ),
        ),
      ],
    );
  }

  Widget _buildWishlistButton() {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.2),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        children: [
          IconButton(
            icon: const Icon(Icons.favorite_outline_rounded, color: Colors.white, size: 24),
            onPressed: () {
              Navigator.pushNamed(context, '/wishlist');
              _showSnackBarWithIcon(
                'Wishlist opened',
                const Icon(Icons.favorite, color: Colors.white),
                const Color(0xFFE91E63),
              );
            },
          ),
          if (_wishlistCount > 0)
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
                  _wishlistCount.toString(),
                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildContent(double screenHeight, double screenWidth) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(30),
          topRight: Radius.circular(30),
        ),
      ),
      child: RefreshIndicator(
        onRefresh: _fetchData,
        color: const Color(0xFFE91E63),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: AnimatedBuilder(
            animation: _animationController,
            builder: (context, child) {
              return FadeTransition(
                opacity: _fadeAnimation,
                child: ScaleTransition(
                  scale: _scaleAnimation,
                  child: Padding(
                    padding: EdgeInsets.all(screenWidth * 0.05),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(height: screenHeight * 0.01),
                        _buildWelcomeBanner(screenWidth, screenHeight),
                        SizedBox(height: screenHeight * 0.03),
                        _buildCategorySection(screenWidth, screenHeight),
                        SizedBox(height: screenHeight * 0.03),
                        _buildProductSection(screenWidth, screenHeight),
                        SizedBox(height: screenHeight * 0.02),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildWelcomeBanner(double screenWidth, double screenHeight) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(screenWidth * 0.06),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFB6C1), Color(0xFFE91E63)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(25),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Selamat Datang! 🌸',
            style: TextStyle(
              fontSize: screenWidth * 0.06,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          SizedBox(height: screenHeight * 0.01),
          Text(
            'Temukan bunga indah untuk setiap momen spesial',
            style: TextStyle(
              fontSize: screenWidth * 0.04,
              color: Colors.white70,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategorySection(double screenWidth, double screenHeight) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Kategori',
              style: TextStyle(
                fontSize: screenWidth * 0.05,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF2E2E2E),
              ),
            ),
            TextButton(
              onPressed: () {},
              style: TextButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              child: Text(
                'Lihat Semua',
                style: TextStyle(
                  color: const Color(0xFFE91E63),
                  fontWeight: FontWeight.w600,
                  fontSize: screenWidth * 0.035,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: screenHeight * 0.02),
        _isLoading
            ? _buildCategoryShimmer(screenWidth)
            : _error != null
                ? _buildErrorWidget('Error loading categories: $_error')
                : _categories.isEmpty
                    ? _buildEmptyWidget('No categories available')
                    : _buildCategoriesGrid(screenWidth),
      ],
    );
  }

  Widget _buildProductSection(double screenWidth, double screenHeight) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _categoryName ?? 'Produk',
              style: TextStyle(
                fontSize: screenWidth * 0.05,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF2E2E2E),
              ),
            ),
            TextButton(
              onPressed: () {},
              style: TextButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              child: Text(
                'Lihat Semua',
                style: TextStyle(
                  color: const Color(0xFFE91E63),
                  fontWeight: FontWeight.w600,
                  fontSize: screenWidth * 0.035,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: screenHeight * 0.015),
        _isLoading
            ? _buildProductShimmer(screenWidth)
            : _error != null
                ? _buildErrorWidget('Error loading products: $_error')
                : _products.isEmpty
                    ? _buildEmptyWidget('No products available')
                    : _buildProductsGrid(screenWidth),
      ],
    );
  }

  Widget _buildCategoriesGrid(double screenWidth) {
    final itemSize = (screenWidth - (screenWidth * 0.1) - 32) / 3;

    return SizedBox(
      height: itemSize * 1.4,
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          childAspectRatio: 1.0 / 1.4,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
        ),
        itemCount: _categories.length > 6 ? 6 : _categories.length,
        itemBuilder: (context, index) {
          final category = _categories[index];
          final categoryName = (category['name'] as String?)?.trim() ?? '';
          final categoryNameLower = categoryName.toLowerCase();

          return GestureDetector(
            onTap: () => _handleCategoryTap(category, categoryNameLower),
            child: _buildCategoryItem(category, categoryName, itemSize, screenWidth),
          );
        },
      ),
    );
  }

  void _handleCategoryTap(Map<String, dynamic> category, String categoryNameLower) {
    try {
      switch (categoryNameLower) {
        case 'bahagia':
          Navigator.pushNamed(context, '/bahagia').then((_) => _fetchData());
          break;
        case 'romantis':
          Navigator.pushNamed(context, '/romantis').then((_) => _fetchData());
          break;
        case 'semangat':
          Navigator.pushNamed(context, '/semangat').then((_) => _fetchData());
          break;
        default:
          setState(() {
            _categoryName = category['name'] as String?;
            _moodCategoryId = category['id'] as String?;
          });
          _fetchData();
      }
    } catch (e) {
      _showSnackBar('Navigation error: $e', Colors.red);
    }
  }

  Widget _buildCategoryItem(Map<String, dynamic> category, String categoryName, double itemSize, double screenWidth) {
    return Container(
      decoration: BoxDecoration(
        gradient: _moodCategoryId == category['id']
            ? const LinearGradient(
                colors: [Color(0xFFFFB6C1), Color(0xFFE91E63)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        color: _moodCategoryId == category['id'] ? null : Colors.grey[50],
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: itemSize * 0.8,
            height: itemSize * 0.8,
            decoration: BoxDecoration(
              color: _moodCategoryId == category['id'] ? Colors.white.withOpacity(0.3) : Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: _buildCategoryImage(category, itemSize),
            ),
          ),
          SizedBox(height: itemSize * 0.1),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 8,
            ),
            child: Text(
              categoryName,
              style: TextStyle(
                fontSize: screenWidth * 0.035,
                fontWeight: FontWeight.w600,
                color: _moodCategoryId == category['id'] ? Colors.white : const Color(0xFF2E2E2E),
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryImage(Map<String, dynamic> category, double itemSize) {
    return category['image'] != null && category['image'].toString().isNotEmpty
        ? Image.network(
            category['image'],
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => _buildPlaceholderIcon(itemSize),
          )
        : _buildPlaceholderIcon(itemSize);
  }

  Widget _buildPlaceholderIcon(double itemSize) {
    return Container(
      color: Colors.grey[100],
      child: Icon(
        Icons.local_florist_rounded,
        color: _moodCategoryId == null ? const Color(0xFFE91E63) : Colors.white,
        size: itemSize * 0.4,
      ),
    );
  }

  Widget _buildProductsGrid(double screenWidth) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.65,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
      ),
      itemCount: _products.length,
      itemBuilder: (context, index) {
        final product = _products[index];
        return PerfectProductCard(
          productName: product['name'] ?? 'Unnamed Product',
          price: 'Rp ${(product['price'] as num?)?.toStringAsFixed(0) ?? '0'}',
          image: product['image'] ?? '',
          product: product,
          onWishlistTap: _addToWishlist,
          onCartTap: () => _addToCart(product),
          screenWidth: screenWidth,
          onTap: () => Navigator.pushNamed(
            context,
            '/product_detail',
            arguments: product['id']?.toString() ?? '',
          ),
        );
      },
    );
  }

  Widget _buildBottomNavBar() {
    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFB6C1), Color(0xFFE91E63)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 20,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: BottomNavigationBar(
          currentIndex: _selectedIndex,
          onTap: _onItemTapped,
          backgroundColor: Colors.transparent,
          selectedItemColor: Colors.white,
          unselectedItemColor: Colors.white60,
          type: BottomNavigationBarType.fixed,
          elevation: 0,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
          unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12),
          items: [
            _buildNavItem(Icons.home_rounded, Icons.home_outlined, 'Home', 0),
            _buildNavItem(Icons.shopping_cart_rounded, Icons.shopping_cart_outlined, 'Cart', 1),
            _buildNavItem(Icons.history_rounded, Icons.history_outlined, 'History', 2),
            _buildNavItem(Icons.person_rounded, Icons.person_outline, 'Profile', 3),
          ],
        ),
      ),
    );
  }

  BottomNavigationBarItem _buildNavItem(IconData selectedIcon, IconData unselectedIcon, String label, int index) {
    return BottomNavigationBarItem(
      icon: Stack(
        children: [
          Container(
            padding: EdgeInsets.all(_selectedIndex == index ? 8 : 4),
            decoration: BoxDecoration(
              color: _selectedIndex == index ? Colors.white.withOpacity(0.2) : Colors.transparent,
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(
              _selectedIndex == index ? selectedIcon : unselectedIcon,
              size: _selectedIndex == index ? 28 : 24,
            ),
          ),
          if (index == 1 && _cartQuantity > 0)
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                child: Text(
                  _cartQuantity.toString(),
                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
        ],
      ),
      label: label,
    );
  }

  Widget _buildCategoryShimmer(double screenWidth) {
    final itemSize = (screenWidth - (screenWidth * 0.1) - 32) / 3;
    return SizedBox(
      height: itemSize * 1.2,
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          childAspectRatio: 1.0 / 1.2,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
        ),
        itemCount: 6,
        itemBuilder: (context, index) => Container(
          decoration: BoxDecoration(
            color: Colors.grey[50],
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      ),
    );
  }

  Widget _buildProductShimmer(double screenWidth) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.65,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
      ),
      itemCount: 4,
      itemBuilder: (context, index) => Container(
        decoration: BoxDecoration(
          color: Colors.grey[50],
          borderRadius: BorderRadius.circular(25),
        ),
      ),
    );
  }

  Widget _buildErrorWidget(String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline_rounded, color: Colors.grey[400], size: 48),
          const SizedBox(height: 16),
          Text(
            message,
            style: TextStyle(color: Colors.grey[600], fontSize: 14),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _fetchData,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE91E63),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
            child: const Text('Try Again'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyWidget(String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_outlined, color: Colors.grey[400], size: 48),
          const SizedBox(height: 16),
          Text(
            message,
            style: TextStyle(color: Colors.grey[600], fontSize: 14),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }
}

/// Product card widget with wishlist and cart functionality
class PerfectProductCard extends StatefulWidget {
  final String productName;
  final String price;
  final String image;
  final VoidCallback onCartTap;
  final Function(Map<String, dynamic>) onWishlistTap;
  final double screenWidth;
  final Map<String, dynamic> product;
  final VoidCallback? onTap;

  const PerfectProductCard({
    super.key,
    required this.productName,
    required this.price,
    required this.image,
    required this.onWishlistTap,
    required this.onCartTap,
    required this.screenWidth,
    required this.product,
    this.onTap,
  });

  @override
  State<PerfectProductCard> createState() => _PerfectProductCardState();
}

class _PerfectProductCardState extends State<PerfectProductCard> with SingleTickerProviderStateMixin {
  late AnimationController _hoverController;
  late Animation<double> _scaleAnimation;
  bool _isWishlisted = false;
  final _supabase = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _hoverController = AnimationController(
      duration: const Duration(milliseconds: 150),
      vsync: this,
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.98).animate(
      CurvedAnimation(parent: _hoverController, curve: Curves.easeInOut),
    );
    _checkWishlistStatus();
  }

  Future<void> _checkWishlistStatus() async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return;

      final productId = widget.product['id'];
      final existingWishlistItem = await _supabase
          .from('wishlists')
          .select('id')
          .eq('user_id', userId)
          .eq('product_id', productId)
          .maybeSingle();

      if (mounted) {
        setState(() => _isWishlisted = existingWishlistItem != null);
      }
    } catch (e) {
      debugPrint('Error checking wishlist status: $e');
    }
  }

  @override
  void dispose() {
    _hoverController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: (_) => _hoverController.forward(),
      onTapUp: (_) => _hoverController.reverse(),
      onTapCancel: () => _hoverController.reverse(),
      child: AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) {
          return Transform.scale(
            scale: _scaleAnimation.value,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(25),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.06),
                    blurRadius: 12,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 6,
                    child: _buildProductImage(),
                  ),
                  Expanded(
                    flex: 5,
                    child: _buildProductDetails(),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildProductImage() {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(25),
            topRight: Radius.circular(25),
          ),
          child: Container(
            width: double.infinity,
            height: double.infinity,
            color: Colors.grey[50],
            child: widget.image.isNotEmpty
                ? Image.network(
                    widget.image,
                    width: double.infinity,
                    height: double.infinity,
                    fit: BoxFit.cover,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return const Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFFE91E63),
                          strokeWidth: 2,
                        ),
                      );
                    },
                    errorBuilder: (context, error, stackTrace) {
                      return const Center(
                        child: Icon(Icons.local_florist_rounded, size: 40, color: Color(0xFFE91E63)),
                      );
                    },
                  )
                : const Center(
                    child: Icon(Icons.local_florist_rounded, size: 40, color: Color(0xFFE91E63)),
                  ),
          ),
        ),
        Positioned(
          top: 12,
          right: 12,
          child: _buildWishlistButton(),
        ),
      ],
    );
  }

  Widget _buildWishlistButton() {
    return GestureDetector(
      onTap: () {
        widget.onWishlistTap(widget.product);
        setState(() => _isWishlisted = !_isWishlisted);
      },
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Stack(
          children: [
            Center(
              child: Icon(
                _isWishlisted ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                size: 20,
                color: _isWishlisted ? Colors.red : Colors.black,
              ),
            ),
            if (_isWishlisted)
              const Positioned(
                right: 0,
                top: 0,
                child: Icon(Icons.circle, size: 8, color: Colors.red),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductDetails() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.productName,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1A1A1A),
              height: 1.3,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            widget.price,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Color(0xFFE91E63),
            ),
          ),
          const Spacer(),
          GestureDetector(
            onTap: widget.onCartTap,
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFFB6C1), Color(0xFFE91E63)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Color(0xFFE91E63).withOpacity(0.2),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Center(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.shopping_cart_rounded, size: 18, color: Colors.white),
                    SizedBox(width: 8),
                    Text(
                      'Add to Cart',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}