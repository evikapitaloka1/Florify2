import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';

import 'dashboard.dart';
import 'history.dart';
// import 'pembayaran.dart'; // Hapus atau komen out import PaymentPage
import 'order_confirmation.dart';
// Pastikan file order_confirmation.dart berisi deklarasi OrderConfirmationPage dan path-nya benar

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({super.key});

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  final _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _cartItems = [];
  double _totalAmount = 0.0;
  bool _isLoading = true;
  String? _error;
  String? _userAddress;
  String? _userPhone;

  final TextEditingController _shippingAddressController = TextEditingController();
  final TextEditingController _phoneNumberController = TextEditingController();

  String _selectedPaymentMethod = 'COD';
  String _selectedShippingMethod = 'Standard';

  @override
  void initState() {
    super.initState();
    _fetchCartAndUserData();
  }

  @override
  void dispose() {
    _shippingAddressController.dispose();
    _phoneNumberController.dispose();
    super.dispose();
  }

  Future<void> _fetchCartAndUserData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) {
        if (mounted) {
          setState(() {
            _error = 'Anda harus login untuk melanjutkan checkout.';
            _isLoading = false;
          });
        }
        return;
      }

      final cartResponse = await _supabase
          .from('carts')
          .select('id, quantity, product_id, products(id, name, price, image)')
          .eq('user_id', userId);

      _cartItems = cartResponse.map((item) {
        final product = item['products'] as Map<String, dynamic>;
        final quantity = item['quantity'] as int;
        final price = (product['price'] as num).toDouble();
        return {
          'cart_id': item['id'],
          'product_id': product['id'],
          'product_name': product['name'],
          'quantity': quantity,
          'price_per_item': price,
          'subtotal': quantity * price,
          'image': product['image'],
        };
      }).toList();

      _totalAmount = _cartItems.fold(0.0, (sum, item) => sum + (item['subtotal'] as double));

      final userProfile = await _supabase
          .from('users')
          .select('address, phone')
          .eq('id', userId)
          .maybeSingle();

      if (userProfile != null) {
        _userAddress = userProfile['address'] as String?;
        _userPhone = userProfile['phone'] as String?;
        _shippingAddressController.text = _userAddress ?? '';
        _phoneNumberController.text = _userPhone ?? '';
      } else {
        _userAddress = 'Alamat belum diatur';
        _userPhone = 'Nomor telepon belum diatur';
      }

      setState(() {
        _isLoading = false;
      });
    } catch (e) {
      print('Error fetching cart or user data: $e');
      setState(() {
        _error = 'Gagal memuat data keranjang atau pengguna: ${e.toString()}';
        _isLoading = false;
      });
    }
  }

  // Fungsi _placeOrder yang sekarang langsung memproses pesanan dan mengarah ke halaman konfirmasi
  Future<void> _placeOrder() async {
    if (_cartItems.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Keranjang Anda kosong!'), backgroundColor: Colors.orange),
        );
      }
      return;
    }

    if (_shippingAddressController.text.trim().isEmpty || _phoneNumberController.text.trim().isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Alamat pengiriman dan nomor telepon harus diisi.'), backgroundColor: Colors.orange),
        );
      }
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) {
        throw 'Pengguna tidak login.';
      }

      // Tentukan status awal berdasarkan metode pembayaran
      String paymentStatus = 'awaiting_payment'; // Default: menunggu pembayaran
      String orderStatus = 'pending'; // Default: pending

      if (_selectedPaymentMethod == 'COD') {
        paymentStatus = 'pending_cod_confirmation'; // Menunggu konfirmasi COD
      } else if (_selectedPaymentMethod == 'Bank Transfer' || _selectedPaymentMethod == 'E-Wallet') {
        paymentStatus = 'awaiting_payment_proof'; // Menunggu bukti transfer
      }

      // 1. Buat entri baru di tabel 'orders'
      final newOrder = await _supabase.from('orders').insert({
        'user_id': userId,
        'total_amount': _totalAmount,
        'status': orderStatus,
        'shipping_address': _shippingAddressController.text.trim(),
        'payment_status': paymentStatus,
        'payment_method': _selectedPaymentMethod,
        'shipping_method': _selectedShippingMethod,
      }).select('id').single();

      final orderId = newOrder['id'];

      // 2. Tambahkan setiap item dari keranjang ke tabel 'order_items'
      final List<Map<String, dynamic>> itemsToInsert = _cartItems.map((item) {
        return {
          'order_id': orderId,
          'product_id': item['product_id'],
          'quantity': item['quantity'],
          'price': item['price_per_item'],
        };
      }).toList();

      await _supabase.from('order_items').insert(itemsToInsert);

      // 3. Hapus item dari keranjang setelah berhasil membuat pesanan
      final List<String> cartItemIdsToDelete = _cartItems.map((item) => item['cart_id'].toString()).toList();
      await _supabase.from('carts').delete().inFilter('id', cartItemIdsToDelete);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.white),
                const SizedBox(width: 8),
                Text('Pesanan Anda (ID: ${orderId.substring(0, 8)}...) berhasil dibuat!'),
              ],
            ),
            backgroundColor: const Color(0xFFE91E63),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
        // Langsung navigasi ke halaman konfirmasi pesanan
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => OrderConfirmationPage(
              orderId: orderId,
              totalAmount: _totalAmount,
              paymentMethod: _selectedPaymentMethod,
              shippingAddress: _shippingAddressController.text.trim(),
              userPhone: _phoneNumberController.text.trim(),
            ),
          ),
        );
      }
    } catch (e) {
      print('Error placing order: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(child: Text('Gagal membuat pesanan: ${e.toString()}')),
              ],
            ),
            backgroundColor: const Color(0xFFFF5722),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Checkout',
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
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.error_outline, size: 60, color: Colors.red.shade400),
                        const SizedBox(height: 16),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 16, color: Colors.grey.shade700),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _fetchCartAndUserData,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFE91E63),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                          ),
                          child: const Text('Coba Lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : _cartItems.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.shopping_cart_outlined, size: 60, color: Colors.grey.shade400),
                            const SizedBox(height: 16),
                            const Text(
                              'Keranjang Anda kosong! Silakan tambahkan produk.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 16, color: Colors.grey),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: () {
                                Navigator.pushReplacementNamed(context, '/dashboard');
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFE91E63),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                              ),
                              child: const Text('Belanja Sekarang'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildSectionTitle('Detail Pesanan'),
                          const SizedBox(height: 16),
                          ..._cartItems.map((item) => _buildCartItemCard(item)),
                          const SizedBox(height: 24),
                          _buildOrderSummary(),
                          const SizedBox(height: 24),

                          _buildSectionTitle('Alamat Pengiriman'),
                          const SizedBox(height: 16),
                          _buildTextField(
                            controller: _shippingAddressController,
                            label: 'Alamat Lengkap',
                            icon: Icons.location_on_outlined,
                            maxLines: 3,
                            validator: (value) => value!.isEmpty ? 'Alamat tidak boleh kosong' : null,
                          ),
                          const SizedBox(height: 16),
                          _buildTextField(
                            controller: _phoneNumberController,
                            label: 'Nomor Telepon',
                            icon: Icons.phone_outlined,
                            keyboardType: TextInputType.phone,
                            validator: (value) => value!.isEmpty ? 'Nomor telepon tidak boleh kosong' : null,
                          ),
                          const SizedBox(height: 24),

                          _buildSectionTitle('Metode Pembayaran'),
                          const SizedBox(height: 16),
                          _buildPaymentMethodSelection(),
                          const SizedBox(height: 24),

                          _buildSectionTitle('Metode Pengiriman'),
                          const SizedBox(height: 16),
                          _buildShippingMethodSelection(),
                          const SizedBox(height: 32),

                          _buildCheckoutButton(), // Pemanggilan fungsi _buildCheckoutButton
                        ],
                      ),
                    ),
    );
  }

  Widget _buildCheckoutButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: _isLoading ? null : _placeOrder,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFE91E63),
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 18),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        child: _isLoading
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.5,
                ),
              )
            : const Text('Buat Pesanan'),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.bold,
        color: Color(0xFF2E2E2E),
      ),
    );
  }

  Widget _buildCartItemCard(Map<String, dynamic> item) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: item['image'] != null && item['image'].toString().isNotEmpty
                  ? Image.network(
                      item['image'] as String,
                      width: 80,
                      height: 80,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => Container(
                        width: 80, height: 80, color: Colors.grey[200],
                        child: const Icon(Icons.image, color: Colors.grey),
                      ),
                    )
                  : Container(
                      width: 80, height: 80, color: Colors.grey[200],
                      child: const Icon(Icons.image, color: Colors.grey),
                    ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item['product_name'] as String,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2E2E2E),
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${item['quantity']} x ${NumberFormat.currency(locale: 'id', symbol: 'Rp ', decimalDigits: 0).format(item['price_per_item'])}',
                    style: const TextStyle(
                      fontSize: 14,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.bottomRight,
                    child: Text(
                      NumberFormat.currency(locale: 'id', symbol: 'Rp ', decimalDigits: 0).format(item['subtotal']),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFE91E63),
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

  Widget _buildOrderSummary() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.pink.shade50,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFFFB6C1), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSummaryRow('Total Item', '${_cartItems.length} item'),
          const SizedBox(height: 8),
          _buildSummaryRow(
            'Total Harga',
            NumberFormat.currency(locale: 'id', symbol: 'Rp ', decimalDigits: 0).format(_totalAmount),
            isBold: true,
            textColor: const Color(0xFFE91E63),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value, {bool isBold = false, Color? textColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 16,
            color: Colors.grey.shade700,
            fontWeight: isBold ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            color: textColor ?? Colors.black87,
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool obscureText = false,
    Widget? suffixIcon,
    TextInputType? keyboardType,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      maxLines: maxLines,
      validator: validator,
      style: const TextStyle(
        fontSize: 16,
        color: Color(0xFF2E2E2E),
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(
          color: Color(0xFF757575),
          fontSize: 16,
        ),
        prefixIcon: Icon(
          icon,
          color: const Color(0xFFE91E63),
          size: 22,
        ),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: const Color(0xFFFAFAFA),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(
            color: Color(0xFFE0E0E0),
            width: 1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(
            color: Color(0xFFE91E63),
            width: 2,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(
            color: Color(0xFFFF5722),
            width: 1,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(
            color: Color(0xFFFF5722),
            width: 2,
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
      ),
    );
  }

  Widget _buildPaymentMethodSelection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildRadioTile('COD (Cash on Delivery)', 'COD'),
        _buildRadioTile('Transfer Bank', 'Bank Transfer'),
        _buildRadioTile('E-Wallet', 'E-wallet'),
      ],
    );
  }

  Widget _buildShippingMethodSelection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildRadioTile('Standard (3-5 Hari Kerja)', 'Standard'),
        _buildRadioTile('Express (1-2 Hari Kerja)', 'Express'),
      ],
    );
  }

  Widget _buildRadioTile(String title, String value) {
    bool isSelectedPayment = _selectedPaymentMethod == value;
    bool isSelectedShipping = _selectedShippingMethod == value;
    bool isAnySelected = isSelectedPayment || isSelectedShipping;

    return Card(
      elevation: isAnySelected ? 4 : 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: isAnySelected
            ? const BorderSide(color: Color(0xFFE91E63), width: 2)
            : BorderSide.none,
      ),
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () {
          setState(() {
            if (value == 'COD' || value == 'Bank Transfer' || value == 'E-wallet') {
              _selectedPaymentMethod = value;
            } else {
              _selectedShippingMethod = value;
            }
          });
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Radio<String>(
                value: value,
                groupValue: (value == 'COD' || value == 'Bank Transfer' || value == 'E-wallet')
                    ? _selectedPaymentMethod
                    : _selectedShippingMethod,
                onChanged: (String? newValue) {
                  setState(() {
                    if (value == 'COD' || value == 'Bank Transfer' || value == 'E-wallet') {
                      _selectedPaymentMethod = newValue!;
                    } else {
                      _selectedShippingMethod = newValue!;
                    }
                  });
                },
                activeColor: const Color(0xFFE91E63),
              ),
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: isAnySelected ? FontWeight.bold : FontWeight.normal,
                  color: isAnySelected ? const Color(0xFFE91E63) : Colors.black87,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}