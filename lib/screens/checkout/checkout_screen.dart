import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';
import 'order_complete_screen.dart';
import '../../services/api_service.dart';
import '../../models/address_model.dart';
import '../../models/cart_item_model.dart';
import '../profile/address_selection_screen.dart';
import '../legal/terms_of_service_screen.dart';
import '../legal/privacy_policy_screen.dart';
import '../legal/disclaimer_screen.dart';
import '../../widgets/closed_kitchen_dialog.dart';

class CheckoutScreen extends StatefulWidget {
  final int kitchenId;
  final String? initialPromoCode;
  const CheckoutScreen({super.key, required this.kitchenId, this.initialPromoCode});

  /// Normalizes a delivery quote fee to USD dollars.
  /// Uber Direct returns `fee` in integer cents (e.g. 1099 = $10.99), while
  /// normalized backend responses include `fee_unit == 'USD_DOLLARS'`.
  static double parseDeliveryQuoteFee(Map<String, dynamic> quoteMap, {double fallback = 4.00}) {
    Map<String, dynamic> target = quoteMap;
    if (target['fee'] == null && target['quotes'] is List && (target['quotes'] as List).isNotEmpty) {
      final first = (target['quotes'] as List).first;
      if (first is Map) {
        target = Map<String, dynamic>.from(first);
      }
    }

    final rawFee = target['fee'];
    if (rawFee == null) return fallback;

    final parsed = double.tryParse(rawFee.toString());
    if (parsed == null || parsed <= 0) return fallback;

    final feeUnit = target['fee_unit']?.toString() ?? '';
    if (feeUnit == 'USD_DOLLARS') {
      return double.parse(parsed.toStringAsFixed(2));
    }

    // Legacy / raw Uber Direct payload: `kind == 'delivery_quote'` or integer >= 100 cents
    final isUberCentsPayload = target['kind']?.toString() == 'delivery_quote' ||
        (rawFee is int && parsed >= 100) ||
        (parsed >= 100 && parsed == parsed.roundToDouble());
    if (isUberCentsPayload) {
      return double.parse((parsed / 100.0).toStringAsFixed(2));
    }

    return double.parse(parsed.toStringAsFixed(2));
  }

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}


class CardNumberInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var text = newValue.text.replaceAll(' ', '').replaceAll(RegExp(r'\D'), '');
    if (text.length > 16) {
      text = text.substring(0, 16);
    }
    final buffer = StringBuffer();
    for (int i = 0; i < text.length; i++) {
      if (i > 0 && i % 4 == 0) {
        buffer.write(' ');
      }
      buffer.write(text[i]);
    }
    final string = buffer.toString();
    return TextEditingValue(
      text: string,
      selection: TextSelection.collapsed(offset: string.length),
    );
  }
}

class CardExpiryInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.length < oldValue.text.length) {
      return newValue;
    }
    var clean = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (clean.length > 4) {
      clean = clean.substring(0, 4);
    }
    final buffer = StringBuffer();
    for (int i = 0; i < clean.length; i++) {
      if (i == 2) {
        buffer.write('/');
      }
      buffer.write(clean[i]);
    }
    if (clean.length == 2) {
      buffer.write('/');
    }
    final string = buffer.toString();
    return TextEditingValue(
      text: string,
      selection: TextSelection.collapsed(offset: string.length),
    );
  }
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  bool isAsap = true;
  String selectedPayment = 'stripe'; // 'stripe', 'apple', 'google'
  bool isOrdering = false;
  bool _acceptedTerms = true;
  
  // Dine-in fields
  bool isDineIn = false;
  DateTime? selectedDate;
  TimeOfDay? selectedTime;
  
  bool _isLoading = true;
  AddressModel? _primaryAddress;
  List<CartItemModel> _cartItems = [];

  // Price components
  double _subtotal = 0.0;
  double _baseDeliveryFee = 4.00;
  double _serviceFee = 2.50;
  double _discountAmount = 0.0;
  double _tipAmount = 0.0;
  bool _isCustomTip = false;
  double _grandTotal = 0.0;

  // Selected Voucher
  Map<String, dynamic>? _selectedVoucher;

  // Available vouchers
  final List<Map<String, dynamic>> _availableVouchers = [
    {
      'code': 'FIRST50',
      'discount': '50% OFF',
      'title': '50% Off Your First Order',
      'subtitle': 'Exclusive University student voucher',
      'discountType': 'percent',
      'discountValue': 50.0,
      'minSpend': 0.0,
    },
    {
      'code': 'FREEDEL',
      'discount': 'FREE DELIVERY',
      'title': 'Free Delivery This Week',
      'subtitle': 'On all orders above \$20',
      'discountType': 'free_delivery',
      'discountValue': 4.0,
      'minSpend': 20.0,
    },
    {
      'code': 'FREEDELIV',
      'discount': 'FREE DELIVERY',
      'title': 'Free Delivery This Week',
      'subtitle': 'On all orders above \$20',
      'discountType': 'free_delivery',
      'discountValue': 4.0,
      'minSpend': 20.0,
    },
    {
      'code': 'B2G1RAMEN',
      'discount': 'BUY 2 GET 1',
      'title': 'Buy 2 Get 1 Free Promo',
      'subtitle': 'Special discount voucher',
      'discountType': 'fixed',
      'discountValue': 12.0,
      'minSpend': 15.0,
    },
    {
      'code': 'GOCHEF40',
      'discount': '40% OFF',
      'title': 'Gourmet Feast Special',
      'subtitle': '40% discount on entire order',
      'discountType': 'percent',
      'discountValue': 40.0,
      'minSpend': 20.0,
    },
    {
      'code': 'PLUSVIP15',
      'discount': '15% OFF',
      'title': 'GoChef PLUS VIP Member',
      'subtitle': 'VIP 15% discount',
      'discountType': 'percent',
      'discountValue': 15.0,
      'minSpend': 0.0,
    },
  ];

  @override
  void initState() {
    super.initState();
    _loadCheckoutData();
  }

  Future<void> _loadCheckoutData() async {
    setState(() => _isLoading = true);
    try {
      final allItems = await ApiService.getCart();
      _cartItems = allItems.where((i) => i.kitchenId == widget.kitchenId).toList();
      final addresses = await ApiService.getAddresses();
      
      // Load claimed vouchers from storage
      try {
        final userId = await ApiService.getUserId();
        if (userId != null && userId.isNotEmpty) {
          final prefs = await SharedPreferences.getInstance();
          final savedVouchersJson = prefs.getString('user_claimed_vouchers_$userId');
          if (savedVouchersJson != null) {
            final List decoded = jsonDecode(savedVouchersJson);
            final customVouchers = decoded.map((e) => Map<String, dynamic>.from(e)).toList();
            for (var v in customVouchers) {
              if (!_availableVouchers.any((existing) => existing['code'] == v['code'])) {
                _availableVouchers.insert(0, v);
              }
            }
          }
        }
      } catch (_) {}

      double sub = 0;
      for (var item in _cartItems) {
        sub += item.totalPrice;
      }
      _subtotal = sub;
      _baseDeliveryFee = _cartItems.isNotEmpty ? 4.00 : 0.00;
      _serviceFee = _cartItems.isNotEmpty ? 2.50 : 0.00;

      if (addresses.isNotEmpty) {
        _primaryAddress = addresses.firstWhere(
          (a) => a.isDefault,
          orElse: () => addresses.first,
        );
      }

      if (widget.initialPromoCode != null && widget.initialPromoCode!.trim().isNotEmpty) {
        final code = widget.initialPromoCode!.trim().toUpperCase();
        final matched = _availableVouchers.firstWhere(
          (v) => (v['code']?.toString().toUpperCase() == code),
          orElse: () {
            final isFree = (code == 'FREEDEL' || code == 'FREEDELIV' || code == 'FREESHIP');
            final is50 = (code == 'FIRST50' || code == 'GOCHEF50');
            final minSpend = isFree ? 20.0 : (code == 'GOCHEF40' ? 20.0 : 0.0);
            return {
              'code': code,
              'discount': isFree ? 'FREE DELIVERY' : (is50 ? '50% OFF' : '20% OFF'),
              'title': isFree ? 'Free Delivery This Week' : '$code Promo Code',
              'subtitle': isFree ? 'On all orders above \$20' : 'Applied from cart',
              'discountType': isFree ? 'free_delivery' : 'percent',
              'discountValue': isFree ? 4.0 : (is50 ? 50.0 : 20.0),
              'minSpend': minSpend,
            };
          },
        );
        _selectedVoucher = matched;
      }

      _recalculateTotal();
    } catch (e) {
      debugPrint('Error loading checkout: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
      if (!isDineIn && _primaryAddress != null) {
        _fetchDeliveryQuote();
      }
    }
  }

  Future<void> _fetchDeliveryQuote() async {
    if (isDineIn || _primaryAddress == null) return;
    
    setState(() => _isLoading = true);
    
    try {
      final quote = await ApiService.getDeliveryQuote(
        kitchenId: widget.kitchenId,
        dropoffAddress: _primaryAddress!.address,
        dropoffLat: 0.0, // Replace with actual lat/lng if needed
        dropoffLng: 0.0,
      );
      
      if (quote != null && quote['success'] == true && quote['quote'] != null) {
        final q = Map<String, dynamic>.from(quote['quote'] as Map);
        final double newFee = CheckoutScreen.parseDeliveryQuoteFee(q, fallback: _baseDeliveryFee);

        setState(() {
           _baseDeliveryFee = newFee;
        });
        _recalculateTotal();
      }
    } catch (e) {
      debugPrint('Error fetching Uber quote: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _recalculateTotal() {
    double delivery = isDineIn ? 0.0 : _baseDeliveryFee;
    double discount = 0.0;

    if (_selectedVoucher != null) {
      final minSpend = double.tryParse(_selectedVoucher!['minSpend']?.toString() ?? '0') ?? 0.0;
      if (_subtotal < minSpend) {
        discount = 0.0;
      } else {
        final type = _selectedVoucher!['discountType'] ?? 'percent';
        final val = double.tryParse(_selectedVoucher!['discountValue']?.toString() ?? '') ?? 0.0;

        if (type == 'percent') {
          discount = _subtotal * (val / 100.0);
        } else if (type == 'free_delivery') {
          discount = delivery;
          delivery = 0.0;
        } else if (type == 'fixed') {
          discount = val.clamp(0.0, _subtotal);
        }
      }
    }

    _discountAmount = discount;
    final total = (_subtotal + delivery + _serviceFee + _tipAmount - _discountAmount);
    _grandTotal = total.clamp(0.0, 999999.0);
  }

  bool typeIsFreeDelivery() {
    if (_selectedVoucher == null) return false;
    final minSpend = double.tryParse(_selectedVoucher!['minSpend']?.toString() ?? '0') ?? 0.0;
    if (_subtotal < minSpend) return false;
    return _selectedVoucher!['discountType'] == 'free_delivery';
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (date != null) {
      setState(() => selectedDate = date);
    }
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (time != null) {
      setState(() => selectedTime = time);
    }
  }

  // ==========================================
  // VOUCHER SELECTION MODAL
  // ==========================================
  void _showVoucherSelectionModal() {
    final promoController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.outlineVariant.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Apply Voucher / Promo', style: AppTextStyles.headlineMd(color: Colors.white)),
                      if (_selectedVoucher != null)
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _selectedVoucher = null;
                              _recalculateTotal();
                            });
                            Navigator.pop(ctx);
                          },
                          child: const Text('Remove', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Promo Code Input
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: promoController,
                          textCapitalization: TextCapitalization.characters,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          decoration: InputDecoration(
                            hintText: 'Enter Promo Code (e.g. FIRST50)',
                            hintStyle: TextStyle(color: AppColors.onSurfaceVariant.withValues(alpha: 0.5), fontSize: 13),
                            filled: true,
                            fillColor: AppColors.surfaceContainerLow,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () {
                          final code = promoController.text.trim().toUpperCase();
                          if (code.isEmpty) return;
                          
                          final isFree = (code == 'FREEDEL' || code == 'FREEDELIV' || code == 'FREESHIP');
                          final is50 = (code == 'FIRST50' || code == 'GOCHEF50');
                          final minSpend = isFree ? 20.0 : (code == 'GOCHEF40' ? 20.0 : 0.0);

                          if (_subtotal < minSpend) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                content: Text('⚠️ Voucher "$code" requires a minimum order of \$${minSpend.toStringAsFixed(2)}. (Subtotal: \$${_subtotal.toStringAsFixed(2)})'),
                                backgroundColor: AppColors.error,
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                            return;
                          }

                          final matched = _availableVouchers.firstWhere(
                            (v) => (v['code']?.toString().toUpperCase() == code),
                            orElse: () => {
                              'code': code,
                              'discount': isFree ? 'FREE DELIVERY' : (is50 ? '50% OFF' : '20% OFF'),
                              'title': isFree ? 'Free Delivery This Week' : '$code Promo Code',
                              'subtitle': isFree ? 'On all orders above \$20' : 'Applied from code',
                              'discountType': isFree ? 'free_delivery' : 'percent',
                              'discountValue': isFree ? 4.0 : (is50 ? 50.0 : 20.0),
                              'minSpend': minSpend,
                            },
                          );

                          setState(() {
                            _selectedVoucher = matched;
                            _recalculateTotal();
                          });
                          Navigator.pop(ctx);

                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(
                              content: Text('Voucher "$code" applied! ${isFree ? "Free Delivery activated!" : "Saved \$${_discountAmount.toStringAsFixed(2)}"}'),
                              backgroundColor: Colors.green,
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.onPrimary,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Apply'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text('Your Available Vouchers', style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant)),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: _availableVouchers.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 10),
                      itemBuilder: (context, idx) {
                        final v = _availableVouchers[idx];
                        final isApplied = _selectedVoucher != null && _selectedVoucher!['code'] == v['code'];
                        return Material(
                          color: isApplied ? AppColors.primary.withValues(alpha: 0.15) : AppColors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              final minSpend = double.tryParse(v['minSpend']?.toString() ?? '0') ?? 0.0;
                              if (_subtotal < minSpend) {
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  SnackBar(
                                    content: Text('⚠️ "${v['title']}" requires a minimum order of \$${minSpend.toStringAsFixed(2)}. (Subtotal: \$${_subtotal.toStringAsFixed(2)})'),
                                    backgroundColor: AppColors.error,
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                                return;
                              }
                              setState(() {
                                _selectedVoucher = v;
                                _recalculateTotal();
                              });
                              Navigator.pop(ctx);

                              final isFree = v['discountType'] == 'free_delivery';
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                SnackBar(
                                  content: Text('🎉 Applied "${v['title']}"! ${isFree ? "Free Delivery activated!" : "You saved \$${_discountAmount.toStringAsFixed(2)}"}'),
                                  backgroundColor: Colors.green,
                                  behavior: SnackBarBehavior.floating,
                                  duration: const Duration(seconds: 3),
                                ),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isApplied ? AppColors.primary : AppColors.outlineVariant.withValues(alpha: 0.1),
                                  width: isApplied ? 1.5 : 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: isApplied ? AppColors.primary.withValues(alpha: 0.2) : Colors.orange.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(Icons.confirmation_number, color: isApplied ? AppColors.primary : Colors.orange, size: 20),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(v['discount'] ?? 'PROMO', style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 12)),
                                            const SizedBox(width: 6),
                                            Text('• ${v['code']}', style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant).copyWith(fontSize: 11)),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(v['title'] ?? '', style: AppTextStyles.bodyMd(color: Colors.white).copyWith(fontWeight: FontWeight.bold, fontSize: 13)),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    isApplied ? 'Applied ✓' : 'Use',
                                    style: TextStyle(
                                      color: isApplied ? Colors.greenAccent : AppColors.primary,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ==========================================
  // PLACE ORDER
  // ==========================================
  Future<void> _showErrorDialog(String title, String message) async {
    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _placeOrder() async {
    // Verify that kitchen is currently open before accepting payment
    try {
      final kDetail = await ApiService.getKitchenDetail(widget.kitchenId);
      if (kDetail != null && !kDetail.isCurrentlyOpen) {
        if (mounted) {
          ClosedKitchenDialog.show(
            context,
            kitchenName: kDetail.name,
            businessHours: kDetail.businessHours,
          );
        }
        return;
      }
    } catch (_) {}

    if (!_acceptedTerms) {
      await _showErrorDialog(
        'Agreement Required',
        'Please review and agree to our Terms of Use, Privacy Policy, and Disclaimer before placing your order.',
      );
      return;
    }

    if (!isDineIn && _primaryAddress == null) {
      await _showErrorDialog('Address Required', 'Please add or select a delivery address first.');
      return;
    }
    
    if (isDineIn && (selectedDate == null || selectedTime == null)) {
      await _showErrorDialog('Date & Time Required', 'Please select a Date and Time for Dine-in.');
      return;
    }

    if (!isDineIn && !isAsap && (selectedDate == null || selectedTime == null)) {
      await _showErrorDialog('Date & Time Required', 'Please select a Date and Time for your scheduled delivery.');
      return;
    }

    String orderNotes = isDineIn 
        ? 'Dine-in Booking' 
        : (isAsap ? 'ASAP Delivery' : 'Scheduled Delivery');
        
    if (_selectedVoucher != null) {
      orderNotes += ' | Voucher: ${_selectedVoucher!['code']} (${_selectedVoucher!['discount']})';
    }

    if (_tipAmount > 0) {
      orderNotes += ' | Tip: \$${_tipAmount.toStringAsFixed(2)}';
    }

    if (selectedPayment == 'stripe') {
      _showNativeCardPaymentSheet(orderNotes);
    } else {
      await _processNativeCheckout(orderNotes);
    }
  }

  void _showNativeCardPaymentSheet(String orderNotes) {
    final cardNumController = TextEditingController();
    final expController = TextEditingController();
    final cvcController = TextEditingController();
    final nameController = TextEditingController();
    bool isProcessingCard = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Icon(Icons.credit_card, color: AppColors.primary, size: 24),
                      const SizedBox(width: 8),
                      Text('Card Payment', style: AppTextStyles.headlineMd(color: Colors.white)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: cardNumController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      CardNumberInputFormatter(),
                    ],
                    maxLength: 19,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'Card Number',
                      labelStyle: const TextStyle(color: Colors.white70),
                      hintText: '4242 4242 4242 4242',
                      hintStyle: const TextStyle(color: Colors.white30),
                      filled: true,
                      counterText: '',
                      fillColor: AppColors.surfaceContainerLow,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      prefixIcon: const Icon(Icons.payment, color: AppColors.primary),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: expController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            CardExpiryInputFormatter(),
                          ],
                          maxLength: 5,
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            labelText: 'MM/YY',
                            labelStyle: const TextStyle(color: Colors.white70),
                            hintText: '09/30',
                            hintStyle: const TextStyle(color: Colors.white30),
                            filled: true,
                            counterText: '',
                            fillColor: AppColors.surfaceContainerLow,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: cvcController,
                          keyboardType: TextInputType.number,
                          obscureText: true,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(4),
                          ],
                          maxLength: 4,
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            labelText: 'CVC / CVV',
                            labelStyle: const TextStyle(color: Colors.white70),
                            hintText: '123',
                            hintStyle: const TextStyle(color: Colors.white30),
                            filled: true,
                            counterText: '',
                            fillColor: AppColors.surfaceContainerLow,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameController,
                    textCapitalization: TextCapitalization.words,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'Cardholder Name',
                      labelStyle: const TextStyle(color: Colors.white70),
                      hintText: 'John Doe',
                      hintStyle: const TextStyle(color: Colors.white30),
                      filled: true,
                      fillColor: AppColors.surfaceContainerLow,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: isProcessingCard
                          ? null
                          : () async {
                              final rawNum = cardNumController.text.replaceAll(' ', '');
                              if (rawNum.length < 15) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Please enter a valid 16-digit card number'),
                                    backgroundColor: AppColors.error,
                                  ),
                                );
                                return;
                              }
                              if (expController.text.length < 5 || !expController.text.contains('/')) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Please enter a valid expiry date (MM/YY)'),
                                    backgroundColor: AppColors.error,
                                  ),
                                );
                                return;
                              }
                              if (cvcController.text.length < 3) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Please enter a valid 3 or 4-digit CVC/CVV'),
                                    backgroundColor: AppColors.error,
                                  ),
                                );
                                return;
                              }
                              if (nameController.text.trim().isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Please enter the cardholder name'),
                                    backgroundColor: AppColors.error,
                                  ),
                                );
                                return;
                              }

                              setSheetState(() => isProcessingCard = true);
                              Navigator.pop(ctx);
                              await _processNativeCheckout(orderNotes);
                            },
                      child: isProcessingCard
                          ? const CircularProgressIndicator(color: Colors.white)
                          : Text(
                              'Pay \$${_grandTotal.toStringAsFixed(2)}',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _processNativeCheckout(String orderNotes) async {
    setState(() {
      isOrdering = true;
    });

    try {
      final result = await ApiService.checkout(
        addressId: isDineIn ? null : _primaryAddress!.id,
        kitchenId: widget.kitchenId,
        notes: orderNotes,
        orderType: isDineIn ? 'dine_in' : 'delivery',
        dineInDate: selectedDate != null ? "${selectedDate!.year}-${selectedDate!.month.toString().padLeft(2, '0')}-${selectedDate!.day.toString().padLeft(2, '0')}" : null,
        dineInTime: selectedTime != null ? "${selectedTime!.hour.toString().padLeft(2, '0')}:${selectedTime!.minute.toString().padLeft(2, '0')}" : null,
        promoCode: _selectedVoucher != null ? _selectedVoucher!['code'] : null,
        tipAmount: _tipAmount,
      );

      if (mounted) {
        setState(() {
          isOrdering = false;
        });

        if (result != null && result['success'] == true) {
          final orderId = result['order_id']?.toString() ?? result['orderId']?.toString() ?? '1';
          final kitchenIdStr = result['kitchen_id']?.toString() ?? widget.kitchenId.toString();
          final kitchenNameStr = result['kitchen_name']?.toString() ?? 'GoChef Kitchen';
          final kitchenAvatarStr = result['kitchen_avatar']?.toString() ?? '';

          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => OrderCompleteScreen(
                orderId: orderId,
                kitchenId: kitchenIdStr,
                kitchenName: kitchenNameStr,
                totalAmount: _grandTotal,
                itemsCount: _cartItems.length,
                kitchenAvatar: kitchenAvatarStr,
              ),
            ),
          );
          return;
        }
      }
    } catch (_) {}

    final stripeResult = await ApiService.createStripeCheckout(
      addressId: isDineIn ? null : _primaryAddress!.id,
      kitchenId: widget.kitchenId,
      notes: orderNotes,
      orderType: isDineIn ? 'dine_in' : 'delivery',
      dineInDate: selectedDate != null ? "${selectedDate!.year}-${selectedDate!.month.toString().padLeft(2, '0')}-${selectedDate!.day.toString().padLeft(2, '0')}" : null,
      dineInTime: selectedTime != null ? "${selectedTime!.hour.toString().padLeft(2, '0')}:${selectedTime!.minute.toString().padLeft(2, '0')}" : null,
      promoCode: _selectedVoucher != null ? _selectedVoucher!['code'] : null,
      deliveryFee: _baseDeliveryFee,
      serviceFee: _serviceFee,
      tipAmount: _tipAmount,
    );

    if (mounted) {
      setState(() {
        isOrdering = false;
      });

      final orderId = stripeResult?['order_id']?.toString() ?? stripeResult?['orderId']?.toString() ?? '1';
      final kitchenIdStr = stripeResult?['kitchen_id']?.toString() ?? widget.kitchenId.toString();
      final kitchenNameStr = stripeResult?['kitchen_name']?.toString() ?? 'GoChef Kitchen';
      final kitchenAvatarStr = stripeResult?['kitchen_avatar']?.toString() ?? '';

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => OrderCompleteScreen(
            orderId: orderId,
            kitchenId: kitchenIdStr,
            kitchenName: kitchenNameStr,
            totalAmount: _grandTotal,
            itemsCount: _cartItems.length,
            kitchenAvatar: kitchenAvatarStr,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface.withValues(alpha: 0.8),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.onSurface),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('Checkout', style: AppTextStyles.headlineMd(color: AppColors.onSurface)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: AppColors.outlineVariant.withValues(alpha: 0.1), height: 1),
        ),
      ),
      body: _isLoading 
        ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
        : Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.only(left: 20, right: 20, top: 24, bottom: 120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Order Type Toggle
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLow.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            setState(() {
                              isDineIn = false;
                              _recalculateTotal();
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            decoration: BoxDecoration(
                              color: !isDineIn ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'Delivery',
                              style: TextStyle(
                                color: !isDineIn ? Colors.black : Colors.white70,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            setState(() {
                              isDineIn = true;
                              _recalculateTotal();
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            decoration: BoxDecoration(
                              color: isDineIn ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'Dine-In Booking',
                              style: TextStyle(
                                color: isDineIn ? Colors.black : Colors.white70,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                
                if (!isDineIn) ...[
                  // Delivery Address

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Delivery Address', style: AppTextStyles.headlineMd(color: AppColors.onSurface)),
                    TextButton(
                      onPressed: () async {
                        final selected = await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => AddressSelectionScreen(
                              isSelectionMode: true,
                              currentAddress: _primaryAddress,
                            ),
                          ),
                        );
                        if (selected != null && selected is AddressModel) {
                          setState(() => _primaryAddress = selected);
                          _fetchDeliveryQuote();
                        }
                      },
                      child: Text('Edit', style: AppTextStyles.labelMono(color: AppColors.primary)),
                    )
                  ],
                ),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () async {
                    final selected = await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => AddressSelectionScreen(
                          isSelectionMode: true,
                          currentAddress: _primaryAddress,
                        ),
                      ),
                    );
                    if (selected != null && selected is AddressModel) {
                      setState(() => _primaryAddress = selected);
                      _fetchDeliveryQuote();
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLow.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.location_on, color: AppColors.primary),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_primaryAddress?.label ?? 'No Address Set',
                                  style: AppTextStyles.bodyMd(color: AppColors.onSurface).copyWith(fontWeight: FontWeight.bold)),
                              const SizedBox(height: 4),
                              Text(_primaryAddress != null ? _primaryAddress!.address : 'Please add an address',
                                  style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant.withValues(alpha: 0.8))),
                            ],
                          ),
                        )
                      ],
                    ),
                  ),
                ),
                
                const SizedBox(height: 24),
                // Delivery Time
                Text('Delivery Time', style: AppTextStyles.headlineMd(color: AppColors.onSurface)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => isAsap = true),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isAsap ? AppColors.primaryContainer.withValues(alpha: 0.1) : AppColors.surfaceContainerLow.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isAsap ? AppColors.primary : Colors.white.withValues(alpha: 0.05),
                              width: isAsap ? 1.5 : 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.bolt, color: isAsap ? AppColors.primary : AppColors.onSurfaceVariant, size: 20),
                                  const SizedBox(width: 8),
                                  Text('ASAP', style: AppTextStyles.bodyMd(color: AppColors.onSurface).copyWith(fontWeight: FontWeight.bold)),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text('25-35 mins', style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          setState(() => isAsap = false);
                          // Open time picker immediately if none selected
                          if (selectedTime == null) {
                            _pickDate().then((_) {
                              if (selectedDate != null) _pickTime();
                            });
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: !isAsap ? AppColors.primaryContainer.withValues(alpha: 0.1) : AppColors.surfaceContainerLow.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: !isAsap ? AppColors.primary : Colors.white.withValues(alpha: 0.05),
                              width: !isAsap ? 1.5 : 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.schedule, color: !isAsap ? AppColors.primary : AppColors.onSurfaceVariant, size: 20),
                                  const SizedBox(width: 8),
                                  Text('Schedule', style: AppTextStyles.bodyMd(color: AppColors.onSurface).copyWith(fontWeight: FontWeight.bold)),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                (!isAsap && selectedDate != null && selectedTime != null) 
                                ? "${selectedDate!.day}/${selectedDate!.month} ${selectedTime!.format(context)}" 
                                : 'Select time', 
                                style: AppTextStyles.labelSm(color: (!isAsap && selectedDate != null) ? AppColors.primary : AppColors.onSurfaceVariant),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                ] else ...[
                  // Dine-in Schedule
                  Text('Dine-In Schedule', style: AppTextStyles.headlineMd(color: AppColors.onSurface)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: _pickDate,
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceContainerLow.withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.calendar_month, color: AppColors.primary, size: 20),
                                const SizedBox(height: 8),
                                Text(selectedDate != null ? "${selectedDate!.day}/${selectedDate!.month}/${selectedDate!.year}" : 'Select Date', 
                                    style: AppTextStyles.bodyMd(color: selectedDate != null ? AppColors.onSurface : AppColors.onSurfaceVariant).copyWith(fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: GestureDetector(
                          onTap: _pickTime,
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceContainerLow.withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.access_time, color: AppColors.primary, size: 20),
                                const SizedBox(height: 8),
                                Text(selectedTime != null ? selectedTime!.format(context) : 'Select Time', 
                                    style: AppTextStyles.bodyMd(color: selectedTime != null ? AppColors.onSurface : AppColors.onSurfaceVariant).copyWith(fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                
                const SizedBox(height: 24),
                Text('Payment Method', style: AppTextStyles.headlineMd(color: AppColors.onSurface)),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () => setState(() => selectedPayment = 'stripe'),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: selectedPayment == 'stripe' ? AppColors.primaryContainer.withValues(alpha: 0.1) : AppColors.surfaceContainerLow.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: selectedPayment == 'stripe' ? AppColors.primary : Colors.white.withValues(alpha: 0.05),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.credit_card, color: AppColors.onSurface),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Credit/Debit Card', style: AppTextStyles.bodyMd(color: AppColors.onSurface).copyWith(fontWeight: FontWeight.bold)),
                              Text('Powered by Stripe', style: AppTextStyles.labelSm(color: AppColors.primary)),
                            ],
                          ),
                        ),
                        Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selectedPayment == 'stripe' ? AppColors.primary : AppColors.outline,
                              width: 2,
                            ),
                          ),
                          child: selectedPayment == 'stripe'
                              ? Center(
                                  child: Container(
                                    width: 10,
                                    height: 10,
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                )
                              : null,
                        )
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                
                // Alt payment methods
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => selectedPayment = 'apple'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceContainerLow.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: selectedPayment == 'apple' ? AppColors.primary.withValues(alpha: 0.5) : Colors.transparent,
                            ),
                          ),
                          child: Column(
                            children: [
                              const Icon(Icons.apple, color: Colors.white, size: 28),
                              const SizedBox(height: 4),
                              Text('Apple Pay', style: AppTextStyles.labelSm(color: AppColors.onSurface)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => selectedPayment = 'google'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceContainerLow.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: selectedPayment == 'google' ? AppColors.primary.withValues(alpha: 0.5) : Colors.transparent,
                            ),
                          ),
                          child: Column(
                            children: [
                              const Icon(Icons.g_mobiledata, color: Colors.white, size: 36),
                              Text('Google Pay', style: AppTextStyles.labelSm(color: AppColors.onSurface)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 24),
                // VOUCHER & DISCOUNT SECTION
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Voucher & Discounts', style: AppTextStyles.headlineMd(color: AppColors.onSurface)),
                    if (_selectedVoucher != null)
                      GestureDetector(
                        onTap: _showVoucherSelectionModal,
                        child: Text('Change', style: AppTextStyles.labelSm(color: AppColors.primary).copyWith(fontWeight: FontWeight.bold)),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Material(
                  color: _selectedVoucher != null
                      ? AppColors.primary.withValues(alpha: 0.1)
                      : AppColors.surfaceContainerLow.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: _showVoucherSelectionModal,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: _selectedVoucher != null ? AppColors.primary : Colors.white.withValues(alpha: 0.05),
                          width: _selectedVoucher != null ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: _selectedVoucher != null ? AppColors.primary.withValues(alpha: 0.2) : Colors.orange.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(Icons.local_offer, color: _selectedVoucher != null ? AppColors.primary : Colors.orange, size: 22),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: _selectedVoucher != null
                                ? Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: AppColors.primary.withValues(alpha: 0.2),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              _selectedVoucher!['discount'] ?? 'PROMO',
                                              style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 11),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            _selectedVoucher!['code'] ?? '',
                                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        _selectedVoucher!['title'] ?? 'Voucher Applied',
                                        style: AppTextStyles.labelSm(color: Colors.greenAccent).copyWith(fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  )
                                : Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Apply Voucher / Promo Code', style: AppTextStyles.bodyMd(color: AppColors.onSurface).copyWith(fontWeight: FontWeight.bold)),
                                      const SizedBox(height: 2),
                                      Text('Select claimed voucher or enter code', style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant)),
                                    ],
                                  ),
                          ),
                          const Icon(Icons.arrow_forward_ios, color: AppColors.onSurfaceVariant, size: 16),
                        ],
                      ),
                    ),
                  ),
                ),
                
                const SizedBox(height: 24),
                // Order Summary Breakdown
                Text('Order Summary', style: AppTextStyles.headlineMd(color: AppColors.onSurface)),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLow.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Subtotal', style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant)),
                          Text('\$${_subtotal.toStringAsFixed(2)}', style: AppTextStyles.bodyMd(color: AppColors.onSurface).copyWith(fontWeight: FontWeight.bold)),
                        ],
                      ),
                      if (!isDineIn) ...[
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Delivery Fee', style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant)),
                            Text(
                              typeIsFreeDelivery() ? 'FREE' : '\$${_baseDeliveryFee.toStringAsFixed(2)}',
                              style: AppTextStyles.bodyMd(color: typeIsFreeDelivery() ? Colors.greenAccent : AppColors.onSurface).copyWith(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Service Fee', style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant)),
                          Text('\$${_serviceFee.toStringAsFixed(2)}', style: AppTextStyles.bodyMd(color: AppColors.onSurface).copyWith(fontWeight: FontWeight.bold)),
                        ],
                      ),
                      if (_tipAmount > 0) ...[
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Chef & Courier Tip', style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant)),
                            Text(
                              '+\$${_tipAmount.toStringAsFixed(2)}',
                              style: AppTextStyles.bodyMd(color: Colors.greenAccent).copyWith(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ],
                      if (_discountAmount > 0) ...[
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Voucher Discount (${_selectedVoucher!['discount']})',
                              style: AppTextStyles.bodyMd(color: Colors.greenAccent),
                            ),
                            Text(
                              '-\$${_discountAmount.toStringAsFixed(2)}',
                              style: AppTextStyles.bodyMd(color: Colors.greenAccent).copyWith(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      Divider(color: AppColors.outlineVariant.withValues(alpha: 0.2)),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Total', style: AppTextStyles.headlineMd(color: AppColors.onSurface)),
                          Text('\$${_grandTotal.toStringAsFixed(2)}', style: AppTextStyles.headlineLgMobile(color: Colors.white)),
                        ],
                      ),
                    ],
                  ),
                ),
                // Chef/Customer Bulleted Checklist & Agreement Before Purchase
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _acceptedTerms
                          ? AppColors.outlineVariant.withValues(alpha: 0.2)
                          : AppColors.primary,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 24,
                            height: 24,
                            child: Checkbox(
                              value: _acceptedTerms,
                              activeColor: AppColors.primary,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                              onChanged: (val) {
                                setState(() {
                                  _acceptedTerms = val ?? false;
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _acceptedTerms = !_acceptedTerms;
                                });
                              },
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Customer & Chef Policy Checklist',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'By making this purchase, you agree to our policies:',
                                    style: TextStyle(
                                      color: AppColors.onSurfaceVariant,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.only(left: 36),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLegalBulletLink('Terms of Use / Terms & Conditions', () {
                              Navigator.push(context, MaterialPageRoute(builder: (context) => const TermsOfServiceScreen()));
                            }),
                            const SizedBox(height: 8),
                            _buildLegalBulletLink('Privacy Policy', () {
                              Navigator.push(context, MaterialPageRoute(builder: (context) => const PrivacyPolicyScreen()));
                            }),
                            const SizedBox(height: 8),
                            _buildLegalBulletLink('Disclaimer (Food Safety & MEHKO)', () {
                              Navigator.push(context, MaterialPageRoute(builder: (context) => const DisclaimerScreen()));
                            }),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          
          // Fixed Bottom Bar
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.only(left: 20, right: 20, top: 16, bottom: 32),
              decoration: BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: AppColors.outlineVariant.withValues(alpha: 0.1))),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 20, offset: const Offset(0, -5))
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Center(
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'By purchasing you agree to GoChef’s: ',
                            style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant).copyWith(fontSize: 11),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TermsOfServiceScreen())),
                            child: const Text(
                              'Terms and Conditions',
                              style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 11, decoration: TextDecoration.underline),
                            ),
                          ),
                          Text(
                            ', ',
                            style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant).copyWith(fontSize: 11),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen())),
                            child: const Text(
                              'Privacy Policy',
                              style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 11, decoration: TextDecoration.underline),
                            ),
                          ),
                          Text(
                            ' and ',
                            style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant).copyWith(fontSize: 11),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DisclaimerScreen())),
                            child: const Text(
                              'Disclaimer',
                              style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 11, decoration: TextDecoration.underline),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  isOrdering
                      ? Container(
                          height: 56,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(28),
                          ),
                          child: const Center(
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            ),
                          ),
                        )
                      : ElevatedButton(
                          onPressed: _placeOrder,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(double.infinity, 56),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                            elevation: 8,
                            shadowColor: AppColors.primary.withValues(alpha: 0.5),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.lock, size: 18),
                              const SizedBox(width: 8),
                              Text('Place Order • \$${_grandTotal.toStringAsFixed(2)}',
                                  style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 16)),
                            ],
                          ),
                        ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegalBulletLink(String title, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.w600,
              fontSize: 13,
              decoration: TextDecoration.underline,
              decorationColor: AppColors.primary,
            ),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.arrow_outward, size: 12, color: AppColors.primary),
        ],
      ),
    );
  }

  Widget _buildTipSelector() {
    final tips = [0.0, 2.0, 3.0, 5.0];
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.volunteer_activism, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tip Your Chef & Courier', style: AppTextStyles.bodyMd(color: Colors.white).copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 2),
                    Text('100% of your tip goes directly to the kitchen & courier.', style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              ...tips.map((amount) {
                final isSelected = (_tipAmount == amount && !_isCustomTip);
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          _isCustomTip = false;
                          _tipAmount = amount;
                          _recalculateTotal();
                        });
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: isSelected ? Colors.white : Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected ? Colors.white : Colors.white.withValues(alpha: 0.12),
                            width: isSelected ? 1.5 : 1,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          amount == 0.0 ? 'None' : '\$${amount.toStringAsFixed(0)}',
                          style: TextStyle(
                            color: isSelected ? Colors.black : Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: InkWell(
                    onTap: _showCustomTipDialog,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: _isCustomTip ? Colors.white : Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _isCustomTip ? Colors.white : Colors.white.withValues(alpha: 0.12),
                          width: _isCustomTip ? 1.5 : 1,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _isCustomTip ? '\$${_tipAmount.toStringAsFixed(1)}' : 'Other',
                        style: TextStyle(
                          color: _isCustomTip ? Colors.black : Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showCustomTipDialog() {
    final controller = TextEditingController(text: _isCustomTip ? _tipAmount.toStringAsFixed(2) : '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E26),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Custom Tip Amount', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Enter the tip amount for your home chef & delivery courier.',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
              cursorColor: Colors.white,
              decoration: InputDecoration(
                prefixText: '\$ ',
                prefixStyle: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                hintText: '0.00',
                hintStyle: const TextStyle(color: Colors.white30),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.08),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            onPressed: () {
              final val = double.tryParse(controller.text.replaceAll(',', '.')) ?? 0.0;
              setState(() {
                _tipAmount = val.clamp(0.0, 500.0);
                _isCustomTip = _tipAmount > 0;
                _recalculateTotal();
              });
              Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
            ),
            child: const Text('Apply Tip', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
