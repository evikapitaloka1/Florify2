import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart'; // Pastikan package intl sudah ditambahkan di pubspec.yaml
import 'package:image_picker/image_picker.dart'; // Pastikan package image_picker sudah ditambahkan
import 'dart:io'; // Digunakan untuk tipe File
import 'package:qr_flutter/qr_flutter.dart'; // Pastikan package qr_flutter sudah ditambahkan
import 'package:cached_network_image/cached_network_image.dart'; // Pastikan package cached_network_image sudah ditambahkan
import 'package:url_launcher/url_launcher.dart'; // Pastikan package url_launcher sudah ditambahkan


// Import halaman-halaman yang mungkin akan dituju setelah konfirmasi
import 'history.dart'; // Pastikan path ke history.dart sudah benar

class OrderConfirmationPage extends StatefulWidget {
  final String orderId;
  final double totalAmount;
  final String paymentMethod;
  final String shippingAddress;
  final String userPhone;

  const OrderConfirmationPage({
    super.key,
    required this.orderId,
    required this.totalAmount,
    required this.paymentMethod,
    required this.shippingAddress,
    required this.userPhone,
  });

  @override
  State<OrderConfirmationPage> createState() => _OrderConfirmationPageState();
}

class _OrderConfirmationPageState extends State<OrderConfirmationPage> {
  final _supabase = Supabase.instance.client;
  File? _pickedImage;
  bool _isUploading = false;
  String? _uploadError;
  String? _paymentProofUrl; // URL bukti pembayaran yang sudah diupload (jika ada)

  // Data detail pesanan dari DB (untuk memastikan informasi terbaru, terutama status)
  Map<String, dynamic>? _orderDetails;
  bool _isLoadingOrderDetails = true;
  String? _orderDetailsError;

  @override
  void initState() {
    super.initState();
    _fetchOrderDetails();
  }

  Future<void> _fetchOrderDetails() async {
    setState(() {
      _isLoadingOrderDetails = true;
      _orderDetailsError = null;
    });

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) {
        if (mounted) {
          setState(() {
            _orderDetailsError = 'Anda harus login untuk melihat detail pesanan.';
            _isLoadingOrderDetails = false;
          });
        }
        return;
      }

      // Pastikan relasi 'orders' dan 'order_items' sudah benar di Supabase Dashboard
      // dan juga relasi 'order_items' dan 'products'
      final response = await _supabase
          .from('orders')
          .select('*, order_items(id, quantity, price, products(name, image))') // Join dengan order_items dan products
          .eq('id', widget.orderId)
          .single(); // Menggunakan single karena kita hanya mengambil 1 order

