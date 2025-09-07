import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'order_confirmation.dart'; // Pastikan file ini ada di proyek Anda

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> with TickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _orders = [];
  bool _isLoading = true;
  String? _error;

  int _selectedIndex = 2; // Set index default ke 2 untuk tab 'History'
  int _cartQuantity = 0; // Dummy value, Anda bisa mengupdate ini dari state keranjang global jika ada

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _fetchOrders();

    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    ));

    _scaleAnimation = Tween<double>(
      begin: 0.95,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutCubic,
    ));

    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _fetchOrders() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) {
        if (mounted) {
          setState(() {
            _error = 'Anda harus login untuk melihat riwayat pesanan.';
            _isLoading = false;
          });
        }
        return;
      }

      final response = await _supabase
          .from('orders')
          .select('id, total_amount, status, payment_status, created_at, shipping_method, payment_method, shipping_address, user_phone')
          .eq('user_id', userId)
          .order('created_at', ascending: false);

      setState(() {
        _orders = response as List<Map<String, dynamic>>;
        _isLoading = false;
      });
    } catch (e) {
      print('Error fetching orders: $e');
      setState(() {
        _error = 'Gagal memuat riwayat pesanan: ${e.toString()}';
        _isLoading = false;
      });
    }
  }

  Color _getStatusColor(String? status) {
    switch (status?.toLowerCase()) {
      case 'completed':
      case 'paid':
      case 'confirmed':
        return Colors.green.shade700;
      case 'processing':
      case 'awaiting_transfer':
      case 'awaiting_e_wallet_confirmation':
      case 'proof_uploaded':
        return Colors.blue.shade700;
      case 'pending':
      case 'awaiting_payment':
      case 'pending_cod_confirmation':
        return Colors.orange.shade700;
      case 'cancelled':
      case 'failed':
      case 'refunded':
        return Colors.red.shade700;
      default:
        return Colors.grey.shade700;
    }
  }

  void _viewOrderDetails(Map<String, dynamic> order) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => OrderConfirmationPage(
          orderId: order['id'] as String,
          totalAmount: (order['total_amount'] as num).toDouble(),
          paymentMethod: order['payment_method'] as String? ?? 'N/A',
          shippingAddress: order['shipping_address'] as String? ?? 'Alamat tidak tersedia',
          userPhone: order['user_phone'] as String? ?? 'Nomor telepon tidak tersedia',
        ),
      ),
    ).then((_) {
      _fetchOrders(); // Refresh riwayat pesanan ketika kembali dari halaman detail
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Riwayat Pesanan',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFFE91E63),
        iconTheme: const IconThemeData(color: Colors.white),
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFFFFB6C1), Color(0xFFE91E63)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFE91E63)))
          : _error != null
              ? Center(
                  child: _buildErrorWidget(_error!),
                )
              : _orders.isEmpty
                  ? Center(
                      child: _buildEmptyWidget('Anda belum memiliki riwayat pesanan.'),
                    )
                  : RefreshIndicator(
                      onRefresh: _fetchOrders,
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
                                  padding: const EdgeInsets.all(16.0),
                                  child: Column(
                                    children: _orders.map((order) {
                                      return OrderCard(
                                        order: order,
                                        onTap: () => _viewOrderDetails(order),
                                        getStatusColor: _getStatusColor,
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
      // --- BOTTOM NAVIGATION BAR DITAMBAHKAN DI SINI ---
      bottomNavigationBar: _buildBottomNavBar(),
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
          // Badge untuk Cart di BottomNavBar (hanya jika index 1 dan _cartQuantity > 0)
          if (index == 1 && _cartQuantity > 0)
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                ),
                constraints: const BoxConstraints(
                  minWidth: 16,
                  minHeight: 16,
                ),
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
      label: label,
    );
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
    // Add navigation logic here if needed
    switch (index) {
      case 0:
        Navigator.pushReplacementNamed(context, '/dashboard'); // Navigasi ke Home
        break;
      case 1:
        Navigator.pushReplacementNamed(context, '/cart'); // Navigasi ke Cart
        break;
      case 2:
        // Already on history page, do nothing
        break;
      case 3:
        Navigator.pushReplacementNamed(context, '/profile'); // Navigasi ke Profile
        break;
    }
  }

  Widget _buildBottomNavBar() {
    return Container(
      margin: const EdgeInsets.all(16), // Margin for a floating effect
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFB6C1), Color(0xFFE91E63)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.circular(30), // Rounded corners
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 20,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect( // Clip to apply border radius to inner content
        borderRadius: BorderRadius.circular(30),
        child: BottomNavigationBar(
          currentIndex: _selectedIndex,
          onTap: _onItemTapped,
          backgroundColor: Colors.transparent, // Make background transparent for gradient
          selectedItemColor: Colors.white, // Selected icon/text color
          unselectedItemColor: Colors.white60, // Unselected icon/text color
          type: BottomNavigationBarType.fixed, // Ensures all items are visible
          elevation: 0, // No default shadow
          selectedLabelStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
          unselectedLabelStyle: const TextStyle(
            fontWeight: FontWeight.w500,
            fontSize: 12,
          ),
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

  Widget _buildErrorWidget(String message) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.error_outline_rounded,
          color: Colors.red[300],
          size: 48,
        ),
        const SizedBox(height: 16),
        Text(
          message,
          style: TextStyle(
            color: Colors.red[700],
            fontSize: 14,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: _fetchOrders,
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFE91E63),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          child: const Text('Coba Lagi'),
        ),
      ],
    );
  }

  Widget _buildEmptyWidget(String message) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.history_toggle_off_rounded,
          color: Colors.grey[400],
          size: 48,
        ),
        const SizedBox(height: 16),
        Text(
          message,
          style: TextStyle(
            color: Colors.grey[600],
            fontSize: 14,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () {
            Navigator.pushReplacementNamed(context, '/home'); // Navigasi ke Home
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFE91E63),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          child: const Text('Mulai Belanja'),
        ),
      ],
    );
  }
}

class OrderCard extends StatelessWidget {
  final Map<String, dynamic> order;
  final VoidCallback onTap;
  final Function(String?) getStatusColor;

  const OrderCard({
    super.key,
    required this.order,
    required this.onTap,
    required this.getStatusColor,
  });

  @override
  Widget build(BuildContext context) {
    final orderDateString = order['created_at'] as String?;
    final formattedDate = orderDateString != null
        ? DateFormat('dd MMMM yyyy, HH:mm').format(DateTime.parse(orderDateString))
        : 'Tanggal tidak tersedia';

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      elevation: 4,
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Order ID: ${(order['id'] as String? ?? 'N/A').substring(0, 8)}...',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  Text(
                    formattedDate,
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Total: ${NumberFormat.currency(locale: 'id', symbol: 'Rp ', decimalDigits: 0).format((order['total_amount'] as num?)?.toDouble() ?? 0.0)}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: Color(0xFFE91E63),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Status: ${order['status'] as String? ?? 'N/A'}',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: getStatusColor(order['status'] as String?),
                    ),
                  ),
                  Text(
                    'Pembayaran: ${order['payment_status'] as String? ?? 'N/A'}',
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 13,
                      color: getStatusColor(order['payment_status'] as String?),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Pengiriman: ${order['shipping_method'] as String? ?? 'N/A'}',
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: 13,
                  color: Colors.grey[700],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}