import 'dart:async';
import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';
import '../../services/api_service.dart';
import '../../services/audio_service.dart';
import '../../models/kitchen_model.dart';
import '../../models/order_model.dart';
import '../chat/chat_screen.dart';

class ChefOrdersScreen extends StatefulWidget {
  const ChefOrdersScreen({super.key});

  @override
  State<ChefOrdersScreen> createState() => _ChefOrdersScreenState();
}

class _ChefOrdersScreenState extends State<ChefOrdersScreen> {
  int _selectedTabIndex = 0;
  final List<String> _tabs = ['All', 'Pending', 'Scheduled', 'Active', 'Preparing', 'Ready', 'Completed', 'Cancelled'];
  bool _isLoading = true;
  List<OrderModel> _orders = [];
  int _prevOrdersLength = -1;
  Timer? _pollingTimer;
  bool _isOpen = true;
  String _businessHours = '09:00 AM - 10:00 PM PST';
  KitchenModel? _kitchen;
  int? _kitchenId;
  bool _isTogglingStatus = false;

  @override
  void initState() {
    super.initState();
    AudioService.unlock();
    _loadKitchenStatus();
    _loadOrders();
    _startPolling();
  }

  Future<void> _loadKitchenStatus() async {
    try {
      final kIdStr = await ApiService.getKitchenId();
      if (kIdStr != null && kIdStr.isNotEmpty) {
        _kitchenId = int.tryParse(kIdStr);
        if (_kitchenId != null) {
          final detail = await ApiService.getKitchenDetail(_kitchenId!);
          if (detail != null && mounted) {
            setState(() {
              _kitchen = detail;
              _isOpen = detail.isOpen;
              _businessHours = detail.businessHours.contains('PST')
                  ? detail.businessHours
                  : '${detail.businessHours} PST';
            });
          }
        }
      }
    } catch (e) {
      debugPrint('Error loading kitchen status: $e');
    }
  }

  Future<void> _toggleStoreStatus() async {
    if (_kitchenId == null) {
      final kIdStr = await ApiService.getKitchenId();
      if (kIdStr != null) _kitchenId = int.tryParse(kIdStr);
    }
    if (_kitchenId == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kitchen ID not found')),
      );
      return;
    }