      setState(() {
        _orderDetails = response;
        _isLoadingOrderDetails = false;
        _paymentProofUrl = response['payment_proof_url'] as String?; // Ambil URL bukti pembayaran jika sudah ada
      });
    } catch (e) {
      print('Error fetching order details: $e');
      if (mounted) {
        setState(() {
          _orderDetailsError = 'Gagal memuat detail pesanan: ${e.toString()}';
          _isLoadingOrderDetails = false;
        });
      }
    }
  }

  Future<void> _pickAndUploadImage() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);

    if (pickedFile == null) return; // User membatalkan pemilihan gambar

    setState(() {
      _pickedImage = File(pickedFile.path); // Menggunakan dart:io.File
      _isUploading = true;
      _uploadError = null;
    });

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) {
        throw 'Pengguna tidak login.';
      }

      // Pastikan bucket 'payment-proofs' sudah dibuat di Supabase Storage Anda
      // dan RLS-nya mengizinkan INSERT/UPLOAD untuk authenticated users
      final String fileName = '${userId}/${widget.orderId}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final String path = fileName; // Path di dalam bucket

      final fileUploadResponse = await _supabase.storage.from('payment-proofs').upload(
            path,
            _pickedImage!,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );

      // Setelah berhasil upload, dapatkan URL publik
      final publicUrl = _supabase.storage.from('payment-proofs').getPublicUrl(path);

      if (publicUrl != null && publicUrl.isNotEmpty) {
        // Update URL bukti pembayaran di tabel 'orders'
        await _supabase.from('orders').update({
          'payment_proof_url': publicUrl,
          'payment_status': 'proof_uploaded', // Ubah status pembayaran
        }).eq('id', widget.orderId);

        if (mounted) {
          setState(() {
            _paymentProofUrl = publicUrl;
            _isUploading = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Bukti pembayaran berhasil diunggah!'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        throw 'Gagal mendapatkan URL publik untuk bukti pembayaran.';
      }
    } catch (e) {
      print('Error uploading payment proof: $e');
      if (mounted) {
        setState(() {
          _uploadError = 'Gagal mengupload bukti: ${e.toString()}';
          _isUploading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal upload bukti: ${e.toString()}'), backgroundColor: Colors.red),
        );
      }
    }
  }

  // Fungsi untuk menampilkan instruksi pembayaran berdasarkan metode
  Widget _buildPaymentInstructions() {
    switch (widget.paymentMethod) {
      case 'Bank Transfer':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Silakan transfer ke rekening berikut:', style: TextStyle(fontSize: 15)),
            const SizedBox(height: 8),
            _buildInfoRow('Nama Bank', 'Bank Florify (BFL)'),
            _buildInfoRow('Nomor Rekening', '123-456-7890'), // <<< Ganti dengan nomor rekening Anda
            _buildInfoRow('Nama Penerima', 'PT Florify Sentosa'),
            const SizedBox(height: 16),
            const Text('Upload bukti transfer Anda di bawah ini.', style: TextStyle(fontSize: 15)),
          ],
        );
      case 'E-Wallet':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Lakukan pembayaran ke E-Wallet berikut:', style: TextStyle(fontSize: 15)),
            const SizedBox(height: 8),
            _buildInfoRow('Penyedia', 'Floripay'), // <<< Ganti dengan penyedia E-Wallet Anda
            _buildInfoRow('Nomor E-Wallet', '0812-3456-7890'), // <<< Ganti dengan nomor E-Wallet Anda
            const SizedBox(height: 16),
            const Text('Upload bukti pembayaran E-Wallet Anda di bawah ini.', style: TextStyle(fontSize: 15)),
          ],
        );
      case 'COD':
        return const Text(
          'Pembayaran akan dilakukan saat pesanan tiba di alamat Anda. Mohon siapkan uang tunai sesuai jumlah total.',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: Colors.green),
        );
      default:
        return const Text('Instruksi pembayaran tidak tersedia.');
    }
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120, // Lebar tetap untuk label
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.grey),
            ),
          ),
          Expanded( // Expanded agar nilai tidak overflow
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black87),
            ),
          ),
        ],
      ),
    );
  }

  // Fungsi untuk menampilkan form rating (hanya tampil jika pesanan completed)
  Widget _buildRatingSection() {
    // Pastikan _orderDetails tidak null dan statusnya 'completed'
    // Perhatikan casting ke String? untuk menghindari error tipe jika null
    if (_orderDetails == null || (_orderDetails!['status'] as String?) != 'completed') {
      return const SizedBox.shrink(); // Sembunyikan jika bukan completed
    }

    // Jika sudah ada rating, tampilkan rating yang sudah ada
    if (_orderDetails!['rating'] != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle('Ulasan Anda'),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(5, (index) {
              return Icon(
                index < (_orderDetails!['rating'] as int) ? Icons.star_rounded : Icons.star_border_rounded,
                color: Colors.amber,
                size: 30,
              );
            }),
          ),
          if (_orderDetails!['review_text'] != null && (_orderDetails!['review_text'] as String).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: Text(
                _orderDetails!['review_text'] as String,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: Colors.grey),
              ),
            ),
          const SizedBox(height: 24),
        ],
      );
    }

    // Jika belum ada rating dan status completed, tampilkan form rating
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Berikan Ulasan Anda'),
        const SizedBox(height: 16),
        Center(
          child: RatingStars(
            initialRating: 0,
            onRatingChanged: (rating) {
              _showReviewDialog(rating);
            },
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  void _showReviewDialog(int rating) {
    final TextEditingController reviewController = TextEditingController();
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('Beri Rating $rating Bintang'),
          content: SingleChildScrollView(
            child: ListBody(
              children: <Widget>[
                TextFormField(
                  controller: reviewController,
                  decoration: const InputDecoration(
                    labelText: 'Tulis Ulasan (Opsional)',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 3,
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Batal'),
              onPressed: () {
                Navigator.of(dialogContext).pop();
              },
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE91E63),
                foregroundColor: Colors.white,
              ),
              child: const Text('Kirim Ulasan'),
              onPressed: () async {
                Navigator.of(dialogContext).pop(); // Tutup dialog
                await _submitReview(rating, reviewController.text.trim());
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _submitReview(int rating, String reviewText) async {
    try {
      setState(() {
        _isLoadingOrderDetails = true; // Gunakan loading indicator yang sama
      });
      await _supabase.from('orders').update({
        'rating': rating,
        'review_text': reviewText.isEmpty ? null : reviewText, // Simpan null jika teks kosong
      }).eq('id', widget.orderId);

      await _fetchOrderDetails(); // Muat ulang detail pesanan untuk menampilkan rating terbaru
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ulasan Anda berhasil dikirim!'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      print('Error submitting review: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengirim ulasan: ${e.toString()}'), backgroundColor: Colors.red),
        );
      }
    } finally {
      setState(() {
        _isLoadingOrderDetails = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Konfirmasi Pesanan',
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
      body: _isLoadingOrderDetails
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFE91E63)))
          : _orderDetailsError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.error_outline, size: 60, color: Colors.red.shade400),
                        const SizedBox(height: 16),
                        Text(
                          _orderDetailsError!,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 16, color: Colors.grey.shade700),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _fetchOrderDetails, // Coba lagi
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
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Status Pesanan (ambil dari _orderDetails jika ada)
                      _buildSectionTitle('Status Pesanan'),
                      const SizedBox(height: 10),
                      Text(
                        'Status: ${_orderDetails!['status'] as String? ?? 'N/A'}', // Casting ke String?
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: _getStatusColor(_orderDetails!['status'] as String? ?? ''), // Menggunakan fungsi helper
                        ),
                      ),
                      Text(
                        'Status Pembayaran: ${_orderDetails!['payment_status'] as String? ?? 'N/A'}', // Casting ke String?
                        style: TextStyle(
                          fontSize: 16,
                          color: _getStatusColor(_orderDetails!['payment_status'] as String? ?? ''), // Menggunakan fungsi helper
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Detail Pesanan
                      _buildSectionTitle('Detail Pesanan Anda'),
                      const SizedBox(height: 16),
                      _buildInfoRow('Order ID', widget.orderId),
                      _buildInfoRow('Total Bayar', NumberFormat.currency(locale: 'id', symbol: 'Rp ', decimalDigits: 0).format(widget.totalAmount)),
                      _buildInfoRow('Metode Pembayaran', widget.paymentMethod),
                      _buildInfoRow('Metode Pengiriman', _orderDetails!['shipping_method'] as String? ?? 'N/A'), // Casting ke String?
                      _buildInfoRow('Alamat Pengiriman', widget.shippingAddress),
                      _buildInfoRow('Nomor Telepon', widget.userPhone),
                      const SizedBox(height: 24),

                      _buildSectionTitle('Item Pesanan'),
                      const SizedBox(height: 16),
                      Column(
                        // Pastikan 'order_items' adalah List
                        children: (_orderDetails!['order_items'] as List<dynamic>).map<Widget>((item) {
                          final product = item['products'] as Map<String, dynamic>; // Casting
                          return _buildOrderItemCard(
                            productName: product['name'] as String,
                            quantity: item['quantity'] as int,
                            price: (item['price'] as num).toDouble(), // Casting
                            image: product['image'] as String?,
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 24),

                      // Barcode / QR Code (Contoh: QR untuk Order ID)
                      _buildSectionTitle('Scan untuk Informasi Tambahan'),
                      const SizedBox(height: 16),
                      Center(
                        child: QrImageView(
                          data: widget.orderId, // Data yang akan di-encode ke QR
                          version: QrVersions.auto,
                          size: 200.0,
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFFE91E63),
                          padding: const EdgeInsets.all(12),
                          // Jika Anda ingin QR mengarah ke URL, gunakan URL_BASE + orderId
                          // misal: data: 'https://yourflorifyapp.com/order/${widget.orderId}',
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Upload Bukti Pembayaran (hanya untuk transfer/e-wallet, dan jika belum diupload)
                      if ((widget.paymentMethod == 'Bank Transfer' || widget.paymentMethod == 'E-Wallet') &&
                          (_paymentProofUrl == null || (_paymentProofUrl?.isEmpty ?? true)))
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildSectionTitle('Upload Bukti Pembayaran'),
                            const SizedBox(height: 16),
                            _buildPaymentInstructions(),
                            const SizedBox(height: 16),
                            _pickedImage != null
                                ? Center( // Menggunakan Center untuk gambar yang dipilih
                                    child: Container(
                                      height: 200,
                                      width: 200, // Atur lebar gambar preview
                                      decoration: BoxDecoration(
                                        border: Border.all(color: Colors.grey),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: Image.file(_pickedImage!, fit: BoxFit.cover),
                                      ),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: _isUploading ? null : _pickAndUploadImage,
                              icon: _isUploading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                    )
                                  : const Icon(Icons.upload_file),
                              label: Text(_isUploading ? 'Mengunggah...' : 'Pilih & Unggah Bukti Transfer'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFE91E63),
                                foregroundColor: Colors.white,
                                minimumSize: const Size(double.infinity, 50),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                            if (_uploadError != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 8.0),
                                child: Text(_uploadError!, style: const TextStyle(color: Colors.red)),
                              ),
                            const SizedBox(height: 24),
                          ],
                        ),

                      // Tampilkan bukti pembayaran jika sudah diupload dan ada URL-nya
                      if (_paymentProofUrl != null && (_paymentProofUrl?.isNotEmpty ?? false))
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildSectionTitle('Bukti Pembayaran Anda'),
                            const SizedBox(height: 16),
                            Center(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(15),
                                child: CachedNetworkImage(
                                  imageUrl: _paymentProofUrl!,
                                  placeholder: (context, url) => const CircularProgressIndicator(),
                                  errorWidget: (context, url, error) => const Icon(Icons.error_outline),
                                  width: 250,
                                  height: 250,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Center(
                              child: Text(
                                'Bukti pembayaran telah diunggah dan sedang diverifikasi.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.green.shade700, fontSize: 14),
                              ),
                            ),
                            const SizedBox(height: 24),
                          ],
                        ),

                      // Bagian Rating (Tampil jika order 'completed')
                      _buildRatingSection(),

                      const SizedBox(height: 24),
                      // Tombol Kembali ke Riwayat Pesanan
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(builder: (context) => const HistoryPage()), // Navigasi ke HistoryPage
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.black,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text(
                            'Lihat Riwayat Pesanan',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
    );
  }

  // Helper function untuk warna status
  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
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

  Widget _buildOrderItemCard({
    required String productName,
    required int quantity,
    required double price,
    String? image,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: image != null && image.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: image,
                    width: 60,
                    height: 60,
                    fit: BoxFit.cover,
                    placeholder: (context, url) => const CircularProgressIndicator(strokeWidth: 2),
                    errorWidget: (context, url, error) => Container(
                      width: 60, height: 60, color: Colors.grey[200],
                      child: const Icon(Icons.image, color: Colors.grey),
                    ),
                  )
                : Container(
                    width: 60, height: 60, color: Colors.grey[200],
                    child: const Icon(Icons.image, color: Colors.grey),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  productName,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '$quantity x ${NumberFormat.currency(locale: 'id', symbol: 'Rp ', decimalDigits: 0).format(price)}',
                  style: const TextStyle(color: Colors.grey, fontSize: 13),
                ),
              ],
            ),
          ),
          Text(
            NumberFormat.currency(locale: 'id', symbol: 'Rp ', decimalDigits: 0).format(quantity * price),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFFE91E63)),
          ),
        ],
      ),
    );
  }
}

// Widget Bintang untuk Rating (pastikan ini ada di file yang sama atau di file terpisah yang diimpor)
class RatingStars extends StatefulWidget {
  final int initialRating;
  final ValueChanged<int> onRatingChanged;

  const RatingStars({
    super.key,
    this.initialRating = 0,
    required this.onRatingChanged,
  });

  @override
  State<RatingStars> createState() => _RatingStarsState();
}

class _RatingStarsState extends State<RatingStars> {
  int _currentRating = 0;

  @override
  void initState() {
    super.initState();
    _currentRating = widget.initialRating;
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (index) {
        return IconButton(
          icon: Icon(
            index < _currentRating ? Icons.star_rounded : Icons.star_border_rounded,
            color: Colors.amber,
          ),
          iconSize: 40,
          onPressed: () {
            setState(() {
              _currentRating = index + 1;
            });
            widget.onRatingChanged(_currentRating);
          },
        );
      }),
    );
  }
}