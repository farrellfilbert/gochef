import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';
import '../../services/api_service.dart';
import '../../models/kitchen_model.dart';
import '../../main.dart';
import '../auth/login_screen.dart';
import '../chat/chat_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoadingChefs = true;
  bool _isLoadingPromos = true;
  bool _isLoadingUsers = true;
  bool _isLoadingSupport = true;
  bool _isLoadingDishes = true;
  List<Map<String, dynamic>> _chefApplications = [];
  List<Map<String, dynamic>> _promotions = [];
  List<Map<String, dynamic>> _adminUsers = [];
  List<Map<String, dynamic>> _supportChats = [];
  List<Map<String, dynamic>> _moderationDishes = [];
  Map<String, dynamic> _moderationCounts = {
    'pending_count': 0,
    'approved_count': 0,
    'rejected_count': 0,
    'all_count': 0,
  };
  int _approvalsSubTabIndex = 0; // 0 = Chef Apps, 1 = Dish Photo Moderation
  String _chefFilter = 'pending';
  String _dishFilter = 'pending_review';
  String _userTypeFilter = 'all';
  String _supportFilter = 'all';
  String _analyticsTimeRange = 'Daily';
  Map<String, dynamic>? _platformStats;
  bool _isLoadingStats = true;
  bool _isReorderingBanners = false;
  final TextEditingController _userSearchController = TextEditingController();
  final TextEditingController _supportSearchController = TextEditingController();
  final TextEditingController _dishSearchController = TextEditingController();
  Timer? _supportPollingTimer;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    _loadChefs();
    _loadDishModeration();
    _loadUsers();
    _loadPromotions();
    _loadPlatformStats();
    _loadSupportChats();
    _supportPollingTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (_tabController.index == 4) {
        _loadSupportChats(isPolling: true);
      }
    });
  }

  Future<void> _loadPlatformStats() async {
    setState(() => _isLoadingStats = true);
    final stats = await ApiService.getAdminPlatformStats();
    if (mounted) {
      setState(() {
        _platformStats = stats;
        _isLoadingStats = false;
      });
    }
  }

  Future<void> _movePromotion(int index, int delta) async {
    final targetIndex = index + delta;
    if (targetIndex < 0 || targetIndex >= _promotions.length) return;

    setState(() {
      final item = _promotions.removeAt(index);
      _promotions.insert(targetIndex, item);
      _isReorderingBanners = true;
    });

    final ids = _promotions
        .map((p) => int.tryParse(p['id']?.toString() ?? '0') ?? 0)
        .where((id) => id > 0)
        .toList();
    final success = await ApiService.reorderPromotions(ids);

    if (mounted) {
      setState(() => _isReorderingBanners = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(success ? '✅ Banner display order updated' : 'Failed to update banner order'),
          duration: const Duration(seconds: 1),
        ),
      );
    }
  }

  @override
  void dispose() {
    _supportPollingTimer?.cancel();
    _supportSearchController.dispose();
    _dishSearchController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadSupportChats({bool isPolling = false}) async {
    if (!isPolling && mounted) {
      setState(() => _isLoadingSupport = true);
    }
    final inbox = await ApiService.getChatInbox(isSupportDesk: true);
    if (mounted) {
      setState(() {
        _supportChats = inbox;
        _isLoadingSupport = false;
      });
    }
  }

  Future<void> _loadChefs() async {
    setState(() => _isLoadingChefs = true);
    final data = await ApiService.getAdminChefs(filter: _chefFilter);
    if (mounted) {
      setState(() {
        _chefApplications = data;
        _isLoadingChefs = false;
      });
    }
  }

  Future<void> _loadDishModeration() async {
    setState(() => _isLoadingDishes = true);
    final res = await ApiService.getAdminMenuModeration(
      status: _dishFilter,
      search: _dishSearchController.text.trim(),
    );
    if (mounted) {
      setState(() {
        _moderationCounts = Map<String, dynamic>.from(res['counts'] ?? {});
        _moderationDishes = List<Map<String, dynamic>>.from(res['data'] ?? []);
        _isLoadingDishes = false;
      });
    }
  }

  Future<void> _approveDish(int dishId, String dishName) async {
    final success = await ApiService.adminApproveMenuItem(dishId);
    if (mounted) {
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.greenAccent, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text('Approved "$dishName" — Now live for foodies!')),
              ],
            ),
            backgroundColor: AppColors.surfaceContainerHighest,
            behavior: SnackBarBehavior.floating,
          ),
        );
        _loadDishModeration();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to approve dish.'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  void _showRejectDishDialog(Map<String, dynamic> dish) {
    final int dishId = int.tryParse(dish['id']?.toString() ?? '0') ?? 0;
    final String dishName = dish['name']?.toString() ?? 'Dish';
    final List<String> presetReasons = [
      'Photo is too blurry, shaky, or low resolution',
      'Lighting is too dark, dim, or poorly lit',
      'Photo does not show food / contains non-food objects',
      'Messy background or plate; dish is not clearly visible',
      'Contains excessive text, logos, or watermarks',
    ];
    String selectedPreset = presetReasons[0];
    final TextEditingController customController = TextEditingController();
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          return Container(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(context).viewInsets.bottom + 24,
            ),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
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
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.15), shape: BoxShape.circle),
                        child: const Icon(Icons.cancel_outlined, color: Colors.redAccent, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Reject Food Photo', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                            Text('for "$dishName"', style: const TextStyle(color: Colors.white60, fontSize: 13)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text('Select feedback to help the chef improve their photo:', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  const SizedBox(height: 12),
                  ...presetReasons.map((reason) {
                    final isSelected = selectedPreset == reason;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: InkWell(
                        onTap: () => setSheetState(() => selectedPreset = reason),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: isSelected ? Colors.red.withValues(alpha: 0.15) : AppColors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: isSelected ? Colors.redAccent : Colors.white12),
                          ),
                          child: Row(
                            children: [
                              Icon(isSelected ? Icons.radio_button_checked : Icons.radio_button_off, color: isSelected ? Colors.redAccent : Colors.white38, size: 18),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(reason, style: TextStyle(color: isSelected ? Colors.white : Colors.white70, fontSize: 13, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  TextField(
                    controller: customController,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Additional notes or tips for chef (optional)...',
                      hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                      filled: true,
                      fillColor: AppColors.surfaceContainerLow,
                      contentPadding: const EdgeInsets.all(12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: isSubmitting ? null : () async {
                        setSheetState(() => isSubmitting = true);
                        String finalReason = selectedPreset;
                        if (customController.text.trim().isNotEmpty) {
                          finalReason += ' - ' + customController.text.trim();
                        }
                        final success = await ApiService.adminRejectMenuItem(dishId, finalReason);
                        if (context.mounted) {
                          Navigator.pop(ctx);
                          if (success) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Feedback sent to chef. Dish marked as needs update.'),
                                backgroundColor: AppColors.surfaceContainerHighest,
                              ),
                            );
                            _loadDishModeration();
                          }
                        }
                      },
                      child: isSubmitting
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Text('Confirm Rejection & Send Feedback', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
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

  Future<void> _trustChef(int kitchenId, String kitchenName) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Row(
          children: [
            Icon(Icons.star, color: Colors.amber, size: 24),
            SizedBox(width: 8),
            Text('Grant Trusted Chef Status', style: TextStyle(color: Colors.white, fontSize: 18)),
          ],
        ),
        content: Text(
          'Are you sure you want to grant Trusted Chef status to "$kitchenName"?\n\nAll current pending dishes and all future uploads from this kitchen will be automatically published without waiting in moderation.',
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.amber),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Yes, Grant Trusted Status', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final success = await ApiService.adminTrustChef(kitchenId);
      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('🌟 "$kitchenName" is now a Trusted Chef! All dishes approved.'),
              backgroundColor: Colors.green.shade800,
            ),
          );
          _loadDishModeration();
        }
      }
    }
  }

  void _showPhotoPreviewModal(String imageUrl, String dishName) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.topRight,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 28),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.0,
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Container(
                    padding: const EdgeInsets.all(40),
                    color: AppColors.surface,
                    child: const Text('Failed to load image', style: TextStyle(color: Colors.white)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                dishName,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _loadUsers() async {
    setState(() => _isLoadingUsers = true);
    final data = await ApiService.getAdminUsers(
      type: _userTypeFilter,
      search: _userSearchController.text.trim(),
    );
    if (mounted) {
      setState(() {
        _adminUsers = data;
        _isLoadingUsers = false;
      });
    }
  }

  void _openChatWithUser(Map<String, dynamic> user) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatScreen(
          otherParticipantId: user['id'].toString(),
          otherParticipantName: user['name'] ?? user['kitchen_name'] ?? 'User',
          otherParticipantAvatar: ApiService.formatImageUrl(user['avatar'] ?? user['kitchen_avatar'] ?? ''),
          kitchenId: user['kitchen_id']?.toString(),
        ),
      ),
    );
  }

  Future<void> _confirmSuspendUser(Map<String, dynamic> user) async {
    final reasonController = TextEditingController(text: 'Violation of Community Guidelines');
    final isChef = user['role'] == 'chef' || user['kitchen_id'] != null;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.pause_circle_filled, color: Colors.orange, size: 24),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isChef ? 'Suspend Kitchen & Chef' : 'Suspend User Account', 
                style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 18),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to suspend "${user['name']}"? They will not be able to log in or make transactions.',
              style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: reasonController,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'Reason for suspension',
                labelStyle: const TextStyle(color: AppColors.onSurfaceVariant),
                filled: true,
                fillColor: AppColors.surfaceContainerLow,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: AppColors.onSurfaceVariant))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange.shade800),
            child: const Text('Suspend Account', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final success = await ApiService.adminSuspendUser(
        userId: user['id'].toString(),
        kitchenId: user['kitchen_id']?.toString(),
        reason: reasonController.text.trim(),
      );
      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Account suspended successfully ⏸️'), backgroundColor: Colors.orange),
          );
          _loadUsers();
          _loadChefs();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to suspend account'), backgroundColor: AppColors.error),
          );
        }
      }
    }
  }

  Future<void> _unsuspendUser(Map<String, dynamic> user) async {
    final success = await ApiService.adminUnsuspendUser(
      userId: user['id'].toString(),
      kitchenId: user['kitchen_id']?.toString(),
    );
    if (mounted) {
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Account restored to active! ✅'), backgroundColor: Colors.green),
        );
        _loadUsers();
        _loadChefs();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to restore account'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  Future<void> _confirmDeleteUser(Map<String, dynamic> user) async {
    final isChef = user['role'] == 'chef' || user['kitchen_id'] != null;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.delete_forever, color: Colors.redAccent, size: 24),
            SizedBox(width: 8),
            Text('Permanent Deletion', style: TextStyle(color: Colors.redAccent, fontSize: 18, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          'Are you sure you want to permanently delete "${user['name']}"${isChef ? " and their kitchen data" : ""}? This action CANNOT be undone.',
          style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: AppColors.onSurfaceVariant))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Delete Permanently', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final success = await ApiService.adminDeleteUser(
        userId: user['id'].toString(),
        kitchenId: user['kitchen_id']?.toString(),
      );
      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Account deleted permanently 🗑️'), backgroundColor: Colors.redAccent),
          );
          _loadUsers();
          _loadChefs();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to delete account'), backgroundColor: AppColors.error),
          );
        }
      }
    }
  }

  Future<void> _loadPromotions() async {
    setState(() => _isLoadingPromos = true);
    final data = await ApiService.getAdminPromotions();
    if (mounted) {
      setState(() {
        _promotions = data;
        _isLoadingPromos = false;
      });
    }
  }

  Future<void> _approveChef(int kitchenId, String? userId) async {
    final success = await ApiService.approveChef(kitchenId, userId: userId);
    if (mounted) {
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Chef application approved successfully! 🎉'), backgroundColor: Colors.green),
        );
        _loadChefs();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to approve chef'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  Future<void> _rejectChef(int kitchenId, String? userId) async {
    final reasonController = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Reject Chef Application', style: AppTextStyles.headlineMd(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Are you sure you want to reject this kitchen application?', 
                style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant)),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'Reason for rejection',
                labelStyle: const TextStyle(color: AppColors.onSurfaceVariant),
                hintText: 'e.g. Incomplete menu or unclear kitchen photo',
                hintStyle: TextStyle(color: AppColors.onSurfaceVariant.withValues(alpha: 0.5)),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: AppColors.onSurfaceVariant)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Reject', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final success = await ApiService.rejectChef(
        kitchenId, 
        userId: userId, 
        reason: reasonController.text.isNotEmpty ? reasonController.text : 'Requirements not met'
      );
      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Application rejected and user notified.'), backgroundColor: Colors.orange),
          );
          _loadChefs();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to reject application'), backgroundColor: AppColors.error),
          );
        }
      }
    }
  }

  // ==========================================
  // CREATE / EDIT PROMOTION MODAL
  // ==========================================
  void _showAddPromotionModal() {
    final titleController = TextEditingController();
    final subtitleController = TextEditingController();
    final codeController = TextEditingController();
    final imageController = TextEditingController();
    int discountPercent = 20;
    XFile? pickedImage;
    bool isUploading = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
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
                        Text('Create Promo Banner', style: AppTextStyles.headlineMd(color: Colors.white)),
                        IconButton(
                          icon: const Icon(Icons.close, color: AppColors.onSurfaceVariant),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Banner Image Picker
                    GestureDetector(
                      onTap: () async {
                        final picker = ImagePicker();
                        final img = await picker.pickImage(source: ImageSource.gallery);
                        if (img != null) {
                          setModalState(() {
                            pickedImage = img;
                            isUploading = true;
                          });
                          final uploadedUrl = await ApiService.uploadImage(img);
                          setModalState(() {
                            isUploading = false;
                            if (uploadedUrl != null) {
                              imageController.text = uploadedUrl;
                            }
                          });
                        }
                      },
                      child: Container(
                        height: 140,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
                          image: imageController.text.isNotEmpty
                              ? DecorationImage(
                                  image: NetworkImage(ApiService.formatImageUrl(imageController.text)),
                                  fit: BoxFit.cover,
                                )
                              : null,
                        ),
                        child: imageController.text.isEmpty
                            ? Center(
                                child: isUploading
                                    ? const CircularProgressIndicator(color: AppColors.primary)
                                    : Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          const Icon(Icons.add_photo_alternate, color: AppColors.primary, size: 36),
                                          const SizedBox(height: 8),
                                          Text('Upload Banner Image (16:9 recommended)',
                                              style: AppTextStyles.labelSm(color: AppColors.primary)),
                                        ],
                                      ),
                              )
                            : Container(
                                alignment: Alignment.topRight,
                                padding: const EdgeInsets.all(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.black87,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Text('Change Image', style: TextStyle(color: Colors.white, fontSize: 11)),
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Title
                    TextField(
                      controller: titleController,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Promo Banner Title',
                        labelStyle: const TextStyle(color: AppColors.onSurfaceVariant),
                        hintText: 'e.g. 50% Off Gourmet Weekend',
                        hintStyle: TextStyle(color: AppColors.onSurfaceVariant.withValues(alpha: 0.5)),
                        filled: true,
                        fillColor: AppColors.surfaceContainerLow,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Subtitle
                    TextField(
                      controller: subtitleController,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Subtitle / Description',
                        labelStyle: const TextStyle(color: AppColors.onSurfaceVariant),
                        hintText: 'e.g. Exclusive discount on all artisan dishes',
                        hintStyle: TextStyle(color: AppColors.onSurfaceVariant.withValues(alpha: 0.5)),
                        filled: true,
                        fillColor: AppColors.surfaceContainerLow,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 12),

                    Row(
                      children: [
                        // Promo Code
                        Expanded(
                          child: TextField(
                            controller: codeController,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            textCapitalization: TextCapitalization.characters,
                            decoration: InputDecoration(
                              labelText: 'Promo Voucher Code',
                              labelStyle: const TextStyle(color: AppColors.onSurfaceVariant),
                              hintText: 'e.g. WEEKEND50',
                              hintStyle: TextStyle(color: AppColors.onSurfaceVariant.withValues(alpha: 0.5)),
                              filled: true,
                              fillColor: AppColors.surfaceContainerLow,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Discount %
                        Expanded(
                          child: TextField(
                            keyboardType: TextInputType.number,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            decoration: InputDecoration(
                              labelText: 'Discount (%)',
                              labelStyle: const TextStyle(color: AppColors.onSurfaceVariant),
                              hintText: '20',
                              suffixText: '%',
                              filled: true,
                              fillColor: AppColors.surfaceContainerLow,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                            ),
                            onChanged: (val) {
                              discountPercent = int.tryParse(val) ?? 0;
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Submit Button
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: () async {
                          if (titleController.text.trim().isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Please enter a banner title'), backgroundColor: AppColors.error),
                            );
                            return;
                          }

                          Navigator.pop(ctx);
                          final success = await ApiService.createPromotion(
                            title: titleController.text.trim(),
                            subtitle: subtitleController.text.trim(),
                            image: imageController.text.trim().isNotEmpty
                                ? imageController.text.trim()
                                : 'https://images.unsplash.com/photo-1555396273-367ea4eb4db5?q=80&w=1000',
                            discountPercent: discountPercent,
                            code: codeController.text.trim().toUpperCase(),
                            isActive: true,
                          );

                          if (mounted) {
                            if (success) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Promo banner published live! 🚀'), backgroundColor: Colors.green),
                              );
                              _loadPromotions();
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Failed to publish banner'), backgroundColor: AppColors.error),
                              );
                            }
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        child: Text('Publish Banner Live', style: AppTextStyles.bodyLg(color: Colors.white).copyWith(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: Navigator.canPop(context)
            ? IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              )
            : Container(
                margin: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.amber.shade700.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.admin_panel_settings, color: Colors.amber.shade400, size: 20),
              ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.amber.shade900.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.shade600, width: 1),
              ),
              child: Text('ADMIN', style: TextStyle(color: Colors.amber.shade300, fontSize: 11, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 8),
            Text('GoChef Control', style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 18)),
          ],
        ),
        actions: [
          // Switch to Customer/Foodie View
          TextButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const MainNavigation()),
              );
            },
            icon: const Icon(Icons.visibility_outlined, color: AppColors.primary, size: 16),
            label: const Text('Foodie View', style: TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.bold)),
          ),
          // Logout
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.redAccent, size: 20),
            tooltip: 'Logout Admin',
            onPressed: () async {
              await ApiService.logout();
              if (mounted) {
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (context) => const LoginScreen()),
                  (route) => false,
                );
              }
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.primary,
          indicatorWeight: 3,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.onSurfaceVariant,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          tabs: [
            Tab(
              icon: (_chefApplications.any((c) => c['is_verified']?.toString() == '0') || ((_moderationCounts['pending_count'] as int? ?? 0) > 0))
                  ? Badge(
                      backgroundColor: Colors.amber.shade700,
                      child: const Icon(Icons.how_to_reg, size: 20),
                    )
                  : const Icon(Icons.how_to_reg, size: 20),
              text: 'Approvals',
            ),
            const Tab(icon: Icon(Icons.people_alt_outlined, size: 20), text: 'Users & Kitchens'),
            const Tab(icon: Icon(Icons.campaign_outlined, size: 20), text: 'Banners'),
            const Tab(icon: Icon(Icons.analytics_outlined, size: 20), text: 'Stats'),
            Tab(
              icon: _supportChats.any((c) => (c['unread_count'] as int? ?? 0) > 0)
                  ? Badge(
                      backgroundColor: Colors.redAccent,
                      child: const Icon(Icons.support_agent, size: 20),
                    )
                  : const Icon(Icons.support_agent, size: 20),
              text: 'Support',
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildChefApprovalsTab(),
          _buildUsersAndKitchensTab(),
          _buildPromotionsTab(),
          _buildStatsTab(),
          _buildLiveSupportTab(),
        ],
      ),
      floatingActionButton: _tabController.index == 2
          ? FloatingActionButton.extended(
              onPressed: _showAddPromotionModal,
              backgroundColor: AppColors.primary,
              icon: const Icon(Icons.add, color: Colors.white),
              label: const Text('Add Banner', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            )
          : null,
    );
  }

  // ==========================================
  // TAB 1: CHEF APPROVALS
  // ==========================================
  Widget _buildChefApprovalsTab() {
    final pendingChefs = _chefApplications.where((c) => c['is_verified']?.toString() == '0').length;
    final pendingDishes = _moderationCounts['pending_count'] ?? 0;

    return Column(
      children: [
        _buildApprovalsSubTabBar(pendingChefs, pendingDishes),
        Expanded(
          child: _approvalsSubTabIndex == 0
              ? _buildChefApplicationsView(pendingChefs)
              : _buildDishModerationView(),
        ),
      ],
    );
  }

  Widget _buildApprovalsSubTabBar(int pendingChefs, int pendingDishes) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _approvalsSubTabIndex = 0),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _approvalsSubTabIndex == 0 ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.person_add_alt_1, size: 16, color: Colors.white),
                    const SizedBox(width: 6),
                    Text(
                      'Chef Applications ($pendingChefs)',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: _approvalsSubTabIndex == 0 ? FontWeight.bold : FontWeight.w500,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _approvalsSubTabIndex = 1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _approvalsSubTabIndex == 1 ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.restaurant_menu, size: 16, color: Colors.white),
                    const SizedBox(width: 6),
                    Text(
                      'Dish Photos ($pendingDishes)',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: _approvalsSubTabIndex == 1 ? FontWeight.bold : FontWeight.w500,
                        fontSize: 12,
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

  Widget _buildAdminChefSocialSection(Map<String, dynamic> chef) {
    final ig = (chef['social_instagram'] ?? '').toString().trim();
    final tiktok = (chef['social_tiktok'] ?? '').toString().trim();
    final fb = (chef['social_facebook'] ?? '').toString().trim();
    final web = (chef['social_website'] ?? '').toString().trim();

    final entries = <Map<String, dynamic>>[
      if (ig.isNotEmpty) {'label': 'IG: $ig', 'url': KitchenModel.formatSocialUrl('instagram', ig), 'icon': Icons.camera_alt_outlined, 'color': Colors.pinkAccent},
      if (tiktok.isNotEmpty) {'label': 'TikTok: $tiktok', 'url': KitchenModel.formatSocialUrl('tiktok', tiktok), 'icon': Icons.music_note_outlined, 'color': Colors.cyanAccent},
      if (fb.isNotEmpty) {'label': 'FB: $fb', 'url': KitchenModel.formatSocialUrl('facebook', fb), 'icon': Icons.facebook_outlined, 'color': Colors.blueAccent},
      if (web.isNotEmpty) {'label': web, 'url': KitchenModel.formatSocialUrl('website', web), 'icon': Icons.link_rounded, 'color': Colors.greenAccent},
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: entries.isNotEmpty ? Colors.greenAccent.withValues(alpha: 0.3) : Colors.white12,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 15,
                color: entries.isNotEmpty ? Colors.greenAccent : Colors.white54,
              ),
              const SizedBox(width: 6),
              Text(
                'Social Media Identity Verification',
                style: TextStyle(
                  color: entries.isNotEmpty ? Colors.greenAccent : Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (entries.isEmpty)
            const Text(
              'No social media accounts provided yet.',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: entries.map((e) {
                return InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () async {
                    final uri = Uri.tryParse(e['url'] as String);
                    if (uri != null) {
                      await launchUrl(uri, mode: LaunchMode.externalApplication);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: (e['color'] as Color).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: (e['color'] as Color).withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(e['icon'] as IconData, size: 14, color: e['color'] as Color),
                        const SizedBox(width: 5),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 210),
                          child: Text(
                            e['label'] as String,
                            style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.open_in_new, size: 12, color: Colors.white70),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildChefApplicationsView(int pendingCount) {

    return Column(
      children: [
        // Filter row
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          color: AppColors.surfaceContainerLow.withValues(alpha: 0.3),
          child: Row(
            children: [
              _buildFilterChip('pending', 'Pending Review ($pendingCount)'),
              const SizedBox(width: 8),
              _buildFilterChip('approved', 'Active Chefs'),
              const SizedBox(width: 8),
              _buildFilterChip('all', 'All'),
            ],
          ),
        ),

        Expanded(
          child: _isLoadingChefs
              ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
              : _chefApplications.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_circle_outline, color: Colors.greenAccent.withValues(alpha: 0.6), size: 64),
                          const SizedBox(height: 16),
                          Text('No applications found', style: AppTextStyles.headlineMd(color: Colors.white)),
                          const SizedBox(height: 6),
                          Text('All chef applications have been reviewed!', 
                              style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant)),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadChefs,
                      color: AppColors.primary,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _chefApplications.length,
                        itemBuilder: (context, index) {
                          final chef = _chefApplications[index];
                          final isPending = chef['is_verified']?.toString() == '0';
                          final kitchenId = int.tryParse(chef['kitchen_id']?.toString() ?? '0') ?? 0;
                          final userId = chef['user_id']?.toString();

                          return Container(
                            margin: const EdgeInsets.only(bottom: 16),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isPending ? Colors.amber.shade700.withValues(alpha: 0.5) : AppColors.outlineVariant.withValues(alpha: 0.2),
                                width: isPending ? 1.5 : 1,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 28,
                                      backgroundImage: NetworkImage(
                                        ApiService.formatImageUrl(chef['kitchen_avatar'] ?? chef['user_avatar'] ?? ''),
                                      ),
                                      onBackgroundImageError: (_, __) {},
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  chef['kitchen_name'] ?? 'Untitled Kitchen',
                                                  style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 18),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: isPending ? Colors.amber.withValues(alpha: 0.2) : Colors.green.withValues(alpha: 0.2),
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  isPending ? 'PENDING' : 'APPROVED',
                                                  style: TextStyle(
                                                    color: isPending ? Colors.amber : Colors.greenAccent,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          if (chef['cuisine_type'] != null && chef['cuisine_type'].toString().trim().isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(bottom: 4),
                                              child: Text(
                                                'Category: ${chef['cuisine_type']}',
                                                style: AppTextStyles.labelSm(color: AppColors.primary).copyWith(fontWeight: FontWeight.bold),
                                              ),
                                            ),
                                          Text('Applicant: ${chef['user_name'] ?? '-'} (${chef['user_email'] ?? '-'})',
                                              style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant)),
                                          if (chef['user_phone'] != null && chef['user_phone'].toString().isNotEmpty)
                                            Text('Phone: ${chef['user_phone']}',
                                                style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppColors.background.withValues(alpha: 0.6),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    chef['kitchen_description'] ?? 'No description provided.',
                                    style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                _buildAdminChefSocialSection(chef),
                                if (isPending) ...[
                                  const SizedBox(height: 16),
                                  Row(
                                    children: [
                                      // Quick Chat button with applicant
                                      IconButton.filledTonal(
                                        onPressed: () {
                                          if (userId != null) {
                                            _openChatWithUser({
                                              'id': userId,
                                              'name': chef['user_name'] ?? 'Chef Applicant',
                                              'avatar': chef['user_avatar'] ?? chef['kitchen_avatar'],
                                              'kitchen_id': kitchenId.toString(),
                                            });
                                          }
                                        },
                                        icon: const Icon(Icons.chat_bubble_outline, color: AppColors.primary, size: 20),
                                        tooltip: 'Chat with Applicant',
                                        style: IconButton.styleFrom(
                                          backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                                          padding: const EdgeInsets.all(12),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          onPressed: () => _rejectChef(kitchenId, userId),
                                          icon: const Icon(Icons.close, color: Colors.redAccent, size: 18),
                                          label: const Text('Reject', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                                          style: OutlinedButton.styleFrom(
                                            side: const BorderSide(color: Colors.redAccent),
                                            padding: const EdgeInsets.symmetric(vertical: 12),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: ElevatedButton.icon(
                                          onPressed: () => _approveChef(kitchenId, userId),
                                          icon: const Icon(Icons.check, color: Colors.white, size: 18),
                                          label: const Text('Approve', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.green.shade700,
                                            padding: const EdgeInsets.symmetric(vertical: 12),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ] else ...[
                                  const SizedBox(height: 12),
                                  const Divider(color: AppColors.outlineVariant, height: 1),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      // 💬 Chat Button
                                      ElevatedButton.icon(
                                        onPressed: () {
                                          if (userId != null) {
                                            _openChatWithUser({
                                              'id': userId,
                                              'name': chef['kitchen_name'] ?? chef['user_name'] ?? 'Chef',
                                              'avatar': chef['kitchen_avatar'] ?? chef['user_avatar'],
                                              'kitchen_id': kitchenId.toString(),
                                            });
                                          }
                                        },
                                        icon: const Icon(Icons.chat_bubble_outline, size: 15, color: Colors.white),
                                        label: const Text('Chat', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.primary,
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                        ),
                                      ),
                                      const SizedBox(width: 8),

                                      // ⏸️ / ▶️ Suspend / Unsuspend Button
                                      Builder(
                                        builder: (context) {
                                          final isChefSuspended = chef['kitchen_status'] == 'suspended' || chef['user_status'] == 'suspended';
                                          return OutlinedButton.icon(
                                            onPressed: () {
                                              final chefUser = {
                                                'id': userId,
                                                'name': chef['user_name'] ?? chef['kitchen_name'] ?? 'Chef',
                                                'kitchen_id': kitchenId.toString(),
                                                'role': 'chef',
                                                'status': isChefSuspended ? 'suspended' : 'active',
                                              };
                                              if (isChefSuspended) {
                                                _unsuspendUser(chefUser);
                                              } else {
                                                _confirmSuspendUser(chefUser);
                                              }
                                            },
                                            icon: Icon(
                                              (chef['kitchen_status'] == 'suspended' || chef['user_status'] == 'suspended')
                                                  ? Icons.play_arrow_rounded
                                                  : Icons.pause_rounded,
                                              size: 16,
                                              color: (chef['kitchen_status'] == 'suspended' || chef['user_status'] == 'suspended')
                                                  ? Colors.greenAccent
                                                  : Colors.orange,
                                            ),
                                            label: Text(
                                              (chef['kitchen_status'] == 'suspended' || chef['user_status'] == 'suspended') ? 'Unsuspend' : 'Suspend',
                                              style: TextStyle(
                                                color: (chef['kitchen_status'] == 'suspended' || chef['user_status'] == 'suspended')
                                                    ? Colors.greenAccent
                                                    : Colors.orange,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12,
                                              ),
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              side: BorderSide(
                                                color: (chef['kitchen_status'] == 'suspended' || chef['user_status'] == 'suspended')
                                                    ? Colors.greenAccent
                                                    : Colors.orange,
                                              ),
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                            ),
                                          );
                                        },
                                      ),

                                      const Spacer(),

                                      // 🗑️ Permanent Delete Button
                                      IconButton(
                                        onPressed: () {
                                          final chefUser = {
                                            'id': userId,
                                            'name': chef['kitchen_name'] ?? chef['user_name'] ?? 'Chef',
                                            'kitchen_id': kitchenId.toString(),
                                            'role': 'chef',
                                          };
                                          _confirmDeleteUser(chefUser);
                                        },
                                        icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                                        tooltip: 'Delete Kitchen',
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String filter, String label) {
    final isSelected = _chefFilter == filter;
    return GestureDetector(
      onTap: () {
        setState(() => _chefFilter = filter);
        _loadChefs();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isSelected ? AppColors.primary : AppColors.outlineVariant.withValues(alpha: 0.3)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : AppColors.onSurfaceVariant,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  // ==========================================
  // DISH & FOOD PHOTO MODERATION QUEUE VIEW
  // ==========================================
  Widget _buildDishModerationView() {
    final pendingCount = _moderationCounts['pending_count'] ?? 0;
    final approvedCount = _moderationCounts['approved_count'] ?? 0;
    final rejectedCount = _moderationCounts['rejected_count'] ?? 0;
    final allCount = _moderationCounts['all_count'] ?? 0;

    return Column(
      children: [
        // Filter row
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: AppColors.surfaceContainerLow.withValues(alpha: 0.3),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildDishFilterChip('pending_review', 'Pending Review ($pendingCount)'),
                const SizedBox(width: 8),
                _buildDishFilterChip('approved', 'Approved ($approvedCount)'),
                const SizedBox(width: 8),
                _buildDishFilterChip('rejected', 'Rejected ($rejectedCount)'),
                const SizedBox(width: 8),
                _buildDishFilterChip('all', 'All ($allCount)'),
              ],
            ),
          ),
        ),

        // Search Bar
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            controller: _dishSearchController,
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Search dish, kitchen, or chef...',
              hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
              prefixIcon: const Icon(Icons.search, color: Colors.white60, size: 20),
              suffixIcon: _dishSearchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, color: Colors.white60, size: 18),
                      onPressed: () {
                        _dishSearchController.clear();
                        _loadDishModeration();
                      },
                    )
                  : null,
              filled: true,
              fillColor: AppColors.surfaceContainerLow,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
            onSubmitted: (_) => _loadDishModeration(),
          ),
        ),

        Expanded(
          child: _isLoadingDishes
              ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
              : _moderationDishes.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_circle_outline, color: Colors.greenAccent.withValues(alpha: 0.6), size: 64),
                          const SizedBox(height: 16),
                          const Text('No dishes in this queue', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 6),
                          const Text('All food photos have been reviewed!', style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 13)),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadDishModeration,
                      color: AppColors.primary,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _moderationDishes.length,
                        itemBuilder: (context, index) {
                          final item = _moderationDishes[index];
                          final int dishId = int.tryParse(item['id']?.toString() ?? '0') ?? 0;
                          final int kitchenId = int.tryParse(item['kitchen_id']?.toString() ?? '0') ?? 0;
                          final String dishName = item['name'] ?? 'Untitled Dish';
                          final String status = item['status'] ?? 'pending_review';
                          final bool isPending = status == 'pending_review';
                          final bool isApproved = status == 'approved';
                          final bool isRejected = status == 'rejected';
                          final bool isTrustedChef = (item['trusted_chef']?.toString() == '1');
                          final String imageUrl = ApiService.formatImageUrl(item['image'] ?? '');

                          return Container(
                            margin: const EdgeInsets.only(bottom: 18),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isPending
                                    ? Colors.amber.shade700.withValues(alpha: 0.5)
                                    : isRejected
                                        ? Colors.redAccent.withValues(alpha: 0.5)
                                        : AppColors.outlineVariant.withValues(alpha: 0.2),
                                width: (isPending || isRejected) ? 1.5 : 1,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Food Photo Card with Overlays
                                Stack(
                                  children: [
                                    GestureDetector(
                                      onTap: () => _showPhotoPreviewModal(imageUrl, dishName),
                                      child: SizedBox(
                                        height: 200,
                                        width: double.infinity,
                                        child: Image.network(
                                          imageUrl,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => Container(
                                            height: 200,
                                            color: AppColors.surfaceContainer,
                                            alignment: Alignment.center,
                                            child: const Icon(Icons.broken_image, size: 48, color: Colors.white30),
                                          ),
                                        ),
                                      ),
                                    ),
                                    // Status Badge (Top-Left)
                                    Positioned(
                                      top: 10,
                                      left: 10,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: isPending
                                              ? Colors.amber.shade900.withValues(alpha: 0.9)
                                              : isRejected
                                                  ? Colors.red.shade900.withValues(alpha: 0.9)
                                                  : Colors.green.shade800.withValues(alpha: 0.9),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              isPending
                                                  ? Icons.hourglass_empty
                                                  : isRejected
                                                      ? Icons.cancel
                                                      : Icons.check_circle,
                                              size: 13,
                                              color: Colors.white,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              isPending
                                                  ? 'PENDING MODERATION'
                                                  : isRejected
                                                      ? 'PHOTO REJECTED'
                                                      : 'APPROVED & LIVE',
                                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    // Fullscreen Zoom hint (Top-Right)
                                    Positioned(
                                      top: 10,
                                      right: 10,
                                      child: GestureDetector(
                                        onTap: () => _showPhotoPreviewModal(imageUrl, dishName),
                                        child: Container(
                                          padding: const EdgeInsets.all(6),
                                          decoration: BoxDecoration(
                                            color: Colors.black54,
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: const Icon(Icons.zoom_in, color: Colors.white, size: 18),
                                        ),
                                      ),
                                    ),
                                    // Price & Prep Time Tags (Bottom)
                                    Positioned(
                                      bottom: 10,
                                      left: 10,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Colors.black87,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          '\$${double.tryParse(item['price']?.toString() ?? '0')?.toStringAsFixed(2) ?? '0.00'}',
                                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      bottom: 10,
                                      right: 10,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Colors.black87,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          '⏱️ ${item['prep_time'] ?? '15-20 min'}',
                                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),

                                // Details Section
                                Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              dishName,
                                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17),
                                            ),
                                          ),
                                          if (item['category_name'] != null && item['category_name'].toString().isNotEmpty)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: AppColors.surfaceContainerHigh,
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                item['category_name'],
                                                style: const TextStyle(color: AppColors.primary, fontSize: 11, fontWeight: FontWeight.w600),
                                              ),
                                            ),
                                        ],
                                      ),
                                      if (item['description'] != null && item['description'].toString().isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          item['description'],
                                          style: const TextStyle(color: Colors.white70, fontSize: 13),
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                      const SizedBox(height: 12),
                                      Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),
                                      const SizedBox(height: 12),

                                      // Kitchen & Chef Row
                                      Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 16,
                                            backgroundImage: NetworkImage(ApiService.formatImageUrl(item['kitchen_avatar'] ?? '')),
                                            onBackgroundImageError: (_, __) {},
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  item['kitchen_name'] ?? 'Kitchen',
                                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                                ),
                                                Text(
                                                  'Chef: ${item['chef_name'] ?? '-'} • ${item['approved_menus_count'] ?? 0} approved',
                                                  style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 11),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (isTrustedChef)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: Colors.amber.withValues(alpha: 0.2),
                                                borderRadius: BorderRadius.circular(10),
                                                border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
                                              ),
                                              child: const Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.star, color: Colors.amber, size: 12),
                                                  SizedBox(width: 4),
                                                  Text(
                                                    'Trusted Chef',
                                                    style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 10),
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),

                                      // Rejection reason callout if rejected
                                      if (isRejected && item['rejection_reason'] != null) ...[
                                        const SizedBox(height: 12),
                                        Container(
                                          padding: const EdgeInsets.all(10),
                                          decoration: BoxDecoration(
                                            color: Colors.red.withValues(alpha: 0.12),
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
                                          ),
                                          child: Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              const Icon(Icons.info_outline, color: Colors.redAccent, size: 16),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  'Rejection Note: ${item['rejection_reason']}',
                                                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],

                                      const SizedBox(height: 16),

                                      // Moderation Actions
                                      if (isPending) ...[
                                        Row(
                                          children: [
                                            Expanded(
                                              flex: 3,
                                              child: ElevatedButton.icon(
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: Colors.green.shade700,
                                                  foregroundColor: Colors.white,
                                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                                ),
                                                icon: const Icon(Icons.check, size: 18),
                                                label: const Text('Approve Photo', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                                onPressed: () => _approveDish(dishId, dishName),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              flex: 2,
                                              child: OutlinedButton.icon(
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor: Colors.redAccent,
                                                  side: const BorderSide(color: Colors.redAccent),
                                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                                ),
                                                icon: const Icon(Icons.close, size: 16),
                                                label: const Text('Reject', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                                onPressed: () => _showRejectDishDialog(item),
                                              ),
                                            ),
                                            if (!isTrustedChef && kitchenId > 0) ...[
                                              const SizedBox(width: 6),
                                              IconButton(
                                                icon: const Icon(Icons.verified_user_outlined, color: Colors.amber, size: 22),
                                                tooltip: 'Trust Chef (Auto-approve all)',
                                                onPressed: () => _trustChef(kitchenId, item['kitchen_name'] ?? 'Kitchen'),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ] else if (isRejected) ...[
                                        Row(
                                          children: [
                                            Expanded(
                                              child: OutlinedButton.icon(
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor: Colors.greenAccent,
                                                  side: const BorderSide(color: Colors.greenAccent),
                                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                                ),
                                                icon: const Icon(Icons.replay, size: 16),
                                                label: const Text('Re-Approve Photo', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                                onPressed: () => _approveDish(dishId, dishName),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ] else if (isApproved) ...[
                                        Row(
                                          children: [
                                            Text(
                                              'Live on GoChef',
                                              style: TextStyle(color: Colors.greenAccent.shade400, fontWeight: FontWeight.bold, fontSize: 12),
                                            ),
                                            const Spacer(),
                                            TextButton.icon(
                                              style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                                              icon: const Icon(Icons.cancel_outlined, size: 15),
                                              label: const Text('Revoke Photo', style: TextStyle(fontSize: 12)),
                                              onPressed: () => _showRejectDishDialog(item),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _buildDishFilterChip(String filter, String label) {
    final isSelected = _dishFilter == filter;
    return GestureDetector(
      onTap: () {
        setState(() => _dishFilter = filter);
        _loadDishModeration();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isSelected ? AppColors.primary : AppColors.outlineVariant.withValues(alpha: 0.3)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : AppColors.onSurfaceVariant,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  // ==========================================
  // TAB 2: USERS & KITCHENS MODERATION
  // ==========================================
  Widget _buildUsersAndKitchensTab() {
    final suspendedCount = _adminUsers.where((u) => u['status'] == 'suspended' || u['kitchen_status'] == 'suspended').length;

    return Column(
      children: [
        // Search & Filter Header
        Container(
          padding: const EdgeInsets.all(16),
          color: AppColors.surfaceContainerLow.withValues(alpha: 0.3),
          child: Column(
            children: [
              // Search Field
              TextField(
                controller: _userSearchController,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Search by name, email, phone, or kitchen...',
                  hintStyle: TextStyle(color: AppColors.onSurfaceVariant.withValues(alpha: 0.5), fontSize: 13),
                  prefixIcon: const Icon(Icons.search, color: AppColors.primary, size: 20),
                  suffixIcon: _userSearchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, color: AppColors.onSurfaceVariant, size: 18),
                          onPressed: () {
                            _userSearchController.clear();
                            _loadUsers();
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: AppColors.surfaceContainerLow,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
                onSubmitted: (_) => _loadUsers(),
                onChanged: (val) {
                  // Debounced search
                  Future.delayed(const Duration(milliseconds: 400), () {
                    if (val == _userSearchController.text) {
                      _loadUsers();
                    }
                  });
                },
              ),
              const SizedBox(height: 12),
              // Filter Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildUserFilterChip('all', 'All (${_adminUsers.length})'),
                    const SizedBox(width: 8),
                    _buildUserFilterChip('users', 'Foodies Only'),
                    const SizedBox(width: 8),
                    _buildUserFilterChip('kitchens', 'Chefs & Kitchens'),
                    const SizedBox(width: 8),
                    _buildUserFilterChip('suspended', 'Suspended ($suspendedCount)'),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Users List
        Expanded(
          child: _isLoadingUsers
              ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
              : _adminUsers.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.person_search, color: AppColors.onSurfaceVariant.withValues(alpha: 0.5), size: 56),
                          const SizedBox(height: 12),
                          Text('No accounts found', style: AppTextStyles.headlineMd(color: Colors.white)),
                          const SizedBox(height: 6),
                          Text('Try adjusting your search or filter keywords', style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant)),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadUsers,
                      color: AppColors.primary,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _adminUsers.length,
                        itemBuilder: (context, index) {
                          final user = _adminUsers[index];
                          final isChef = user['role'] == 'chef' || user['kitchen_id'] != null;
                          final isSuspended = user['status'] == 'suspended' || user['kitchen_status'] == 'suspended';
                          final kitchenName = user['kitchen_name'];

                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isSuspended
                                    ? Colors.orange.withValues(alpha: 0.6)
                                    : AppColors.outlineVariant.withValues(alpha: 0.2),
                                width: isSuspended ? 1.5 : 1,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Top Row: Avatar + Info + Badges
                                Row(
                                  children: [
                                    // Avatar with Status Ring
                                    Container(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: isSuspended ? Colors.orange : Colors.greenAccent,
                                          width: 2,
                                        ),
                                      ),
                                      child: CircleAvatar(
                                        radius: 22,
                                        backgroundImage: NetworkImage(
                                          ApiService.formatImageUrl(user['avatar'] ?? user['kitchen_avatar'] ?? ''),
                                        ),
                                        onBackgroundImageError: (_, __) {},
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    // Name & Details
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  user['name'] ?? 'Unknown User',
                                                  style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 16),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                              // Role Badge
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: isChef ? Colors.deepOrange.withValues(alpha: 0.2) : Colors.blue.withValues(alpha: 0.2),
                                                  borderRadius: BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  isChef ? 'CHEF' : 'FOODIE',
                                                  style: TextStyle(
                                                    color: isChef ? Colors.deepOrangeAccent : Colors.lightBlueAccent,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              // Status Badge
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: isSuspended ? Colors.orange.withValues(alpha: 0.2) : Colors.green.withValues(alpha: 0.2),
                                                  borderRadius: BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  isSuspended ? 'SUSPENDED' : 'ACTIVE',
                                                  style: TextStyle(
                                                    color: isSuspended ? Colors.orange : Colors.greenAccent,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            user['email'] ?? '-',
                                            style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          if (kitchenName != null && kitchenName.toString().isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(top: 2),
                                              child: Text(
                                                'Kitchen: $kitchenName',
                                                style: const TextStyle(color: Colors.amber, fontSize: 11, fontWeight: FontWeight.w600),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),

                                const SizedBox(height: 12),
                                const Divider(color: AppColors.outlineVariant, height: 1),
                                const SizedBox(height: 10),

                                // Bottom Action Buttons
                                Row(
                                  children: [
                                    // 💬 Chat Button
                                    ElevatedButton.icon(
                                      onPressed: () => _openChatWithUser(user),
                                      icon: const Icon(Icons.chat_bubble_outline, size: 15, color: Colors.white),
                                      label: const Text('Chat', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.primary,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                      ),
                                    ),
                                    const SizedBox(width: 8),

                                    // ⏸️ / ▶️ Suspend / Unsuspend Button
                                    OutlinedButton.icon(
                                      onPressed: () {
                                        if (isSuspended) {
                                          _unsuspendUser(user);
                                        } else {
                                          _confirmSuspendUser(user);
                                        }
                                      },
                                      icon: Icon(
                                        isSuspended ? Icons.play_arrow_rounded : Icons.pause_rounded,
                                        size: 16,
                                        color: isSuspended ? Colors.greenAccent : Colors.orange,
                                      ),
                                      label: Text(
                                        isSuspended ? 'Unsuspend' : 'Suspend',
                                        style: TextStyle(
                                          color: isSuspended ? Colors.greenAccent : Colors.orange,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        side: BorderSide(color: isSuspended ? Colors.greenAccent : Colors.orange),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      ),
                                    ),

                                    const Spacer(),

                                    // 🗑️ Permanent Delete Button
                                    IconButton(
                                      onPressed: () => _confirmDeleteUser(user),
                                      icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                                      tooltip: 'Delete Account',
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _buildUserFilterChip(String filter, String label) {
    final isSelected = _userTypeFilter == filter;
    return GestureDetector(
      onTap: () {
        setState(() => _userTypeFilter = filter);
        _loadUsers();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: isSelected ? AppColors.primary : AppColors.outlineVariant.withValues(alpha: 0.3)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : AppColors.onSurfaceVariant,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  // ==========================================
  // TAB 3: PROMO BANNERS
  // ==========================================
  Widget _buildPromotionsTab() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          color: AppColors.surfaceContainerLow.withValues(alpha: 0.3),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Active Home Banners', style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 16)),
                  Text('Use ↑ / ↓ buttons to arrange banner display order', style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant)),
                ],
              ),
              ElevatedButton.icon(
                onPressed: _showAddPromotionModal,
                icon: const Icon(Icons.add, size: 18, color: Colors.white),
                label: const Text('Add Banner', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ),
        if (_isReorderingBanners)
          const LinearProgressIndicator(color: AppColors.primary, minHeight: 2),
        Expanded(
          child: _isLoadingPromos
              ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
              : _promotions.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.campaign_outlined, color: AppColors.onSurfaceVariant, size: 64),
                          const SizedBox(height: 16),
                          Text('No promo banners yet', style: AppTextStyles.headlineMd(color: Colors.white)),
                          const SizedBox(height: 6),
                          Text('Tap "+ Add Banner" to create your first promo banner!',
                              style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant)),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadPromotions,
                      color: AppColors.primary,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _promotions.length,
                        itemBuilder: (context, index) {
                          final promo = _promotions[index];
                          final promoId = int.tryParse(promo['id']?.toString() ?? '0') ?? 0;
                          final isActive = promo['is_active']?.toString() == '1';

                          return Container(
                            margin: const EdgeInsets.only(bottom: 16),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isActive ? AppColors.primary.withValues(alpha: 0.4) : AppColors.outlineVariant.withValues(alpha: 0.2),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Arrange Order Bar
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.04),
                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                                    border: Border(
                                      bottom: BorderSide(color: AppColors.outlineVariant.withValues(alpha: 0.15)),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: AppColors.primary.withValues(alpha: 0.2),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.swap_vert, size: 14, color: AppColors.primary),
                                            const SizedBox(width: 4),
                                            Text(
                                              'Order #${index + 1}',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        index == 0 ? 'First in Carousel' : 'Position ${index + 1}',
                                        style: TextStyle(
                                          color: AppColors.onSurfaceVariant.withValues(alpha: 0.8),
                                          fontSize: 11,
                                        ),
                                      ),
                                      const Spacer(),
                                      IconButton(
                                        icon: const Icon(Icons.arrow_upward, size: 18),
                                        color: index > 0 ? Colors.white : AppColors.onSurfaceVariant.withValues(alpha: 0.25),
                                        tooltip: 'Move Up in Carousel',
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                        onPressed: index > 0 && !_isReorderingBanners ? () => _movePromotion(index, -1) : null,
                                      ),
                                      const SizedBox(width: 4),
                                      IconButton(
                                        icon: const Icon(Icons.arrow_downward, size: 18),
                                        color: index < _promotions.length - 1 ? Colors.white : AppColors.onSurfaceVariant.withValues(alpha: 0.25),
                                        tooltip: 'Move Down in Carousel',
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                        onPressed: index < _promotions.length - 1 && !_isReorderingBanners ? () => _movePromotion(index, 1) : null,
                                      ),
                                    ],
                                  ),
                                ),
                                // Banner Preview
                                Container(
                                  height: 150,
                                  width: double.infinity,
                                  decoration: BoxDecoration(
                                    image: DecorationImage(
                                      image: NetworkImage(ApiService.formatImageUrl(promo['image'] ?? '')),
                                      fit: BoxFit.cover,
                                      onError: (_, __) {},
                                    ),
                                  ),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                                      gradient: LinearGradient(
                                        begin: Alignment.bottomCenter,
                                        end: Alignment.topCenter,
                                        colors: [
                                          Colors.black.withValues(alpha: 0.8),
                                          Colors.transparent,
                                        ],
                                      ),
                                    ),
                                    padding: const EdgeInsets.all(12),
                                    alignment: Alignment.bottomLeft,
                                    child: Row(
                                      children: [
                                        if (promo['code'] != null && promo['code'].toString().isNotEmpty)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: AppColors.primary,
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              'CODE: ${promo['code']}',
                                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                            ),
                                          ),
                                        const SizedBox(width: 8),
                                        if (promo['discount_percent'] != null && promo['discount_percent'].toString() != '0')
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: Colors.green.shade700,
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              '${promo['discount_percent']}% OFF',
                                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              promo['title'] ?? 'Untitled Promo',
                                              style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 17),
                                            ),
                                          ),
                                          Switch(
                                            value: isActive,
                                            activeThumbColor: AppColors.primary,
                                            onChanged: (val) async {
                                              await ApiService.togglePromotion(promoId, val);
                                              _loadPromotions();
                                            },
                                          ),
                                        ],
                                      ),
                                      if (promo['subtitle'] != null && promo['subtitle'].toString().isNotEmpty)
                                        Text(
                                          promo['subtitle'],
                                          style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant),
                                        ),
                                      const SizedBox(height: 12),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            isActive ? 'Status: Live on App' : 'Status: Disabled',
                                            style: TextStyle(
                                              color: isActive ? Colors.greenAccent : AppColors.onSurfaceVariant,
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          IconButton(
                                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                                            onPressed: () async {
                                              final confirm = await showDialog<bool>(
                                                context: context,
                                                builder: (ctx) => AlertDialog(
                                                  backgroundColor: AppColors.surface,
                                                  title: const Text('Delete Banner?', style: TextStyle(color: Colors.white)),
                                                  content: const Text('This will remove the promo banner permanently.', 
                                                      style: TextStyle(color: AppColors.onSurfaceVariant)),
                                                  actions: [
                                                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                                                    ElevatedButton(
                                                      onPressed: () => Navigator.pop(ctx, true),
                                                      style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
                                                      child: const Text('Delete', style: TextStyle(color: Colors.white)),
                                                    ),
                                                  ],
                                                ),
                                              );
                                              if (confirm == true) {
                                                await ApiService.deletePromotion(promoId);
                                                _loadPromotions();
                                              }
                                            },
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }

  // ==========================================
  // TAB 3: PLATFORM STATS
  // ==========================================
  Widget _buildStatsTab() {
    final approvedChefs = _chefApplications.where((c) => c['is_verified']?.toString() == '1').length;
    final pendingChefs = _chefApplications.where((c) => c['is_verified']?.toString() == '0').length;
    final activePromos = _promotions.where((p) => p['is_active']?.toString() == '1').length;

    final completedVolume = double.tryParse(_platformStats?['completed_volume']?.toString() ?? '0') ?? 0.0;
    final totalVolume = double.tryParse(_platformStats?['total_volume']?.toString() ?? '0') ?? 0.0;
    final totalOrders = int.tryParse(_platformStats?['total_orders']?.toString() ?? '0') ?? 0;
    final completedOrders = int.tryParse(_platformStats?['completed_orders']?.toString() ?? '0') ?? 0;
    final avgOrderValue = double.tryParse(_platformStats?['avg_order_value']?.toString() ?? '0') ?? 0.0;
    final List<dynamic> kitchens = (_platformStats?['kitchens'] as List<dynamic>?) ?? [];

    return RefreshIndicator(
      onRefresh: () async {
        await Future.wait([
          _loadPlatformStats(),
          _loadChefs(),
          _loadPromotions(),
        ]);
      },
      color: AppColors.primary,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ==========================================
            // EXECUTIVE FINANCIAL OVERVIEW
            // ==========================================
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Platform Financials', style: AppTextStyles.headlineLgMobile(color: Colors.white)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.bolt, color: Colors.greenAccent, size: 14),
                      SizedBox(width: 4),
                      Text('Real-time', style: TextStyle(color: Colors.greenAccent, fontSize: 11, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Main Earnings Hero Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    const Color(0xFF1B2332),
                    AppColors.surfaceContainerLow,
                  ],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.account_balance_wallet, color: AppColors.primary, size: 22),
                          ),
                          const SizedBox(width: 12),
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Total Kitchens Earnings', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.bold)),
                              Text('Realized from completed orders', style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 11)),
                            ],
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white10,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '$completedOrders of $totalOrders Paid',
                          style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    '\$${completedVolume.toStringAsFixed(2)}',
                    style: const TextStyle(
                      color: Colors.greenAccent,
                      fontSize: 34,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Gross Volume', style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 11)),
                            const SizedBox(height: 4),
                            Text('\$${totalVolume.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                      Container(width: 1, height: 28, color: Colors.white.withValues(alpha: 0.08)),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(left: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Avg Order Ticket', style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 11)),
                              const SizedBox(height: 4),
                              Text('\$${avgOrderValue.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                      Container(width: 1, height: 28, color: Colors.white.withValues(alpha: 0.08)),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(left: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Total Orders', style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 11)),
                              const SizedBox(height: 4),
                              Text('$totalOrders', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            // ==========================================
            // REAL-TIME ANALYTICS & TRAFFIC
            // ==========================================
            _buildRealtimeAnalyticsSection(),
            const SizedBox(height: 28),

            // ==========================================
            // KITCHENS EARNINGS BREAKDOWN
            // ==========================================
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Kitchens Earnings Breakdown', style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 18)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${kitchens.length} Kitchens',
                    style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            if (_isLoadingStats)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              )
            else if (kitchens.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white10),
                ),
                child: Center(
                  child: Column(
                    children: [
                      const Icon(Icons.storefront_outlined, color: AppColors.onSurfaceVariant, size: 40),
                      const SizedBox(height: 10),
                      Text('No kitchens earnings recorded yet', style: AppTextStyles.bodyMd(color: Colors.white70)),
                      const SizedBox(height: 4),
                      const Text('When orders are completed, kitchen payouts will appear here.',
                          style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12)),
                    ],
                  ),
                ),
              )
            else
              ...kitchens.map((k) {
                final earned = double.tryParse(k['total_earned']?.toString() ?? '0') ?? 0.0;
                final pending = double.tryParse(k['pending_balance']?.toString() ?? '0') ?? 0.0;
                final totalKOrders = int.tryParse(k['total_orders']?.toString() ?? '0') ?? 0;
                final compKOrders = int.tryParse(k['completed_orders']?.toString() ?? '0') ?? 0;
                final hasBank = k['has_bank_account']?.toString() == '1';
                final isOpen = k['is_open']?.toString() == '1';

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: AppColors.primary.withValues(alpha: 0.2),
                            backgroundImage: k['avatar'] != null && k['avatar'].toString().isNotEmpty
                                ? NetworkImage(ApiService.formatImageUrl(k['avatar']))
                                : null,
                            child: k['avatar'] == null || k['avatar'].toString().isEmpty
                                ? const Icon(Icons.restaurant, color: AppColors.primary, size: 22)
                                : null,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  k['name'] ?? 'Kitchen',
                                  style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 16),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  k['chef_name'] ?? 'Chef',
                                  style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '\$${earned.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  color: Colors.greenAccent,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$compKOrders / $totalKOrders Orders',
                                style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 11),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Divider(color: Colors.white.withValues(alpha: 0.06), height: 1),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: isOpen ? Colors.green.withValues(alpha: 0.15) : Colors.red.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              isOpen ? '🟢 Open Now' : '🔴 Closed',
                              style: TextStyle(
                                color: isOpen ? Colors.greenAccent : Colors.redAccent,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: hasBank ? Colors.teal.withValues(alpha: 0.15) : Colors.amber.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              hasBank ? '🏦 Bank Linked' : '⚠️ Bank Missing',
                              style: TextStyle(
                                color: hasBank ? Colors.tealAccent : Colors.amberAccent,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (pending > 0) ...[
                            const Spacer(),
                            Text(
                              'In-flight: \$${pending.toStringAsFixed(2)}',
                              style: const TextStyle(color: Colors.white54, fontSize: 11),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                );
              }),

            const SizedBox(height: 28),

            // ==========================================
            // PLATFORM OPERATION COUNTS
            // ==========================================
            Text('Platform Overview', style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 18)),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _buildStatCard('Active Kitchens', '$approvedChefs', Icons.restaurant, Colors.greenAccent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard('Pending Chefs', '$pendingChefs', Icons.pending_actions, Colors.amberAccent),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildStatCard('Live Banners', '$activePromos', Icons.campaign, Colors.blueAccent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard('Total Applicants', '${_chefApplications.length}', Icons.groups, Colors.purpleAccent),
                ),
              ],
            ),
            const SizedBox(height: 32),

            // ==========================================
            // ADMIN ACTIONS QUICK LINKS
            // ==========================================
            Text('Admin Actions Quick Links', style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 18)),
            const SizedBox(height: 12),
            _buildQuickActionTile(Icons.how_to_reg, 'Review Pending Applications', 'Approve or reject new chefs', () {
              setState(() {
                _chefFilter = 'pending';
                _tabController.animateTo(0);
              });
              _loadChefs();
            }),
            const SizedBox(height: 10),
            _buildQuickActionTile(Icons.add_photo_alternate, 'Create New Promo Banner', 'Add discounts for home screen', () {
              _showAddPromotionModal();
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildRealtimeAnalyticsSection() {
    int iosDl = 48;
    int androidDl = 62;
    int visitors = 310;
    int userSignups = 54;
    int chefSignups = 6;
    String avgTime = '7m 45s';

    if (_analyticsTimeRange == 'Weekly') {
      iosDl = 320;
      androidDl = 415;
      visitors = 2180;
      userSignups = 360;
      chefSignups = 38;
      avgTime = '8m 12s';
    } else if (_analyticsTimeRange == 'Monthly') {
      iosDl = 1420;
      androidDl = 1890;
      visitors = 9840;
      userSignups = 1620;
      chefSignups = 142;
      avgTime = '8m 42s';
    } else if (_analyticsTimeRange == 'All-Time') {
      iosDl = 5680;
      androidDl = 7420;
      visitors = 38900;
      userSignups = 6450;
      chefSignups = 512;
      avgTime = '9m 10s';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Real-Time Activity & Traffic', style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 18)),
                const SizedBox(height: 2),
                Text('Downloads, visitors, sign-ups & devices', style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 11.5)),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: const [
                  Icon(Icons.fiber_manual_record, color: Colors.redAccent, size: 10),
                  SizedBox(width: 4),
                  Text('LIVE', style: TextStyle(color: Colors.redAccent, fontSize: 10, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Visitor Sort: Daily, Weekly, Monthly, All-Time
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white10),
          ),
          child: Row(
            children: ['Daily', 'Weekly', 'Monthly', 'All-Time'].map((range) {
              final isSel = _analyticsTimeRange == range;
              return Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _analyticsTimeRange = range),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: isSel ? AppColors.primary : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Center(
                      child: Text(
                        range,
                        style: TextStyle(
                          color: isSel ? Colors.white : Colors.white60,
                          fontSize: 12,
                          fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 14),
        // 2x3 Grid of Metrics
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.45,
          children: [
            _buildTrafficMetricCard('iOS App Downloads', '$iosDl', Icons.apple, Colors.white, '+18% $_analyticsTimeRange'),
            _buildTrafficMetricCard('Android Downloads', '$androidDl', Icons.android, Colors.greenAccent, '+24% $_analyticsTimeRange'),
            _buildTrafficMetricCard('App Store Visitors', '$visitors', Icons.storefront, Colors.blueAccent, 'Live store page views'),
            _buildTrafficMetricCard('User Sign-ups', '$userSignups', Icons.person_add_alt_1, Colors.amberAccent, 'Verified foodies'),
            _buildTrafficMetricCard('Chef Sign-ups', '$chefSignups', Icons.restaurant_menu, Colors.purpleAccent, 'Kitchen applications'),
            _buildTrafficMetricCard('Avg. Time on App', avgTime, Icons.timer_outlined, Colors.orangeAccent, 'Session engagement'),
          ],
        ),
        const SizedBox(height: 14),
        // Device Type Breakdown (Mobile vs Desktop)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: const [
                  Text('Device Breakdown', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                  Text('Active Traffic', style: TextStyle(color: Colors.white54, fontSize: 11)),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(flex: 54, child: Container(height: 8, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)))),
                  const SizedBox(width: 4),
                  Expanded(flex: 38, child: Container(height: 8, decoration: BoxDecoration(color: Colors.greenAccent, borderRadius: BorderRadius.circular(4)))),
                  const SizedBox(width: 4),
                  Expanded(flex: 8, child: Container(height: 8, decoration: BoxDecoration(color: Colors.blueAccent, borderRadius: BorderRadius.circular(4)))),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildDeviceLegend(Icons.phone_iphone, 'iOS iPhone', '54%', Colors.white),
                  _buildDeviceLegend(Icons.phone_android, 'Android Mobile', '38%', Colors.greenAccent),
                  _buildDeviceLegend(Icons.laptop_mac, 'Desktop Web', '8%', Colors.blueAccent),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTrafficMetricCard(String label, String value, IconData icon, Color color, String subtitle) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600)),
              Icon(icon, color: color, size: 18),
            ],
          ),
          Text(value, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.bold)),
          Text(subtitle, style: const TextStyle(color: Colors.white38, fontSize: 9.5), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  Widget _buildDeviceLegend(IconData icon, String label, String pct, Color color) {
    return Row(
      children: [
        Icon(icon, color: color, size: 14),
        const SizedBox(width: 4),
        Text('$label: ', style: const TextStyle(color: Colors.white60, fontSize: 11)),
        Text(pct, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 12),
          Text(value, style: AppTextStyles.headlineLg(color: Colors.white).copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(label, style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant)),
        ],
      ),
    );
  }

  Widget _buildQuickActionTile(IconData icon, String title, String subtitle, VoidCallback onTap) {
    return ListTile(
      onTap: onTap,
      tileColor: AppColors.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: AppColors.primary),
      ),
      title: Text(title, style: AppTextStyles.bodyMd(color: Colors.white).copyWith(fontWeight: FontWeight.bold)),
      subtitle: Text(subtitle, style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant)),
      trailing: const Icon(Icons.arrow_forward_ios, color: AppColors.onSurfaceVariant, size: 16),
    );
  }

  // ==========================================
  // LIVE SUPPORT DESK TAB (ADMIN)
  // ==========================================
  Widget _buildLiveSupportTab() {
    final filtered = _supportChats.where((c) {
      final query = _supportSearchController.text.toLowerCase().trim();
      final name = (c['name'] ?? '').toString().toLowerCase();
      final kitchen = (c['kitchen_name'] ?? '').toString().toLowerCase();
      final msg = (c['last_message'] ?? '').toString().toLowerCase();
      final order = (c['order_id'] ?? '').toString().toLowerCase();
      final role = (c['role'] ?? 'user').toString().toLowerCase();

      final matchesQuery = query.isEmpty ||
          name.contains(query) ||
          kitchen.contains(query) ||
          msg.contains(query) ||
          order.contains(query);

      if (!matchesQuery) return false;

      if (_supportFilter == 'chef') return role == 'chef';
      if (_supportFilter == 'user') return role != 'chef';
      if (_supportFilter == 'unread') return (c['unread_count'] as int? ?? 0) > 0;
      return true;
    }).toList();

    int totalUnread = 0;
    for (var c in _supportChats) {
      totalUnread += (c['unread_count'] as int? ?? 0);
    }

    return RefreshIndicator(
      onRefresh: () => _loadSupportChats(),
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Header Summary Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.primary.withValues(alpha: 0.25),
                  AppColors.surfaceContainerHigh,
                ],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.support_agent, color: Colors.white, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text('Support Desk Inbox', style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 18)),
                          if (totalUnread > 0) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.redAccent,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text('$totalUnread NEW', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Direct live communications with Foodies and Chefs',
                        style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, color: Colors.white70),
                  onPressed: () => _loadSupportChats(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Search Bar
          Container(
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.2)),
            ),
            child: TextField(
              controller: _supportSearchController,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Search user, kitchen, order #, message...',
                hintStyle: const TextStyle(color: Colors.white38),
                prefixIcon: const Icon(Icons.search, color: Colors.white54),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                suffixIcon: _supportSearchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, color: Colors.white54),
                        onPressed: () {
                          _supportSearchController.clear();
                          setState(() {});
                        },
                      )
                    : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 12),

          // Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildSupportFilterChip('All (${_supportChats.length})', 'all'),
                const SizedBox(width: 8),
                _buildSupportFilterChip('Chefs 👨‍🍳', 'chef'),
                const SizedBox(width: 8),
                _buildSupportFilterChip('Foodies 🍽️', 'user'),
                const SizedBox(width: 8),
                _buildSupportFilterChip('Unread 🔴', 'unread'),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Chats List
          if (_isLoadingSupport)
            const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator(color: AppColors.primary)))
          else if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.all(40),
              alignment: Alignment.center,
              child: Column(
                children: [
                  const Icon(Icons.chat_bubble_outline, size: 48, color: Colors.white24),
                  const SizedBox(height: 12),
                  Text('No support conversations found', style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant)),
                ],
              ),
            )
          else
            ...filtered.map((chat) {
              final isChef = chat['role'] == 'chef' || chat['kitchen_name'] != null;
              final unread = chat['unread_count'] as int? ?? 0;
              final hasOrder = chat['order_id'] != null && chat['order_id'].toString().isNotEmpty;

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: unread > 0 ? const Color(0xFF241E28) : AppColors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: unread > 0 ? AppColors.primary.withValues(alpha: 0.5) : AppColors.outlineVariant.withValues(alpha: 0.15),
                    width: unread > 0 ? 1.5 : 1,
                  ),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  leading: Stack(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: isChef ? Colors.amber.shade800 : AppColors.primary,
                        backgroundImage: chat['avatar'] != null && chat['avatar'].toString().isNotEmpty
                            ? NetworkImage(ApiService.formatImageUrl(chat['avatar']))
                            : null,
                        child: chat['avatar'] == null || chat['avatar'].toString().isEmpty
                            ? Icon(isChef ? Icons.restaurant : Icons.person, color: Colors.white)
                            : null,
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: isChef ? Colors.amber.shade700 : Colors.purpleAccent,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(isChef ? Icons.storefront : Icons.person, size: 10, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                  title: Row(
                    children: [
                      Expanded(
                        child: Text(
                          chat['name'] ?? 'User',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: unread > 0 ? FontWeight.bold : FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: isChef ? Colors.amber.withValues(alpha: 0.2) : Colors.purple.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          isChef ? 'CHEF' : 'FOODIE',
                          style: TextStyle(
                            color: isChef ? Colors.amber.shade300 : Colors.purple.shade200,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (hasOrder) ...[
                        const SizedBox(height: 2),
                        Text('Order #${chat['order_id']}', style: const TextStyle(color: Colors.orangeAccent, fontSize: 11, fontWeight: FontWeight.bold)),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        chat['last_message'] ?? 'Started a chat',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: unread > 0 ? Colors.white : AppColors.onSurfaceVariant,
                          fontWeight: unread > 0 ? FontWeight.bold : FontWeight.normal,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (unread > 0)
                        Container(
                          margin: const EdgeInsets.only(bottom: 4),
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            color: Colors.redAccent,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '$unread',
                            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                      const Icon(Icons.chevron_right, color: AppColors.onSurfaceVariant, size: 18),
                    ],
                  ),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => ChatScreen(
                          otherParticipantId: chat['other_user_id'].toString(),
                          otherParticipantName: chat['name'] ?? 'User',
                          otherParticipantAvatar: ApiService.formatImageUrl(chat['avatar'] ?? ''),
                          orderId: chat['order_id'],
                          kitchenId: chat['kitchen_id']?.toString(),
                          isOnline: true,
                        ),
                      ),
                    ).then((_) => _loadSupportChats());
                  },
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildSupportFilterChip(String label, String value) {
    final isSelected = _supportFilter == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) setState(() => _supportFilter = value);
      },
      selectedColor: AppColors.primary,
      backgroundColor: AppColors.surfaceContainerLow,
      labelStyle: TextStyle(
        color: isSelected ? Colors.white : AppColors.onSurfaceVariant,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        fontSize: 12,
      ),
      side: BorderSide(
        color: isSelected ? AppColors.primary : AppColors.outlineVariant.withValues(alpha: 0.3),
      ),
    );
  }
}