    final currentlyEffectivelyOpen = _kitchen != null ? _kitchen!.isCurrentlyOpen : _isOpen;
    final newStatus = !currentlyEffectivelyOpen;
    final outsideHours = _kitchen != null &&
        !_kitchen!.isTimeWithinBusinessHours(KitchenModel.getPacificTime());
    final overrideVal = newStatus
        ? (outsideHours ? 'force_open' : 'auto')
        : (outsideHours ? 'auto' : 'force_closed');
    setState(() => _isTogglingStatus = true);
    try {
      final success = await ApiService.updateKitchen({
        'kitchen_id': _kitchenId,
        'is_open': newStatus ? 1 : 0,
        'manual_override': overrideVal,
      });

      if (success && mounted) {
        setState(() {
          _isOpen = newStatus;
          if (_kitchen != null) {
            _kitchen = _kitchen!.copyWith(
              isOpen: newStatus,
              manualOverride: overrideVal,
            );
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(
                  newStatus ? Icons.check_circle : Icons.pause_circle_outline,
                  color: newStatus ? const Color(0xFF10B981) : Colors.orangeAccent,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    newStatus
                        ? (outsideHours
                            ? '🟢 Kitchen opened earlier! Now OPEN and accepting orders.'
                            : '🟢 Kitchen is now OPEN and accepting orders!')
                        : (outsideHours
                            ? '⏸️ Kitchen returned to auto-schedule (closed outside hours).'
                            : '⏸️ Kitchen closed early manually.'),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ],
            ),
            action: (newStatus && outsideHours)
                ? SnackBarAction(
                    label: 'Adjust Hours',
                    textColor: AppColors.primary,
                    onPressed: _showAdjustHoursDialog,
                  )
                : null,
            backgroundColor: const Color(0xFF1E232E),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: Colors.white12),
            ),
            duration: Duration(seconds: (newStatus && outsideHours) ? 5 : 2),
          ),
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to update kitchen status'), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isTogglingStatus = false);
    }
  }

  void _showVerifyPickupDialog() {
    final controller = TextEditingController();
    bool isVerifying = false;
    String? errorMessage;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surfaceContainerHigh,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: const [
              Icon(Icons.verified_outlined, color: Color(0xFF10B981), size: 24),
              SizedBox(width: 10),
              Text('Verify Pickup Code', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Enter the pickup code provided by the customer or courier upon arrival:',
                style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 1.5),
                decoration: InputDecoration(
                  hintText: 'e.g. GC-ORD-2026-5293',
                  hintStyle: const TextStyle(color: Colors.white38, letterSpacing: 0),
                  filled: true,
                  fillColor: AppColors.surface,
                  prefixIcon: const Icon(Icons.receipt_long, color: AppColors.primary),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
              if (errorMessage != null) ...[
                const SizedBox(height: 8),
                Text(errorMessage!, style: const TextStyle(color: Colors.redAccent, fontSize: 12, fontWeight: FontWeight.bold)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: isVerifying ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: isVerifying
                  ? null
                  : () async {
                      final code = controller.text.trim();
                      if (code.isEmpty) {
                        setDialogState(() => errorMessage = 'Please enter a pickup code.');
                        return;
                      }
                      setDialogState(() {
                        isVerifying = true;
                        errorMessage = null;
                      });

                      final kId = _kitchenId ?? 0;
                      final result = await ApiService.verifyPickupCode(kId, code);
                      if (result['success'] == true) {
                        if (mounted) {
                          Navigator.pop(ctx);
                          _loadOrders();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Row(
                                children: [
                                  const Icon(Icons.check_circle, color: Color(0xFF10B981), size: 22),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Order #$code verified! Marked as Completed 🎉',
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ),
                              backgroundColor: const Color(0xFF1E232E),
                              behavior: SnackBarBehavior.floating,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          );
                        }
                      } else {
                        setDialogState(() {
                          isVerifying = false;
                          errorMessage = result['error']?.toString() ?? 'Invalid pickup code. Please check again.';
                        });
                      }
                    },
              child: isVerifying
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Verify & Handover', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  TimeOfDay? _parseTimeStr(String rawTime) {
    try {
      final clean = rawTime.trim().toUpperCase();
      final isPM = clean.contains('PM');
      final isAM = clean.contains('AM');
      final match = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(clean);
      if (match != null) {
        int hour = int.parse(match.group(1)!);
        int minute = int.parse(match.group(2)!);
        if (isPM && hour < 12) hour += 12;
        if (isAM && hour == 12) hour = 0;
        return TimeOfDay(hour: hour.clamp(0, 23), minute: minute.clamp(0, 59));
      }
    } catch (_) {}
    return null;
  }

  String _format12h(TimeOfDay t) {
    final period = t.hour >= 12 ? 'PM' : 'AM';
    int h12 = t.hour % 12;
    if (h12 == 0) h12 = 12;
    return '${h12.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')} $period';
  }

  void _showAdjustHoursDialog() {
    TimeOfDay openTime = const TimeOfDay(hour: 9, minute: 0);
    TimeOfDay closeTime = const TimeOfDay(hour: 22, minute: 0);
    bool modalIsOpen = _isOpen;

    if (_businessHours.contains('-')) {
      final parts = _businessHours.split('-');
      if (parts.length == 2) {
        final po = _parseTimeStr(parts[0]);
        final pc = _parseTimeStr(parts[1]);
        if (po != null) openTime = po;
        if (pc != null) closeTime = pc;
      }
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.only(
            left: 24,
            right: 24,
            top: 24,
            bottom: 24 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Kitchen Hours & Open/Close', style: AppTextStyles.headlineMd(color: Colors.white)),
                      const Text(
                        'Pacific Time (PST) • Auto-Close Enabled',
                        style: TextStyle(color: Colors.greenAccent, fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerHigh.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Accepting Orders (Manual Toggle)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5)),
                        Switch(
                          value: modalIsOpen,
                          activeThumbColor: const Color(0xFF10B981),
                          onChanged: (val) => setModalState(() => modalIsOpen = val),
                        ),
                      ],
                    ),
                    const Divider(color: AppColors.ghostBorder),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Opening Time', style: TextStyle(color: Colors.white70)),
                        TextButton.icon(
                          onPressed: () async {
                            final picked = await showTimePicker(context: context, initialTime: openTime);
                            if (picked != null) setModalState(() => openTime = picked);
                          },
                          icon: const Icon(Icons.access_time, color: AppColors.primary, size: 16),
                          label: Text(_format12h(openTime), style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 15)),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Closing Time (Auto-Close)', style: TextStyle(color: Colors.white70)),
                        TextButton.icon(
                          onPressed: () async {
                            final picked = await showTimePicker(context: context, initialTime: closeTime);
                            if (picked != null) setModalState(() => closeTime = picked);
                          },
                          icon: const Icon(Icons.access_time_filled, color: AppColors.primary, size: 16),
                          label: Text(_format12h(closeTime), style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 15)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  ),
                  onPressed: () async {
                    final formatted = '${_format12h(openTime)} - ${_format12h(closeTime)} PST';
                    if (_kitchenId != null) {
                      final overrideVal = modalIsOpen ? 'auto' : 'force_closed';
                      await ApiService.updateKitchen({
                        'kitchen_id': _kitchenId,
                        'business_hours': formatted,
                        'is_open': modalIsOpen ? 1 : 0,
                        'manual_override': overrideVal,
                      });
                      if (mounted) {
                        setState(() {
                          _businessHours = formatted;
                          _isOpen = modalIsOpen;
                          if (_kitchen != null) {
                            _kitchen = _kitchen!.copyWith(
                              businessHours: formatted,
                              isOpen: modalIsOpen,
                              manualOverride: overrideVal,
                            );
                          }
                        });
                      }
                    }
                    if (context.mounted) Navigator.pop(context);
                    if (mounted) {
                      ScaffoldMessenger.of(this.context).showSnackBar(
                        SnackBar(
                          content: Text('Updated hours: $formatted'),
                          backgroundColor: Colors.green,
                        ),
                      );
                    }
                  },
                  child: const Text('Save Hours & Status', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStoreStatusToggle() {
    if (_isTogglingStatus) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
          ),
        ),
      );
    }

    final effectivelyOpen = _kitchen != null ? _kitchen!.isCurrentlyOpen : _isOpen;
    final outsideHours = _kitchen != null &&
        !_kitchen!.isTimeWithinBusinessHours(KitchenModel.getPacificTime());
    final activeColor = effectivelyOpen
        ? const Color(0xFF10B981)
        : (outsideHours ? Colors.amber : Colors.redAccent);
    final labelText = effectivelyOpen
        ? (outsideHours ? 'Opened Early' : 'Store Open')
        : (outsideHours ? 'Auto-Closed' : 'Closed Early');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: InkWell(
        onTap: _toggleStoreStatus,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: activeColor.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: activeColor,
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: activeColor,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                labelText,
                style: TextStyle(
                  color: activeColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }

  void _startPolling() {
    _pollingTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      _silentLoadOrders();
    });
  }

  Future<void> _silentLoadOrders() async {
    try {
      final orders = await ApiService.getOrders(forChef: true);
      _checkScheduledOrders(orders);
      if (mounted) {
        if (_prevOrdersLength >= 0 && orders.length > _prevOrdersLength) {
          AudioService.playOrder();
        }
        _prevOrdersLength = orders.length;
        setState(() {
          _orders = orders;
        });
      }
    } catch (e) {
      // ignore
    }
  }

  void _checkScheduledOrders(List<OrderModel> orders) {
    final now = DateTime.now();
    for (var order in orders) {
      if (order.status == 'Scheduled' && (order.dineInDate?.isNotEmpty == true) && (order.dineInTime?.isNotEmpty == true)) {
        try {
          // Assuming format: yyyy-MM-dd and HH:mm
          // Adding :00 for seconds to make it ISO 8601 parsable
          final time = order.dineInTime!;
          final timeStr = time.length == 5 ? '$time:00' : time;
          final targetTime = DateTime.parse('${order.dineInDate} $timeStr');
          final diff = targetTime.difference(now).inMinutes;
          
          if (diff <= 30) {
            // Auto-activate the scheduled order
            ApiService.updateOrderStatus(order.id, 'Active');
            // Optimistically update local list so it moves instantly
            order.status = 'Active';
          }
        } catch (e) {
          debugPrint('Error parsing scheduled time: $e');
        }
      }
    }
  }

  Future<void> _loadOrders() async {
    setState(() => _isLoading = true);
    try {
      final orders = await ApiService.getOrders(forChef: true);
      _checkScheduledOrders(orders);
      if (mounted) {
        setState(() {
          _orders = orders;
        });
      }
    } catch (e) {
      debugPrint('Error loading orders: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _updateOrderStatus(String orderId, String newStatus) async {
    final success = await ApiService.updateOrderStatus(orderId, newStatus);
    if (success) {
      _loadOrders(); // Refresh the list
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to update order status')),
        );
      }
    }
  }

  Future<void> _requestUberDelivery(String orderId) async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.requestUberDelivery(orderId);
      if (res != null && res['success'] == true) {
         if (mounted) {
           ScaffoldMessenger.of(context).showSnackBar(
             const SnackBar(content: Text('Uber Courier is on the way! 🚗'), backgroundColor: Colors.green),
           );
         }
         _loadOrders();
      } else {
         if (mounted) {
           ScaffoldMessenger.of(context).showSnackBar(
             SnackBar(content: Text(res?['error'] ?? 'Failed to call Uber'), backgroundColor: Colors.red),
           );
         }
      }
    } catch (e) {
      debugPrint('Error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _getNextStatus(OrderModel order) {
    if (order.status == 'Pending') {
      return (order.orderType == 'dine_in' || (order.dineInDate?.isNotEmpty == true)) ? 'Scheduled' : 'Active';
    }
    switch (order.status) {
      case 'Scheduled': return 'Active';
      case 'Active': return 'Preparing';
      case 'Preparing': return 'Ready';
      case 'Ready': return 'Completed';
      default: return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    // Filter orders based on selected tab
    final selectedStatus = _tabs[_selectedTabIndex];
    final filteredOrders = selectedStatus == 'All'
        ? _orders
        : _orders.where((o) => o.status == selectedStatus).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface.withValues(alpha: 0.8),
        elevation: 0,
        title: const Text('Order Management', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        actions: [
          _buildStoreStatusToggle(),
          IconButton(
            icon: const Icon(Icons.schedule, color: Colors.white),
            tooltip: 'Adjust Open/Close Hours',
            onPressed: _showAdjustHoursDialog,
          ),
          IconButton(
            icon: const Icon(Icons.qr_code_scanner, color: Colors.white),
            tooltip: 'Verify Customer Pickup Code',
            onPressed: _showVerifyPickupDialog,
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: () {
              _loadKitchenStatus();
              _loadOrders();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (!(_kitchen?.isCurrentlyOpen ?? _isOpen) &&
              _kitchen != null &&
              !_kitchen!.isTimeWithinBusinessHours(KitchenModel.getPacificTime()))
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: Colors.amber.withValues(alpha: 0.14),
              child: Row(
                children: [
                  const Icon(Icons.nights_stay_outlined, color: Colors.amber, size: 19),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Auto-closed outside set hours ($_businessHours).',
                      style: const TextStyle(color: Colors.amber, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: _toggleStoreStatus,
                    style: TextButton.styleFrom(
                      backgroundColor: Colors.amber,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Open Earlier', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                  const SizedBox(width: 6),
                  TextButton(
                    onPressed: _showAdjustHoursDialog,
                    style: TextButton.styleFrom(
                      backgroundColor: Colors.amber,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Adjust Hours', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                ],
              ),
            )
          else if (!(_kitchen?.isCurrentlyOpen ?? _isOpen))
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: Colors.orange.withValues(alpha: 0.15),
              child: Row(
                children: [
                  const Icon(Icons.pause_circle_outline, color: Colors.orangeAccent, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Closed early / paused • Scheduled: $_businessHours',
                      style: const TextStyle(color: Colors.orangeAccent, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: _toggleStoreStatus,
                    style: TextButton.styleFrom(
                      backgroundColor: Colors.orangeAccent,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Open Store', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                ],
              ),
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              color: AppColors.surfaceContainerHigh.withValues(alpha: 0.35),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.schedule, color: Color(0xFF10B981), size: 15),
                      const SizedBox(width: 6),
                      Text(
                        'Hours: $_businessHours (Auto-Close ON)',
                        style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                  GestureDetector(
                    onTap: _showAdjustHoursDialog,
                    child: const Text(
                      'Adjust',
                      style: TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          // Tabs
          Container(
            height: 50,
            color: AppColors.background.withValues(alpha: 0.95),
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: _tabs.length,
              itemBuilder: (context, index) {
                final isSelected = _selectedTabIndex == index;
                final tabName = _tabs[index];
                final count = tabName == 'All' ? _orders.length : _orders.where((o) => o.status == tabName).length;
                final tabLabel = count > 0 ? '$tabName ($count)' : tabName;
                return GestureDetector(
                  onTap: () => setState(() => _selectedTabIndex = index),
                  child: Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    decoration: BoxDecoration(
                      color: isSelected ? Colors.white : AppColors.surfaceContainer,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: isSelected ? Colors.white : AppColors.outlineVariant.withValues(alpha: 0.15),
                      ),
                    ),
                    child: Text(
                      tabLabel,
                      style: AppTextStyles.labelMono(
                        color: isSelected ? Colors.black : Colors.white,
                      ).copyWith(fontWeight: isSelected ? FontWeight.bold : FontWeight.w500),
                    ),
                  ),
                );
              },
            ),
          ),
          
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Colors.white))
                : RefreshIndicator(
                    onRefresh: _loadOrders,
                    color: Colors.white,
                    child: filteredOrders.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              SizedBox(height: MediaQuery.of(context).size.height * 0.3),
                              Center(
                                child: Text(
                                  'No $selectedStatus orders',
                                  style: AppTextStyles.bodyLg(color: AppColors.onSurfaceVariant),
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(16),
                            itemCount: filteredOrders.length,
                            itemBuilder: (context, index) {
                          final order = filteredOrders[index];
                          final nextStatus = _getNextStatus(order);
                          
                          String primaryBtnText = '';
                          VoidCallback? onPrimaryActionCallback;
                          
                          if (nextStatus.isNotEmpty) {
                            if (order.status == 'Pending') {
                              primaryBtnText = (order.orderType == 'dine_in' || (order.dineInDate?.isNotEmpty == true)) ? 'Confirm Booking' : 'Accept Order';
                              onPrimaryActionCallback = () => _updateOrderStatus(order.id, nextStatus);
                            } else if (order.status == 'Scheduled') {
                              primaryBtnText = 'Start Cooking Now'; // Manual override
                              onPrimaryActionCallback = () => _updateOrderStatus(order.id, nextStatus);
                            } else if (order.status == 'Ready' && order.orderType != 'dine_in') {
                              primaryBtnText = 'Request Uber Delivery';
                              onPrimaryActionCallback = () => _requestUberDelivery(order.id);
                            } else {
                              primaryBtnText = 'Mark $nextStatus';
                              onPrimaryActionCallback = () => _updateOrderStatus(order.id, nextStatus);
                            }
                          }

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: _buildOrderCard(
                              order: order,
                              primaryActionText: primaryBtnText,
                              secondaryActionText: (order.status == 'Active' || order.status == 'Pending' || order.status == 'Scheduled') ? (order.status == 'Pending' ? 'Reject' : 'Cancel') : null,
                              onPrimaryAction: onPrimaryActionCallback,
                              onSecondaryAction: (order.status == 'Active' || order.status == 'Scheduled') ? () => _updateOrderStatus(order.id, 'Cancelled') : null,
                              onContactCustomer: order.userId.isNotEmpty ? () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ChatScreen(
                                      otherParticipantId: order.userId,
                                      otherParticipantName: order.customerName.isNotEmpty ? order.customerName : 'Customer',
                                      otherParticipantAvatar: order.customerAvatar,
                                      orderId: order.id,
                                    ),
                                  ),
                                );
                              } : null,
                            ),
                          );
                        },
                      ),
                    ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrderCard({
    required OrderModel order,
    required String primaryActionText,
    String? secondaryActionText,
    VoidCallback? onPrimaryAction,
    VoidCallback? onSecondaryAction,
    VoidCallback? onContactCustomer,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: Colors.white.withValues(alpha: 0.1),
                    child: const Icon(Icons.receipt_long, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text('Order ${order.id}', style: AppTextStyles.headlineMd(color: Colors.white)),
                          if (order.orderType == 'dine_in') ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: Colors.orange, borderRadius: BorderRadius.circular(4)),
                              child: const Text('DINE-IN', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ],
                      ),
                      Text(order.date, style: AppTextStyles.labelMono(color: Colors.white70)),
                    ],
                  ),
                ],
              ),
              Row(
                children: [
                  if (onContactCustomer != null)
                    GestureDetector(
                      onTap: onContactCustomer,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white24),
                        ),
                        child: const Icon(Icons.chat_bubble_outline, color: Colors.white, size: 18),
                      ),
                    ),
                  if (onContactCustomer != null) const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
                    ),
                    child: Text(
                      '\$${order.totalAmount.toStringAsFixed(2)}',
                      style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ),
                ],
              ),
            ],
          ),
          
          if (order.orderType == 'dine_in' && order.dineInDate != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.orange.withValues(alpha: 0.3))),
              child: Row(
                children: [
                  const Icon(Icons.table_restaurant, color: Colors.orange, size: 20),
                  const SizedBox(width: 8),
                  Text('Booking: ${order.dineInDate} at ${order.dineInTime ?? ""}', style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ],
          
          const SizedBox(height: 16),
          ...order.items.map((item) {
             final qty = item.quantity;
             final name = item.name;
             final price = item.price;
             return Padding(
              padding: const EdgeInsets.only(bottom: 12.0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          margin: const EdgeInsets.only(top: 2),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Text('$qty', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name, style: AppTextStyles.bodyMd(color: Colors.white)),
                              if (item.options.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  item.options,
                                  style: AppTextStyles.labelSm(color: Colors.white60).copyWith(
                                    height: 1.3,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('\$${(double.parse(price.toString()) * qty).toStringAsFixed(2)}', style: AppTextStyles.labelSm(color: Colors.white70)),
                ],
              ),
            );
          }),
          
          if (order.notes != null && order.notes!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline, color: Colors.white70, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(order.notes!, style: AppTextStyles.labelSm(color: Colors.white)),
                  ),
                ],
              ),
            ),
          ],

          // ─── Resi & Keterangan Pengantaran Card ───
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLowest.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Resi / Tracking Code & Order Method
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.qr_code_2, color: Colors.white, size: 18),
                        const SizedBox(width: 6),
                        Text(
                          'Resi: GC-${order.id.padLeft(6, "0")}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'monospace',
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Text(
                        order.orderType == 'dine_in' ? 'Dine-In Booking' : 'ASAP Delivery',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Divider(color: Colors.white12, height: 1),
                ),
                // Customer Name & Phone
                Row(
                  children: [
                    const Icon(Icons.person_outline, color: Colors.white70, size: 15),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        order.customerName.isNotEmpty ? order.customerName : 'Customer',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                    ),
                    if (order.customerPhone.isNotEmpty) ...[
                      const Icon(Icons.phone_outlined, color: Colors.white70, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        order.customerPhone,
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ],
                ),
                // Destination Address
                if (order.deliveryAddress.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.location_on_outlined, color: Colors.white70, size: 15),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          order.deliveryAddress,
                          style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.2),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
                // Voucher / Promo Info
                if (order.promoCode != null && order.promoCode!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.loyalty, color: Colors.greenAccent, size: 14),
                      const SizedBox(width: 6),
                      Text(
                        'Voucher: ${order.promoCode} (- \$${order.discountAmount.toStringAsFixed(2)})',
                        style: const TextStyle(color: Colors.greenAccent, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          
          const SizedBox(height: 16),
          Divider(color: Colors.white12),
          const SizedBox(height: 8),
          Row(
            children: [
              if (secondaryActionText != null && onSecondaryAction != null) ...[
                Expanded(
                  child: MaterialButton(
                    onPressed: onSecondaryAction,
                    color: AppColors.surfaceContainerHigh,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                      side: const BorderSide(color: Colors.white24),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(secondaryActionText, style: AppTextStyles.headlineMd(color: Colors.white70).copyWith(fontSize: 14)),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              if (primaryActionText.isNotEmpty && onPrimaryAction != null)
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: AppColors.magentaGloss,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.35),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        )
                      ],
                    ),
                    child: MaterialButton(
                      onPressed: onPrimaryAction,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(primaryActionText, style: AppTextStyles.headlineMd(color: AppColors.onPrimary).copyWith(fontSize: 14)),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
