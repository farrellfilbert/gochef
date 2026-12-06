import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:go_chef_app/theme/app_colors.dart';
import 'package:go_chef_app/theme/app_text_styles.dart';
import 'package:go_chef_app/services/api_service.dart';
import 'package:go_chef_app/services/support_helper.dart';
import 'package:go_chef_app/main.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/foundation.dart';
import 'package:go_chef_app/utils/web_js.dart';
import 'package:go_chef_app/models/order_model.dart';
import 'package:share_plus/share_plus.dart';
import '../../widgets/rate_order_dialog.dart';

class OrderTrackingScreen extends StatefulWidget {
  final String orderId;
  final String kitchenId;
  final String kitchenName;
  final double totalAmount;
  final int itemsCount;
  final String kitchenAvatar;
  final bool fromCheckout;
  final String initialStatus;

  const OrderTrackingScreen({
    super.key,
    required this.orderId,
    required this.kitchenId,
    required this.kitchenName,
    required this.totalAmount,
    required this.itemsCount,
    required this.kitchenAvatar,
    this.fromCheckout = false,
    this.initialStatus = 'Active',
  });

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen> {
  final MapController _mapController = MapController();
  bool isDetailsExpanded = false;
  late String _currentStatus;
  List<OrderItemModel>? _orderItems;
  bool _isLoadingItems = true;
  String _orderType = 'delivery';
  String _dineInDate = '';
  String _deliveryAddress = '';
  String? _uberTrackingUrl;
  Timer? _timer;
  bool _isCancelling = false;

  bool get _canCancel => ['Pending', 'Placed', 'Active'].contains(_currentStatus);

  Future<void> _handleCancelOrder() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E26),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Cancel Order?', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: const Text(
          'Are you sure you want to cancel this order? It will be cancelled immediately and your payment will be refunded.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep Order', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            child: const Text('Yes, Cancel'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _isCancelling = true);
    try {
      final success = await ApiService.updateOrderStatus(widget.orderId, 'Cancelled');
      if (success && mounted) {
        setState(() {
          _currentStatus = 'Cancelled';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Order has been cancelled successfully.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to cancel order. Please contact support.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _isCancelling = false);
    }
  }

  void _showReceiptModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16161D),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.receipt_long, color: Colors.white, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('GoChef Order Receipt', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                            Text('#${widget.orderId}', style: const TextStyle(color: Colors.white60, fontSize: 12)),
                          ],
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              widget.kitchenName,
                              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: _currentStatus == 'Cancelled'
                                  ? Colors.red.withValues(alpha: 0.2)
                                  : Colors.green.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _currentStatus,
                              style: TextStyle(
                                color: _currentStatus == 'Cancelled' ? Colors.redAccent : Colors.greenAccent,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_deliveryAddress.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text('Deliver to: $_deliveryAddress', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      ],
                      const Divider(color: Colors.white12, height: 24),
                      const Text('ORDER ITEMS', style: TextStyle(color: Colors.white60, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1)),
                      const SizedBox(height: 8),
                      if (_orderItems != null && _orderItems!.isNotEmpty)
                        ..._orderItems!.map((item) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    '${item.quantity}x ${item.name}',
                                    style: const TextStyle(color: Colors.white, fontSize: 13.5),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  '\$${(item.price * item.quantity).toStringAsFixed(2)}',
                                  style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          );
                        })
                      else
                        Text('${widget.itemsCount} item(s)', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                      const Divider(color: Colors.white12, height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Total Paid', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                          Text(
                            '\$${widget.totalAmount.toStringAsFixed(2)}',
                            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text('Paid with Card / Direct Checkout', style: TextStyle(color: Colors.white54, fontSize: 12)),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: Builder(
                        builder: (btnContext) => ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.share, size: 18),
                          label: const Text('Share Receipt', style: TextStyle(fontWeight: FontWeight.bold)),
                          onPressed: () async {
                            final itemLines = _orderItems
                                    ?.map((it) => '- ${it.quantity}x ${it.name} (\$${(it.price * it.quantity).toStringAsFixed(2)})')
                                    .join('\n') ??
                                '${widget.itemsCount} item(s)';
                            final receiptText = 'GoChef Order Receipt\n'
                                'Order #${widget.orderId}\n'
                                'Kitchen: ${widget.kitchenName}\n'
                                'Status: $_currentStatus\n'
                                'Items:\n$itemLines\n'
                                'Total: \$${widget.totalAmount.toStringAsFixed(2)}\n\n'
                                'Thank you for using GoChef!';
                            final box = btnContext.findRenderObject() as RenderBox?;
                            final origin = box != null && box.hasSize
                                ? box.localToGlobal(Offset.zero) & box.size
                                : null;
                            try {
                              await Share.share(
                                receiptText,
                                subject: 'GoChef Receipt #${widget.orderId}',
                                sharePositionOrigin: origin,
                              );
                            } catch (_) {
                              await Clipboard.setData(ClipboardData(text: receiptText));
                              if (btnContext.mounted) {
                                ScaffoldMessenger.of(btnContext).showSnackBar(
                                  const SnackBar(
                                    content: Text('Receipt copied to clipboard!'),
                                    backgroundColor: Colors.green,
                                  ),
                                );
                              }
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white24),
                        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Map coordinates
  LatLng _kitchenLocation = const LatLng(34.1722, -118.3765); // North Hollywood / Kitchen
  LatLng _customerLocation = const LatLng(34.1520, -118.4280); // Customer Dropoff
  LatLng _courierLocation = const LatLng(34.1610, -118.4020); // Live Courier point

  @override
  void initState() {
    super.initState();
    _currentStatus = widget.initialStatus;
    _fetchOrderDetails();
    _startPolling();
    _initCoordinates();
  }

  void _initCoordinates() {
    final kId = int.tryParse(widget.kitchenId) ?? 1;
    // Generate deterministic realistic coordinates based on kitchen ID
    final baseLat = 34.1722 + ((kId % 5) * 0.008);
    final baseLng = -118.3765 - ((kId % 4) * 0.009);
    _kitchenLocation = LatLng(baseLat, baseLng);
    _customerLocation = LatLng(baseLat - 0.022, baseLng - 0.035);
    _updateCourierPosition();
  }

  void _updateCourierPosition() {
    final status = _currentStatus.toLowerCase();
    if (status == 'on_the_way') {
      // Courier is moving halfway between kitchen and customer
      _courierLocation = LatLng(
        (_kitchenLocation.latitude * 0.35) + (_customerLocation.latitude * 0.65),
        (_kitchenLocation.longitude * 0.35) + (_customerLocation.longitude * 0.65),
      );
    } else if (status == 'delivered' || status == 'completed') {
      _courierLocation = _customerLocation;
    } else {
      _courierLocation = _kitchenLocation;
    }
  }

  Future<void> _fetchOrderDetails() async {
    try {
      final orders = await ApiService.getOrders();
      final order = orders.firstWhere((o) => o.id == widget.orderId);
      if (mounted) {
        setState(() {
          _orderItems = order.items;
          _orderType = order.orderType;
          _dineInDate = order.dineInDate ?? '';
          _deliveryAddress = order.deliveryAddress;
          _uberTrackingUrl = order.uberTrackingUrl;
          _isLoadingItems = false;
        });
        _updateCourierPosition();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingItems = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool _isAutoArriveTriggered = false;

  void _startPolling() {
    _timer = Timer.periodic(const Duration(seconds: 5), (timer) {
      _fetchCurrentStatus();
    });
  }

  Future<void> _fetchCurrentStatus() async {
    try {
      final orders = await ApiService.getOrders();
      final currentOrder = orders.firstWhere((o) => o.id == widget.orderId);
      if (mounted && (_currentStatus != currentOrder.status || _orderType != currentOrder.orderType)) {
        setState(() {
          _currentStatus = currentOrder.status;
          _orderType = currentOrder.orderType;
          _dineInDate = currentOrder.dineInDate ?? '';
          _deliveryAddress = currentOrder.deliveryAddress;
          _uberTrackingUrl = currentOrder.uberTrackingUrl;
        });
        _updateCourierPosition();
        
        if (_currentStatus == 'Completed' && !_isAutoArriveTriggered) {
          _isAutoArriveTriggered = true;
          Future.delayed(const Duration(seconds: 1), () {
            if (mounted) {
              RateOrderDialog.show(
                context,
                orderId: widget.orderId,
                kitchenId: int.tryParse(widget.kitchenId),
                kitchenName: widget.kitchenName,
                kitchenAvatar: widget.kitchenAvatar,
              );
            }
          });
        }
      }
    } catch (e) {
      // ignore errors
    }
  }

  bool _isMapReady = false;

  void _fitMapBounds() {
    if (_isMapReady) {
      try {
        final centerLat = (_kitchenLocation.latitude + _customerLocation.latitude) / 2;
        final centerLng = (_kitchenLocation.longitude + _customerLocation.longitude) / 2;
        _mapController.move(LatLng(centerLat, centerLng), 13.0);
      } catch (e) {
        debugPrint('Tracking map move ignored: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    bool isOutForDelivery = ['on_the_way', 'delivered', 'Completed'].contains(_currentStatus);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () {
            if (widget.fromCheckout) {
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (context) => const MainNavigation()),
                (Route<dynamic> route) => false,
              );
            } else {
              Navigator.pop(context);
            }
          },
        ),
        title: const Text('Track Order', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.receipt_long, color: Colors.white),
            tooltip: 'View Receipt',
            onPressed: () => _showReceiptModal(context),
          ),
          IconButton(
            icon: const Icon(Icons.support_agent, color: Colors.orangeAccent),
            tooltip: 'Live Chat Support',
            onPressed: () => SupportHelper.openLiveSupportChat(context, orderId: widget.orderId),
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: () {
              _fetchCurrentStatus();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Refreshing live status...'), duration: Duration(seconds: 1)),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        bottom: true,
        child: Column(
          children: [
            // 1. IN-APP INTERACTIVE DELIVERY MAP VIEW
            SizedBox(
              height: MediaQuery.of(context).size.height > 750 ? 240 : 200,
              width: double.infinity,
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: LatLng(
                        (_kitchenLocation.latitude + _customerLocation.latitude) / 2,
                        (_kitchenLocation.longitude + _customerLocation.longitude) / 2,
                      ),
                      initialZoom: 13.0,
                      minZoom: 5.0,
                      maxZoom: 18.0,
                      onMapReady: () {
                        _isMapReady = true;
                      },
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.drag |
                            InteractiveFlag.pinchZoom |
                            InteractiveFlag.doubleTapZoom,
                      ),
                    ),
                    children: [
                      // Satellite + Road Tiles Layer
                      TileLayer(
                        urlTemplate: 'https://{s}.google.com/vt/lyrs=s&x={x}&y={y}&z={z}',
                        subdomains: const ['mt0', 'mt1', 'mt2', 'mt3'],
                        userAgentPackageName: 'com.astroboomin.gochef',
                      ),
                      TileLayer(
                        urlTemplate: 'https://{s}.google.com/vt/lyrs=h&x={x}&y={y}&z={z}&apistyle=s.t:33|p.v:off,s.t:49|p.v:off,s.e:l.i|p.v:off',
                        subdomains: const ['mt0', 'mt1', 'mt2', 'mt3'],
                        userAgentPackageName: 'com.astroboomin.gochef',
                      ),

                      // Route Polyline
                      PolylineLayer(
                        polylines: [
                          // Soft glow line
                          Polyline(
                            points: [
                              _kitchenLocation,
                              LatLng(
                                (_kitchenLocation.latitude * 0.6) + (_customerLocation.latitude * 0.4),
                                (_kitchenLocation.longitude * 0.4) + (_customerLocation.longitude * 0.6),
                              ),
                              _customerLocation,
                            ],
                            strokeWidth: 6.0,
                            color: Colors.white.withValues(alpha: 0.25),
                          ),
                          // Main clean white route path line
                          Polyline(
                            points: [
                              _kitchenLocation,
                              LatLng(
                                (_kitchenLocation.latitude * 0.6) + (_customerLocation.latitude * 0.4),
                                (_kitchenLocation.longitude * 0.4) + (_customerLocation.longitude * 0.6),
                              ),
                              _customerLocation,
                            ],
                            strokeWidth: 3.5,
                            color: Colors.white,
                          ),
                        ],
                      ),

                      // Markers (Kitchen, Customer, Live Courier)
                      MarkerLayer(
                        markers: [
                          // 1. Kitchen Marker
                          Marker(
                            point: _kitchenLocation,
                            width: 80,
                            height: 80,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 2.5),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.5),
                                        blurRadius: 8,
                                      ),
                                    ],
                                  ),
                                  child: CircleAvatar(
                                    radius: 16,
                                    backgroundImage: NetworkImage(widget.kitchenAvatar.isNotEmpty ? widget.kitchenAvatar : 'https://images.unsplash.com/photo-1577219491135-ce391730fb2c?w=100'),
                                    backgroundColor: AppColors.surfaceContainer,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface.withValues(alpha: 0.95),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: Colors.white24),
                                  ),
                                  child: const Text(
                                    '🍳 Kitchen',
                                    style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // 2. Customer Destination Marker
                          Marker(
                            point: _customerLocation,
                            width: 80,
                            height: 80,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF10B981),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 2.5),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF10B981).withValues(alpha: 0.5),
                                        blurRadius: 8,
                                      ),
                                    ],
                                  ),
                                  child: const Icon(Icons.home, color: Colors.white, size: 18),
                                ),
                                const SizedBox(height: 2),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface.withValues(alpha: 0.95),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.5)),
                                  ),
                                  child: const Text(
                                    '📍 Dropoff',
                                    style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // 3. Live Courier / Driver Marker
                          if (isOutForDelivery)
                            Marker(
                              point: _courierLocation,
                              width: 80,
                              height: 80,
                              child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.white.withValues(alpha: 0.2),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.all(7),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                        border: Border.all(color: Colors.black87, width: 2),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.4),
                                            blurRadius: 8,
                                          ),
                                        ],
                                      ),
                                      child: const Icon(Icons.delivery_dining, color: Colors.black, size: 20),
                                    ),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.9),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: Colors.white24),
                                  ),
                                  child: const Text(
                                    '🛵 Marcus (Driver)',
                                    style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),

                // Top Left: Live ETA Badge
                Positioned(
                  top: 12,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.surface.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white24),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.4),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFF10B981),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _currentStatus == 'on_the_way' ? '🛵 Est. Arrival: 15-20 mins'
                          : _currentStatus == 'Preparing' ? '🍳 Cooking: ~15 mins'
                          : _currentStatus == 'Active' ? '👨‍🍳 Chef Accepted'
                          : _currentStatus == 'Pending' ? '⏳ Waiting for Chef'
                          : isOutForDelivery ? 'Est. Arrival: 15-20 mins' : 'Live Tracking Map',
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),

                // Top Right: Optional Uber External Link Button
                if (_uberTrackingUrl != null && _uberTrackingUrl!.isNotEmpty)
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          if (_uberTrackingUrl != null && _uberTrackingUrl!.isNotEmpty) {
                            if (kIsWeb) {
                              WebJs.openUrl(_uberTrackingUrl!, target: '_blank');
                            } else {
                              launchUrl(Uri.parse(_uberTrackingUrl!), mode: LaunchMode.externalApplication);
                            }
                          }
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Uber Link ↗', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                // Bottom Right: Re-center / Fit Route Button
                Positioned(
                  bottom: 12,
                  right: 12,
                  child: FloatingActionButton.small(
                    heroTag: 'recenter_tracking_map',
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    onPressed: _fitMapBounds,
                    child: const Icon(Icons.crop_free, size: 20),
                  ),
                ),
              ],
            ),
          ),

          // 2. SCROLLABLE DETAILS SECTION
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 60),
              child: Column(
                children: [
                  // Status Header Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.1),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    _currentStatus == 'Cancelled' ? Icons.cancel
                                        : (_currentStatus == 'Completed' ? Icons.check_circle
                                        : (isOutForDelivery ? Icons.delivery_dining : (_currentStatus == 'Pending' ? Icons.hourglass_top : Icons.restaurant))),
                                    color: _currentStatus == 'Cancelled' ? Colors.redAccent : Colors.white,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _currentStatus == 'Cancelled' ? 'ORDER CANCELLED'
                                      : _currentStatus == 'pending_payment' ? 'PENDING PAYMENT'
                                      : _currentStatus == 'Pending' ? 'WAITING FOR CHEF'
                                      : _currentStatus == 'Active' ? 'ORDER ACCEPTED'
                                      : _currentStatus == 'Preparing' ? 'PREPARING FOOD'
                                      : _currentStatus == 'Ready' ? 'FOOD READY'
                                      : _currentStatus == 'on_the_way' ? 'OUT FOR DELIVERY'
                                      : (_currentStatus == 'Completed' || _currentStatus == 'delivered') ? 'DELIVERED'
                                      : _currentStatus.toUpperCase(),
                                      style: AppTextStyles.headlineMd(color: _currentStatus == 'Cancelled' ? Colors.redAccent : Colors.white).copyWith(fontSize: 16, fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _currentStatus == 'Cancelled' ? 'This order has been cancelled.'
                                      : _currentStatus == 'pending_payment' ? 'Waiting for payment confirmation...'
                                      : _currentStatus == 'Pending' ? 'Waiting for the chef to accept your order.'
                                      : _currentStatus == 'Active' ? 'The chef has accepted your order.'
                                      : _currentStatus == 'Preparing' ? 'The chef is cooking and preparing your meal.'
                                      : _currentStatus == 'Ready' ? 'Food is ready and waiting for courier pickup.'
                                      : _currentStatus == 'on_the_way' ? 'Courier is delivering your meal!'
                                      : (_currentStatus == 'Completed' || _currentStatus == 'delivered') ? 'Delivered! Enjoy your food.'
                                      : 'Status: $_currentStatus',
                                      style: AppTextStyles.labelSm(color: Colors.white70),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.white24),
                              ),
                              child: Text(
                                widget.orderId,
                                style: AppTextStyles.labelMono(color: Colors.white).copyWith(fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Quick Actions: View Receipt & Cancel Order
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _showReceiptModal(context),
                          icon: const Icon(Icons.receipt_long, size: 18, color: Colors.white),
                          label: const Text('View Receipt', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            side: const BorderSide(color: Colors.white24),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            backgroundColor: Colors.white.withValues(alpha: 0.05),
                          ),
                        ),
                      ),
                      if (_canCancel) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _isCancelling ? null : _handleCancelOrder,
                            icon: _isCancelling
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.redAccent))
                                : const Icon(Icons.cancel_outlined, size: 18, color: Colors.redAccent),
                            label: Text(
                              _isCancelling ? 'Cancelling...' : 'Cancel Order',
                              style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: BorderSide(color: Colors.redAccent.withValues(alpha: 0.5)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              backgroundColor: Colors.redAccent.withValues(alpha: 0.08),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Driver Card (When out for delivery)
                  if (isOutForDelivery) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.15)),
                      ),
                      child: Row(
                        children: [
                          Stack(
                            children: [
                              const CircleAvatar(
                                radius: 26,
                                backgroundImage: NetworkImage('https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=150'),
                              ),
                              Positioned(
                                bottom: 0,
                                right: 0,
                                child: Container(
                                  width: 13,
                                  height: 13,
                                  decoration: BoxDecoration(
                                    color: Colors.green,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: AppColors.surface, width: 2),
                                  ),
                                ),
                              )
                            ],
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Marcus (Uber Courier)', style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 15)),
                                Row(
                                  children: [
                                    const Icon(Icons.electric_moped, color: AppColors.onSurfaceVariant, size: 15),
                                    const SizedBox(width: 4),
                                    Text('E-Bike • 4.9 ★ (1,240 deliveries)', style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant)),
                                  ],
                                )
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.phone, color: AppColors.primary),
                            onPressed: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Calling Courier (+1 555-0199)...')),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _currentStatus == 'Completed' ? null : () async {
                          await ApiService.updateOrderStatus(widget.orderId, 'Completed');
                          if (!context.mounted) return;
                          setState(() {
                            _currentStatus = 'Completed';
                          });
                          RateOrderDialog.show(
                            context,
                            orderId: widget.orderId,
                            kitchenId: int.tryParse(widget.kitchenId),
                            kitchenName: widget.kitchenName,
                            kitchenAvatar: widget.kitchenAvatar,
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _currentStatus == 'Completed' ? AppColors.surfaceContainerHigh : const Color(0xFF10B981),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: Text(
                          _currentStatus == 'Completed' ? 'ORDER COMPLETED - THANKS!' : 'MARK AS ARRIVED', 
                          style: AppTextStyles.labelMono(
                            color: Colors.white,
                          ).copyWith(fontSize: 15, fontWeight: FontWeight.bold)
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Timeline Details
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.1)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Order Timeline', style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 16)),
                        const SizedBox(height: 24),

                        // Step 1: Order Placed
                        _buildTimelineStep(
                          time: '',
                          title: 'Order Placed',
                          desc: ['Pending', 'Active', 'Preparing', 'Ready', 'on_the_way', 'delivered', 'Completed'].contains(_currentStatus)
                              ? 'Payment received. Order sent to kitchen.'
                              : 'Order created.',
                          status: ['Pending', 'Active', 'Preparing', 'Ready', 'on_the_way', 'delivered', 'Completed'].contains(_currentStatus) ? 'done' : 'active',
                        ),

                        if (_currentStatus == 'Cancelled') ...[
                          _buildTimelineLine(),
                          _buildTimelineStep(
                            time: '',
                            title: 'Order Cancelled',
                            desc: 'This order was cancelled and payment has been refunded.',
                            status: 'done',
                          ),
                        ],

                        if (_currentStatus != 'Cancelled') ...[
                          if (_orderType == 'dine_in') ...[
                            _buildTimelineLine(dim: !['Active', 'Preparing', 'Ready', 'Completed'].contains(_currentStatus)),
                            _buildTimelineStep(
                              time: '',
                              title: 'Chef Confirmation',
                              desc: ['Active', 'Preparing', 'Ready', 'Completed'].contains(_currentStatus)
                                  ? 'Chef has confirmed and accepted your table booking.'
                                  : 'Waiting for Chef to accept your booking.',
                              status: ['Active', 'Preparing', 'Ready', 'Completed'].contains(_currentStatus)
                                  ? 'done'
                                  : (_currentStatus == 'Pending' ? 'active' : 'upcoming'),
                            ),
                            _buildTimelineLine(dim: !['Preparing', 'Ready', 'Completed'].contains(_currentStatus)),
                            _buildTimelineStep(
                              time: '',
                              title: 'Chef is Preparing',
                              desc: 'Chef is preparing your table and meal.',
                              status: ['Ready', 'Completed'].contains(_currentStatus) ? 'done' : ((['Active', 'Preparing'].contains(_currentStatus)) ? 'active' : 'upcoming'),
                            ),
                            _buildTimelineLine(dim: !['Completed'].contains(_currentStatus)),
                            _buildTimelineStep(
                              time: '',
                              title: 'Ready to Eat',
                              desc: 'Your table and food are ready!',
                              status: ['Completed'].contains(_currentStatus) ? 'active' : 'upcoming',
                            ),
                          ] else ...[
                            // 1 -> 2: Chef Acceptance
                            _buildTimelineLine(dim: !['Active', 'Preparing', 'Ready', 'on_the_way', 'delivered', 'Completed'].contains(_currentStatus)),
                            _buildTimelineStep(
                              time: '',
                              title: 'Chef Confirmation',
                              desc: ['Active', 'Preparing', 'Ready', 'on_the_way', 'delivered', 'Completed'].contains(_currentStatus)
                                  ? 'Chef has accepted your order.'
                                  : 'Waiting for Chef ${widget.kitchenName} to accept the order.',
                              status: ['Active', 'Preparing', 'Ready', 'on_the_way', 'delivered', 'Completed'].contains(_currentStatus)
                                  ? 'done'
                                  : (_currentStatus == 'Pending' ? 'active' : 'upcoming'),
                            ),

                            // 2 -> 3: Chef Cooking / Preparing
                            _buildTimelineLine(dim: !['Preparing', 'Ready', 'on_the_way', 'delivered', 'Completed'].contains(_currentStatus)),
                            _buildTimelineStep(
                              time: '',
                              title: 'Chef is Preparing',
                              desc: ['Ready', 'on_the_way', 'delivered', 'Completed'].contains(_currentStatus)
                                  ? 'Food cooked and packed.'
                                  : (_currentStatus == 'Preparing'
                                      ? 'Artisan cooking & plating in progress.'
                                      : (_currentStatus == 'Active' ? 'Order accepted. Chef will start cooking shortly.' : 'Waiting for kitchen preparation.')),
                              status: ['Ready', 'on_the_way', 'delivered', 'Completed'].contains(_currentStatus)
                                  ? 'done'
                                  : (_currentStatus == 'Preparing' ? 'active' : 'upcoming'),
                            ),

                            // 3 -> 4: Food Ready & Waiting for Courier
                            _buildTimelineLine(dim: !['Ready', 'on_the_way', 'delivered', 'Completed'].contains(_currentStatus)),
                            _buildTimelineStep(
                              time: '',
                              title: 'Waiting for Courier',
                              desc: ['on_the_way', 'delivered', 'Completed'].contains(_currentStatus)
                                  ? 'Uber courier picked up your order.'
                                  : (_currentStatus == 'Ready' ? 'Food is ready & waiting for Uber courier pickup.' : 'Courier will be dispatched when food is ready.'),
                              status: ['on_the_way', 'delivered', 'Completed'].contains(_currentStatus)
                                  ? 'done'
                                  : (_currentStatus == 'Ready' ? 'active' : 'upcoming'),
                            ),

                            // 4 -> 5: Out for Delivery
                            _buildTimelineLine(dim: !['on_the_way', 'delivered', 'Completed'].contains(_currentStatus)),
                            _buildTimelineStep(
                              time: '',
                              title: 'Out for Delivery',
                              desc: ['delivered', 'Completed'].contains(_currentStatus)
                                  ? 'Order delivered to your address.'
                                  : (_currentStatus == 'on_the_way'
                                      ? 'Your food is on the way with Uber courier!'
                                      : 'Courier delivery updates will appear here.'),
                              status: ['delivered', 'Completed'].contains(_currentStatus)
                                  ? 'done'
                                  : (_currentStatus == 'on_the_way' ? 'active' : 'upcoming'),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),

                  if (['Completed', 'Delivered'].contains(_currentStatus)) ...[
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.amber.withValues(alpha: 0.2),
                            Colors.amber.withValues(alpha: 0.05),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        children: [
                          const Text(
                            'Enjoyed your meal? ⭐',
                            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Show your appreciation! Leave a review & tip your home chef and courier.',
                            style: TextStyle(color: Colors.white70, fontSize: 12),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            height: 44,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.amber,
                                foregroundColor: Colors.black,
                                elevation: 0,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              icon: const Icon(Icons.star, color: Colors.black, size: 20),
                              label: const Text(
                                'Rate Experience & Tip Chef',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              onPressed: () {
                                RateOrderDialog.show(
                                  context,
                                  orderId: widget.orderId,
                                  kitchenId: int.tryParse(widget.kitchenId),
                                  kitchenName: widget.kitchenName,
                                  kitchenAvatar: widget.kitchenAvatar,
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 20),

                  // Order Details Summary Accordion
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainer,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.1)),
                    ),
                    child: Theme(
                      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        onExpansionChanged: (expanded) {
                          setState(() {
                            isDetailsExpanded = expanded;
                          });
                        },
                        leading: const Icon(Icons.receipt_long, color: AppColors.primary),
                        title: Text(
                          'Order #${widget.orderId}\n${widget.kitchenName}',
                          style: AppTextStyles.bodyLg(color: AppColors.onSurface).copyWith(fontWeight: FontWeight.bold),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('\$${widget.totalAmount.toStringAsFixed(2)}', style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 16)),
                            const SizedBox(width: 8),
                            const Icon(Icons.expand_more, color: AppColors.onSurfaceVariant),
                          ],
                        ),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              border: Border(top: BorderSide(color: AppColors.outlineVariant.withValues(alpha: 0.1))),
                            ),
                            child: Column(
                              children: [
                                if (_isLoadingItems)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 16),
                                    child: CircularProgressIndicator(color: AppColors.primary),
                                  ),
                                if (!_isLoadingItems && _orderItems != null)
                                  ..._orderItems!.map((item) => Padding(
                                    padding: const EdgeInsets.only(bottom: 16),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(8),
                                          child: item.image.isNotEmpty 
                                            ? Image.network(item.image, width: 48, height: 48, fit: BoxFit.cover,
                                                errorBuilder: (context, error, stackTrace) => _buildFallbackImage())
                                            : _buildFallbackImage(),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('${item.quantity}x ${item.name}', style: AppTextStyles.bodyMd(color: Colors.white).copyWith(fontWeight: FontWeight.bold)),
                                              if (item.options.isNotEmpty)
                                                Padding(
                                                  padding: const EdgeInsets.only(top: 4),
                                                  child: Text(item.options, style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant)),
                                                ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Text('\$${item.price.toStringAsFixed(2)}', style: AppTextStyles.bodyMd(color: Colors.white)),
                                      ],
                                    ),
                                  )),
                                if (!_isLoadingItems && _orderItems == null)
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text('${widget.itemsCount}x Items', style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant).copyWith(fontSize: 12)),
                                      Text('\$${widget.totalAmount.toStringAsFixed(2)}', style: AppTextStyles.bodyMd(color: Colors.white).copyWith(fontSize: 12)),
                                    ],
                                  ),
                                const SizedBox(height: 12),
                                Divider(color: AppColors.outlineVariant.withValues(alpha: 0.1)),
                                const SizedBox(height: 12),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('Total', style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 16)),
                                    Text('\$${widget.totalAmount.toStringAsFixed(2)}', style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 16)),
                                  ],
                                ),
                                if (_deliveryAddress.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  Divider(color: AppColors.outlineVariant.withValues(alpha: 0.1)),
                                  const SizedBox(height: 8),
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Icon(Icons.location_on_outlined, size: 16, color: AppColors.primary),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Dropoff Address: $_deliveryAddress',
                                          style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                                if (_orderType == 'dine_in' && _dineInDate.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  Divider(color: AppColors.outlineVariant.withValues(alpha: 0.1)),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      const Icon(Icons.table_restaurant_outlined, size: 16, color: AppColors.primary),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Reservation: $_dineInDate',
                                          style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          )
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 30),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

  Widget _buildFallbackImage() {
    return Container(
      width: 48, 
      height: 48, 
      color: AppColors.surfaceContainerHighest, 
      child: const Icon(Icons.fastfood, size: 24, color: AppColors.onSurfaceVariant),
    );
  }

  Widget _buildTimelineStep({required String time, required String title, required String desc, required String status}) {
    bool isDone = status == 'done';
    bool isActive = status == 'active';
    bool isUpcoming = status == 'upcoming';
    
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          margin: const EdgeInsets.only(top: 4),
          decoration: BoxDecoration(
            color: isDone ? Colors.white : (isActive ? AppColors.surfaceContainerHigh : AppColors.surfaceContainer),
            shape: BoxShape.circle,
            border: Border.all(
              color: isDone ? Colors.white : (isActive ? Colors.white : Colors.white24),
              width: 2,
            ),
            boxShadow: isDone
                ? [BoxShadow(color: Colors.white.withValues(alpha: 0.25), spreadRadius: 3, blurRadius: 6)]
                : null,
          ),
          child: isDone
              ? const Icon(Icons.check, color: Colors.black, size: 14)
              : (isActive ? Center(child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle))) : null),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Opacity(
            opacity: isUpcoming ? 0.35 : 1.0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (time.isNotEmpty) ...[
                  Text(time, style: AppTextStyles.labelMono(color: isUpcoming ? Colors.white38 : Colors.white70).copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 2),
                ],
                Text(
                  title, 
                  style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 3),
                Text(
                  desc,
                  style: AppTextStyles.bodyMd(
                    color: isUpcoming ? Colors.white38 : Colors.white70,
                  ).copyWith(fontSize: 13),
                ),
              ],
            ),
          ),
        )
      ],
    );
  }

  Widget _buildTimelineLine({bool dim = false}) {
    return Container(
      margin: const EdgeInsets.only(left: 11),
      width: 2,
      height: 28,
      color: dim ? Colors.white.withValues(alpha: 0.1) : Colors.white70,
    );
  }
}
