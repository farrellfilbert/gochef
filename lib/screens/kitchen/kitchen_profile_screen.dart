import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';
import 'reviews_ratings_screen.dart';
import '../food/food_details_screen.dart';
import '../../services/api_service.dart';
import '../../models/kitchen_model.dart';
import '../../models/menu_item_model.dart';
import '../chat/chat_screen.dart';
import '../cart/cart_screen.dart';
import '../../utils/kitchen_compliance.dart';
import '../../widgets/closed_kitchen_dialog.dart';

class KitchenProfileScreen extends StatefulWidget {
  final int kitchenId;
  const KitchenProfileScreen({super.key, required this.kitchenId});
  @override
  State<KitchenProfileScreen> createState() => _KitchenProfileScreenState();
}

class _KitchenProfileScreenState extends State<KitchenProfileScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _isScrolled = false;
  bool _isFollowing = false;
  int _cartCount = 0;
  String? _currentUserId;
  late Future<KitchenModel?> _kitchenFuture;
  List<String> _userAllergies = [];

  bool _isLocationUnlocked(KitchenModel kitchen) {
    if (kitchen.hasPurchased) return true;
    if (_currentUserId != null && _currentUserId == kitchen.userId.toString()) return true;
    return false;
  }

  @override
  void initState() {
    super.initState();
    _kitchenFuture = ApiService.getKitchenDetail(widget.kitchenId);
    _loadCartCount();
    _loadUserAllergies();
    ApiService.getUserId().then((uid) {
      if (mounted) setState(() => _currentUserId = uid);
    });
    ApiService.getFavorites(type: 'kitchen').then((favs) {
      if (mounted) {
        setState(() {
          _isFollowing = favs.any((f) {
            final fid = f['id'] ?? f['kitchen_id'] ?? 0;
            return fid == widget.kitchenId;
          });
        });
      }
    });
    _scrollController.addListener(() {
      if (_scrollController.offset > 50 && !_isScrolled) {
        setState(() => _isScrolled = true);
      } else if (_scrollController.offset <= 50 && _isScrolled) {
        setState(() => _isScrolled = false);
      }
    });
  }

  Future<void> _loadCartCount() async {
    final cart = await ApiService.getCart();
    if (mounted) {
      setState(() => _cartCount = cart.length);
    }
  }

  Future<void> _loadUserAllergies() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('user_allergies') ?? [];
      if (mounted) setState(() => _userAllergies = list);
    } catch (_) {}
  }

  String? _getAllergenConflict(MenuItemModel item) {
    if (_userAllergies.isEmpty) return null;
    final text = '${item.name} ${item.description} ${item.dietaryTags.join(" ")}'.toLowerCase();
    for (var allergy in _userAllergies) {
      final clean = allergy.toLowerCase().trim();
      if (clean.isEmpty) continue;
      if (text.contains(clean)) return allergy;
      if (clean.contains('peanut') && text.contains('peanut')) return 'Peanuts';
      if (clean.contains('nut') && (text.contains('nut') || text.contains('almond') || text.contains('walnut') || text.contains('cashew'))) return 'Tree Nuts';
      if (clean.contains('dairy') && (text.contains('dairy') || text.contains('milk') || text.contains('cheese') || text.contains('cream') || text.contains('butter'))) return 'Dairy';
      if (clean.contains('gluten') && (text.contains('gluten') || text.contains('wheat') || text.contains('flour') || text.contains('bread') || text.contains('pasta'))) return 'Gluten';
      if (clean.contains('egg') && text.contains('egg')) return 'Eggs';
      if (clean.contains('shellfish') && (text.contains('shellfish') || text.contains('shrimp') || text.contains('crab') || text.contains('lobster'))) return 'Shellfish';
      if (clean.contains('fish') && text.contains('fish')) return 'Fish';
      if (clean.contains('soy') && (text.contains('soy') || text.contains('tofu'))) return 'Soy';
      if (clean.contains('sesame') && text.contains('sesame')) return 'Sesame';
    }
    return null;
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _toggleFavorite(KitchenModel kitchen) async {
    setState(() => _isFollowing = !_isFollowing);
    final success = await ApiService.addFavorite(kitchenId: kitchen.id, type: 'kitchen');
    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(_isFollowing ? Icons.favorite : Icons.favorite_border, color: AppColors.primary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _isFollowing ? 'Added to favorites' : 'Removed from favorites',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF1E232E),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Colors.white12),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    } else if (!success && mounted) {
      setState(() => _isFollowing = !_isFollowing);
    }
  }

  void _openFullscreenImage(BuildContext context, String imageUrl, String tag) {
    Navigator.push(context, PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black87,
      pageBuilder: (ctx, animation, _) => FadeTransition(
        opacity: animation,
        child: _FullscreenImageViewer(imageUrl: imageUrl, heroTag: tag),
      ),
    ));
  }

  void _shareKitchen(BuildContext context, KitchenModel kitchen) {
    final desc = kitchen.description.length > 100
        ? kitchen.description.substring(0, 100)
        : kitchen.description;
    final parts = [
      'Check out ' + kitchen.name + ' on GoChef!',
      '',
      'Location: ' + (_isLocationUnlocked(kitchen) ? kitchen.location : kitchen.approximateLocation),
      'Rating: ' + kitchen.rating.toStringAsFixed(1) + ' (' + kitchen.totalReviews.toString() + ' reviews)',
      'Cuisine: ' + kitchen.cuisineType,
      '',
      if (desc.isNotEmpty) desc,
      '',
      'Order now on GoChef!',
    ];
    final box = context.findRenderObject() as RenderBox?;
    Share.share(parts.join('\n'), sharePositionOrigin: box != null ? box.localToGlobal(Offset.zero) & box.size : null);
  }

  void _shareMenuItem(BuildContext context, MenuItemModel menuItem, String kitchenName) {
    final desc = menuItem.description.length > 100
        ? menuItem.description.substring(0, 100)
        : menuItem.description;
    final parts = [
      'Check out ' + menuItem.name + ' from ' + kitchenName + ' on GoChef!',
      '',
      if (desc.isNotEmpty) desc,
      '',
      'Price: \$' + menuItem.price.toStringAsFixed(2),
      'Rating: ' + menuItem.rating.toString(),
      '',
      'Order now on GoChef!',
    ];
    final box = context.findRenderObject() as RenderBox?;
    Share.share(parts.join('\n'), sharePositionOrigin: box != null ? box.localToGlobal(Offset.zero) & box.size : null);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.midnight,
      body: FutureBuilder<KitchenModel?>(
        future: _kitchenFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: AppColors.primary));
          }
          if (snapshot.hasError || !snapshot.hasData || snapshot.data == null) {
            return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.error_outline, color: AppColors.error, size: 48),
              const SizedBox(height: 16),
              Text('Failed to load kitchen', style: AppTextStyles.headlineMd(color: AppColors.onSurface)),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                child: Text('Go Back', style: AppTextStyles.labelSm(color: AppColors.onPrimary)),
              ),
            ]));
          }
          final kitchen = snapshot.data!;
          return Stack(children: [
            SingleChildScrollView(
              controller: _scrollController,
              padding: const EdgeInsets.only(bottom: 60),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Hero / Cover Section
                SizedBox(
                  height: MediaQuery.of(context).size.height * 0.45,
                  child: Stack(clipBehavior: Clip.none, children: [
                    // Cover Image - tap to fullscreen
                    GestureDetector(
                      onTap: () {
                        final coverUrl = kitchen.coverImage.isNotEmpty ? kitchen.coverImage : kitchen.avatar;
                        _openFullscreenImage(context, coverUrl, 'cover_' + kitchen.id.toString());
                      },
                      child: SizedBox(
                        width: double.infinity,
                        height: double.infinity,
                        child: Hero(
                          tag: 'cover_' + kitchen.id.toString(),
                          child: Image.network(
                            kitchen.coverImage.isNotEmpty ? kitchen.coverImage : kitchen.avatar,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                    // Gradient overlay
                    Positioned.fill(child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, AppColors.midnight.withValues(alpha: 0.5), AppColors.midnight],
                        stops: const [0.5, 0.8, 1.0],
                      ),
                    )))),
                    // Tap to view hint
                    Positioned(
                      top: 60, right: 12,
                      child: IgnorePointer(child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(12)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.zoom_out_map, color: Colors.white70, size: 14),
                          const SizedBox(width: 4),
                          Text('Tap to view', style: AppTextStyles.labelSm(color: Colors.white70)),
                        ]),
                      )),
                    ),
                    // Profile Card
                    Positioned(
                      bottom: -40, left: 20, right: 20,
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: AppColors.glassBackground,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.glassBorder),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 20, offset: const Offset(0, 10))],
                        ),
                        child: Column(children: [
                          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                            // Avatar - tap to fullscreen
                            GestureDetector(
                              onTap: () => _openFullscreenImage(context, kitchen.avatar, 'avatar_' + kitchen.id.toString()),
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Hero(
                                tag: 'avatar_' + kitchen.id.toString(),
                                child: Container(
                                  width: 76, height: 76,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(color: const Color(0xFFFF80AB), width: 3),
                                    image: DecorationImage(image: NetworkImage(kitchen.avatar), fit: BoxFit.cover),
                                  ),
                                  child: Align(
                                    alignment: Alignment.bottomRight,
                                    child: Container(
                                      width: 22, height: 22,
                                      margin: const EdgeInsets.only(bottom: 2, right: 2),
                                      decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                                      child: const Icon(Icons.zoom_in, size: 13, color: Colors.white),
                                    ),
                                  ),
                                ),
                              ),
                              if (kitchen.certificates.isNotEmpty || kitchen.isVerified)
                                Positioned(
                                  top: -6,
                                  right: -4,
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      color: Colors.greenAccent,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: AppColors.surface, width: 2.5),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.greenAccent.withValues(alpha: 0.9),
                                          blurRadius: 8,
                                          spreadRadius: 1,
                                        )
                                      ],
                                    ),
                                    child: const Center(
                                      child: Icon(Icons.check, size: 12, color: Colors.black),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                            const SizedBox(width: 16),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                              Row(
                                children: [
                                  Text(
                                    kitchen.chefName.isNotEmpty
                                        ? 'CHEF ${kitchen.formattedChefName.toUpperCase()}'
                                        : (kitchen.description.contains('created by')
                                            ? 'CHEF ${kitchen.description.split('created by')[1].split(',')[0].trim().toUpperCase()}'
                                            : (kitchen.cuisineType.isNotEmpty ? kitchen.cuisineType.toUpperCase() : 'CHEF')),
                                    style: AppTextStyles.labelMono(color: AppColors.primary).copyWith(letterSpacing: 1, fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(width: 6),
                                  // SUPER CHEF Badge (Purple Label with Yellow Text)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF6B21A8),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFFACC15), width: 1),
                                      boxShadow: [
                                        BoxShadow(color: const Color(0xFF6B21A8).withValues(alpha: 0.5), blurRadius: 4),
                                      ],
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.star, color: Color(0xFFFACC15), size: 10),
                                        SizedBox(width: 3),
                                        Text(
                                          'SUPER CHEF',
                                          style: TextStyle(color: Color(0xFFFACC15), fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Spacer(),
                                  _buildPaperworkButton(context, kitchen),
                                ],
                              ),
                              const SizedBox(height: 4),
                              // Full Kitchen Name - unclipped visibility
                              Text(
                                kitchen.name,
                                style: AppTextStyles.headlineLgMobile(color: AppColors.onSurface).copyWith(height: 1.15),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (kitchen.location.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(
                                      _isLocationUnlocked(kitchen) ? Icons.location_on : Icons.location_on_outlined,
                                      size: 13,
                                      color: AppColors.primary,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        _isLocationUnlocked(kitchen) ? kitchen.location : kitchen.approximateLocation,
                                        style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant).copyWith(fontSize: 13),
                                        maxLines: _isLocationUnlocked(kitchen) ? 2 : 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    Icon(
                                      _isLocationUnlocked(kitchen) ? Icons.check_circle_outline : Icons.lock_outline,
                                      size: 11,
                                      color: _isLocationUnlocked(kitchen) ? Colors.greenAccent : Colors.white54,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        _isLocationUnlocked(kitchen)
                                            ? 'Full address unlocked with purchase'
                                            : 'Approximate area • Full address provided after purchase',
                                        style: TextStyle(
                                          color: _isLocationUnlocked(kitchen) ? Colors.greenAccent : Colors.white54,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ])),
                          ]),
                          const SizedBox(height: 12),
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            GestureDetector(
                              onTap: () { Navigator.push(context, MaterialPageRoute(builder: (context) => ReviewsRatingsScreen(kitchenId: kitchen.id))); },
                              child: Row(children: [
                                const Icon(Icons.star, color: Color(0xFFFF80AB), size: 20),
                                const SizedBox(width: 4),
                                Text(kitchen.rating.toStringAsFixed(1), style: AppTextStyles.bodyMd(color: AppColors.onSurface).copyWith(fontWeight: FontWeight.bold)),
                                const SizedBox(width: 8),
                                Text(
                                  kitchen.totalReviews > 0 ? '(${kitchen.totalReviews} reviews)' : 'reviews',
                                  style: const TextStyle(
                                    color: Color(0xFFFF80AB),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    decoration: TextDecoration.underline,
                                    decorationColor: Color(0xFFFF80AB),
                                  ),
                                ),
                              ]),
                            ),
                            Row(children: [
                              ElevatedButton(
                                onPressed: () => _toggleFavorite(kitchen),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _isFollowing ? AppColors.surfaceContainerHigh : AppColors.primaryContainer,
                                  foregroundColor: _isFollowing ? AppColors.onSurface : AppColors.onPrimaryContainer,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                  padding: const EdgeInsets.symmetric(horizontal: 24),
                                ),
                                child: Text(_isFollowing ? 'Following' : 'Follow', style: const TextStyle(fontWeight: FontWeight.bold)),
                              ),
                              const SizedBox(width: 8),
                              _iconCircleButton(icon: Icons.chat_bubble_outline, onTap: () {
                                void openChat() {
                                  Navigator.push(context, MaterialPageRoute(builder: (context) => ChatScreen(
                                    otherParticipantId: kitchen.userId.toString(),
                                    otherParticipantName: kitchen.name,
                                    otherParticipantAvatar: kitchen.avatar,
                                    isOnline: true,
                                  )));
                                }

                                if (!kitchen.isCurrentlyOpen) {
                                  ClosedKitchenDialog.show(
                                    context,
                                    kitchenName: kitchen.name,
                                    businessHours: kitchen.businessHours,
                                    isMessaging: true,
                                    onProceedAnyway: openChat,
                                  );
                                } else {
                                  openChat();
                                }
                              }),
                              const SizedBox(width: 8),
                              Builder(
                                builder: (btnContext) => _iconCircleButton(
                                  icon: Icons.share, 
                                  onTap: () => _shareKitchen(btnContext, kitchen),
                                ),
                              ),
                            ]),
                          ]),
                        ]),
                      ),
                    ),
                  ]),
                ),
                // Our Story
                Padding(
                  padding: const EdgeInsets.only(top: 70, left: 20, right: 20),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Our Story', style: AppTextStyles.headlineMd(color: AppColors.onSurface)),
                    if (kitchen.cuisineType.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        kitchen.cuisineType,
                        style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant).copyWith(fontWeight: FontWeight.w500),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Text(
                      kitchen.description,
                      style: AppTextStyles.bodyMd(color: AppColors.onSurface).copyWith(height: 1.6, fontSize: 15),
                    ),
                    const SizedBox(height: 16),
                    // Chef Vacation Mode Banner
                    if (kitchen.isVacationMode) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: Colors.amber.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.amber.withOpacity(0.4)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('🌴', style: TextStyle(fontSize: 26)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    kitchen.vacationReturnDate != null && kitchen.vacationReturnDate!.isNotEmpty
                                        ? 'Chef on Vacation • Returns ${kitchen.vacationReturnDate}'
                                        : 'Chef on Vacation / Break',
                                    style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    kitchen.vacationMessage != null && kitchen.vacationMessage!.isNotEmpty
                                        ? kitchen.vacationMessage!
                                        : 'Kitchen is currently on break. Check back on our return date!',
                                    style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.4),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    // Real Business Hours & Live Status Card
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceContainerHigh.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.glassBorder),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: kitchen.isCurrentlyOpen ? Colors.greenAccent : Colors.redAccent,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: (kitchen.isCurrentlyOpen ? Colors.greenAccent : Colors.redAccent).withValues(alpha: 0.6),
                                      blurRadius: 6,
                                    )
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                kitchen.openStatusText,
                                style: TextStyle(
                                  color: kitchen.isCurrentlyOpen ? Colors.greenAccent : Colors.redAccent,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              const Icon(Icons.schedule, color: AppColors.primary, size: 16),
                              const SizedBox(width: 6),
                              Text(
                                kitchen.businessHours.contains('PST')
                                    ? kitchen.businessHours
                                    : '${kitchen.businessHours} PST',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (kitchen.location.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceContainerHigh.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.glassBorder),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.15),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _isLocationUnlocked(kitchen) ? Icons.location_on : Icons.shield_outlined,
                                color: AppColors.primary,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _isLocationUnlocked(kitchen) ? 'Kitchen Address' : 'Kitchen Location (Approximate Area)',
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _isLocationUnlocked(kitchen)
                                        ? kitchen.location
                                        : '${kitchen.approximateLocation} • Exact street address provided upon order placement for chef privacy.',
                                    style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant).copyWith(fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ]),
                ),
                // Atmosphere Gallery
                if (kitchen.atmosphereImages.isNotEmpty) ...[
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Text('Atmosphere', style: AppTextStyles.headlineMd(color: AppColors.onSurface))),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 140,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      children: kitchen.atmosphereImages.map((img) => _buildPhotoItem(context, img)).toList(),
                    ),
                  ),
                  const SizedBox(height: 32),
                ],
                // Signature Menu
                Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Text('Signature Menu', style: AppTextStyles.headlineMd(color: AppColors.onSurface))),
                const SizedBox(height: 16),
                if (kitchen.menuItems != null)
                  ...kitchen.menuItems!.map((item) => Padding(
                    padding: const EdgeInsets.only(left: 20, right: 20, bottom: 16),
                    child: _buildMenuCard(context: context, menuItem: item, kitchenName: kitchen.name),
                  )),
                const SizedBox(height: 32),
                // Verified Credentials & Safety Standards (Moved under menu items at the bottom)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.verified_user, color: Colors.greenAccent, size: 22),
                              const SizedBox(width: 8),
                              Text('Verified Credentials', style: AppTextStyles.headlineMd(color: AppColors.onSurface)),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.greenAccent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.greenAccent.withValues(alpha: 0.3)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: Colors.greenAccent,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(color: Colors.greenAccent.withValues(alpha: 0.8), blurRadius: 4),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${KitchenComplianceHelper.countSubmitted(kitchen)}/${KitchenComplianceHelper.standardCredentialTypes.length} Verified',
                                  style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Green dots indicate credentials submitted and verified on GoChef platform.',
                        style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 105,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          itemCount: KitchenComplianceHelper.getComplianceItems(kitchen).length,
                          itemBuilder: (context, index) {
                            final item = KitchenComplianceHelper.getComplianceItems(kitchen)[index];
                            return _buildComplianceCard(context, item);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 80), // Extra space for floating cart bar
              ]),
            ),
            // Top Navigation Bar with SafeArea & High Visibility
            Positioned(
              top: 0, left: 0, right: 0,
              child: SafeArea(
                bottom: false,
                child: ClipRRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: _isScrolled ? 12 : 0, sigmaY: _isScrolled ? 12 : 0),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: _isScrolled ? AppColors.surface.withValues(alpha: 0.9) : Colors.transparent,
                        border: _isScrolled ? Border(bottom: BorderSide(color: AppColors.outlineVariant.withValues(alpha: 0.2))) : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Back Button
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => Navigator.pop(context),
                              borderRadius: BorderRadius.circular(24),
                              child: Container(
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.6),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                                ),
                                child: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                              ),
                            ),
                          ),
                          // Cart Button
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (context) => const CartScreen()),
                                ).then((_) => _loadCartCount());
                              },
                              borderRadius: BorderRadius.circular(24),
                              child: Container(
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.6),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                                ),
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    const Icon(Icons.shopping_cart, color: Colors.white, size: 20),
                                    if (_cartCount > 0)
                                      Positioned(
                                        right: -7,
                                        top: -7,
                                        child: Container(
                                          padding: const EdgeInsets.all(3),
                                          decoration: BoxDecoration(
                                            color: AppColors.primary,
                                            shape: BoxShape.circle,
                                            border: Border.all(color: Colors.black, width: 1.5),
                                          ),
                                          constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                                          child: Text(
                                            '$_cartCount',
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
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]);
        },
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: _cartCount > 0
          ? Container(
              margin: const EdgeInsets.symmetric(horizontal: 20),
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const CartScreen()),
                  ).then((_) => _loadCartCount());
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 8,
                  shadowColor: AppColors.primary.withValues(alpha: 0.5),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(color: Colors.white24, shape: BoxShape.circle),
                          child: const Icon(Icons.shopping_bag_outlined, color: Colors.white, size: 16),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'View Cart ($_cartCount)',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ],
                    ),
                    const Row(
                      children: [
                        Text(
                          'Checkout',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        SizedBox(width: 4),
                        Icon(Icons.arrow_forward_ios, color: Colors.white, size: 12),
                      ],
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  Widget _iconCircleButton({required IconData icon, required VoidCallback onTap}) {
    return Container(
      width: 40, height: 40,
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.5))),
      child: IconButton(icon: Icon(icon, size: 20, color: AppColors.onSurface), onPressed: onTap, padding: EdgeInsets.zero),
    );
  }

  Widget _buildPaperworkButton(BuildContext context, KitchenModel kitchen) {
    return Tooltip(
      message: 'View Kitchen Inspection & Certificates',
      child: GestureDetector(
        onTap: () => _showInspectionDetailsModal(context, kitchen),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 24,
                height: 28,
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 3,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5), height: 1.5, color: Colors.blueGrey[300]),
                    Container(margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5), height: 1.5, color: Colors.blueGrey[300]),
                    Container(margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5), height: 1.5, color: Colors.blueGrey[300]),
                  ],
                ),
              ),
              Positioned(
                top: -3,
                right: -4,
                child: Container(
                  padding: const EdgeInsets.all(1.5),
                  decoration: const BoxDecoration(
                    color: Color(0xFF22C55E),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check,
                    size: 11,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showInspectionDetailsModal(BuildContext context, KitchenModel kitchen) {
    final items = KitchenComplianceHelper.getComplianceItems(kitchen);
    final verifiedCount = KitchenComplianceHelper.countSubmitted(kitchen);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.8,
          minChildSize: 0.5,
          maxChildSize: 0.95,
          expand: false,
          builder: (context, scrollController) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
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
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.verified_user, color: Colors.greenAccent, size: 24),
                          const SizedBox(width: 8),
                          Text(
                            'Kitchen Inspection & Verified',
                            style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 17),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white70),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.greenAccent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.greenAccent.withValues(alpha: 0.35)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: const BoxDecoration(
                            color: Color(0xFF22C55E),
                            shape: BoxShape.circle,
                          ),
                          child: const Text('A+', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Health Inspection: Passed (Grade A)',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '$verifiedCount/10 Credentials & Permits Verified on GoChef Platform',
                                style: const TextStyle(color: Colors.white70, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Verified Paperwork & Health Standards',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.separated(
                      controller: scrollController,
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: item.isSubmitted ? Colors.greenAccent.withValues(alpha: 0.3) : Colors.white10,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: item.isSubmitted ? Colors.greenAccent.withValues(alpha: 0.15) : Colors.white.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(item.icon, color: item.isSubmitted ? Colors.greenAccent : Colors.white38, size: 22),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            item.title,
                                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: item.isSubmitted ? Colors.greenAccent.withValues(alpha: 0.15) : Colors.white10,
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                item.isSubmitted ? Icons.check_circle : Icons.schedule,
                                                size: 12,
                                                color: item.isSubmitted ? Colors.greenAccent : Colors.white38,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                item.isSubmitted ? 'Verified' : 'Pending',
                                                style: TextStyle(
                                                  color: item.isSubmitted ? Colors.greenAccent : Colors.white38,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      item.description,
                                      style: const TextStyle(color: Colors.white60, fontSize: 12),
                                    ),
                                    if (item.documentUrl != null && item.documentUrl!.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      GestureDetector(
                                        onTap: () {
                                          Navigator.pop(ctx);
                                          _openFullscreenImage(this.context, item.documentUrl!, 'doc_${item.id}_${item.hashCode}');
                                        },
                                        child: Row(
                                          children: const [
                                            Icon(Icons.visibility_outlined, size: 14, color: AppColors.primary),
                                            SizedBox(width: 4),
                                            Text(
                                              'View Certificate Document',
                                              style: TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.bold),
                                            ),
                                          ],
                                        ),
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
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildComplianceCard(BuildContext context, KitchenComplianceItem item) {
    return GestureDetector(
      onTap: () {
        if (item.documentUrl != null && item.documentUrl!.isNotEmpty) {
          _openFullscreenImage(context, item.documentUrl!, 'doc_${item.id}_${item.hashCode}');
        } else {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              backgroundColor: AppColors.surface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Icon(
                    item.isSubmitted ? Icons.verified : Icons.info_outline,
                    color: item.isSubmitted ? Colors.greenAccent : Colors.grey,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(item.title, style: AppTextStyles.headlineMd(color: Colors.white))),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: item.isSubmitted ? Colors.greenAccent : Colors.grey,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        item.isSubmitted ? 'Status: Active & Verified' : 'Status: In Review / Pending Submission',
                        style: TextStyle(
                          color: item.isSubmitted ? Colors.greenAccent : Colors.white70,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(item.description, style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant)),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Close', style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
          );
        }
      },
      child: Container(
        width: 220,
        margin: const EdgeInsets.only(right: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.glassBackground,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: item.isSubmitted
                ? Colors.greenAccent.withValues(alpha: 0.5)
                : Colors.white12,
            width: item.isSubmitted ? 1.5 : 1,
          ),
          boxShadow: item.isSubmitted
              ? [
                  BoxShadow(
                    color: Colors.greenAccent.withValues(alpha: 0.12),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: item.isSubmitted
                        ? Colors.greenAccent.withValues(alpha: 0.15)
                        : Colors.white.withValues(alpha: 0.05),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    item.icon,
                    color: item.isSubmitted ? Colors.greenAccent : Colors.white38,
                    size: 18,
                  ),
                ),
                const Spacer(),
                // Green Dot if submitted, Greyed out dot if not
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: item.isSubmitted
                        ? Colors.greenAccent.withValues(alpha: 0.15)
                        : Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: item.isSubmitted
                          ? Colors.greenAccent.withValues(alpha: 0.5)
                          : Colors.white12,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: item.isSubmitted ? Colors.greenAccent : Colors.grey.shade500,
                          shape: BoxShape.circle,
                          boxShadow: item.isSubmitted
                              ? [
                                  BoxShadow(
                                    color: Colors.greenAccent.withValues(alpha: 0.9),
                                    blurRadius: 5,
                                    spreadRadius: 1,
                                  ),
                                ]
                              : null,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        item.isSubmitted ? 'Active' : 'Pending',
                        style: TextStyle(
                          color: item.isSubmitted ? Colors.greenAccent : Colors.white54,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              item.title,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    item.statusText,
                    style: TextStyle(
                      color: item.isSubmitted ? Colors.greenAccent.shade100 : Colors.white38,
                      fontSize: 11,
                      fontWeight: item.isSubmitted ? FontWeight.w600 : FontWeight.normal,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (item.documentUrl != null && item.documentUrl!.isNotEmpty)
                  const Icon(Icons.zoom_in, color: AppColors.primary, size: 16),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPhotoItem(BuildContext context, String imageUrl) {
    return GestureDetector(
      onTap: () => _openFullscreenImage(context, imageUrl, 'atm_${imageUrl.hashCode}'),
      child: Container(
        width: 140,
        margin: const EdgeInsets.only(right: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          image: DecorationImage(image: NetworkImage(imageUrl), fit: BoxFit.cover),
        ),
        child: Align(
          alignment: Alignment.topRight,
          child: Container(
            margin: const EdgeInsets.all(8),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
            child: const Icon(Icons.zoom_out_map, color: Colors.white, size: 16),
          ),
        ),
      ),
    );
  }

  Widget _buildMenuCard({
    required BuildContext context,
    required MenuItemModel menuItem,
    required String kitchenName,
  }) {
    return GestureDetector(
      onTap: () { Navigator.push(context, MaterialPageRoute(builder: (context) => FoodDetailsScreen(menuItemId: menuItem.id, initialItem: menuItem))); },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.glassBackground,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.glassBorder),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    image: DecorationImage(
                      image: NetworkImage(menuItem.image),
                      fit: BoxFit.cover,
                      colorFilter: !menuItem.isAvailable ? const ColorFilter.mode(Colors.black54, BlendMode.darken) : null,
                    ),
                  ),
                ),
                if (!menuItem.isAvailable)
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'OUT OF STOCK',
                          style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              menuItem.name,
                              style: AppTextStyles.headlineMd(color: AppColors.onSurface).copyWith(fontSize: 15, fontWeight: FontWeight.bold),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '(${menuItem.calories} calories)',
                              style: const TextStyle(fontSize: 12, color: Colors.orangeAccent, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '\$${menuItem.price.toStringAsFixed(2)}',
                        style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    menuItem.description,
                    style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (menuItem.dietaryTags.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 4,
                      runSpacing: 2,
                      children: menuItem.dietaryTags.take(3).map((tag) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withOpacity(0.15),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: const Color(0xFF10B981).withOpacity(0.3)),
                        ),
                        child: Text(
                          tag,
                          style: const TextStyle(
                            color: Color(0xFF34D399),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )).toList(),
                    ),
                  ],
                  // 1. Portion left indicator
                  const SizedBox(height: 6),
                  if (menuItem.remainingPortions <= 0 || !menuItem.isAvailable)
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.redAccent.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
                          ),
                          child: const Text('Sold Out For Today', style: TextStyle(color: Colors.redAccent, fontSize: 10, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    )
                  else
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: (menuItem.isLowStock ? Colors.amber : Colors.greenAccent).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: (menuItem.isLowStock ? Colors.amber : Colors.greenAccent).withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(menuItem.isLowStock ? Icons.bolt : Icons.inventory_2_outlined, color: menuItem.isLowStock ? Colors.amber : Colors.greenAccent, size: 11),
                              const SizedBox(width: 4),
                              Text(
                                '${menuItem.remainingPortions} left today',
                                style: TextStyle(color: menuItem.isLowStock ? Colors.amber : Colors.greenAccent, fontSize: 10, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                  // 2. Allergen conflict badge (if foodie has allergy for this meal)
                  if (_getAllergenConflict(menuItem) != null) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 12),
                          const SizedBox(width: 4),
                          Text(
                            'Contains ${_getAllergenConflict(menuItem)!} (Allergy Alert)',
                            style: const TextStyle(color: Colors.redAccent, fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.star, size: 14, color: AppColors.primary),
                          const SizedBox(width: 4),
                          Text(menuItem.rating.toString(), style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant)),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.orange.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.local_fire_department, size: 11, color: Colors.orangeAccent),
                                const SizedBox(width: 2),
                                Text(
                                  '${menuItem.calories} kcal',
                                  style: const TextStyle(fontSize: 10, color: Colors.orangeAccent, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Share menu button
                          Builder(
                            builder: (btnContext) => GestureDetector(
                              onTap: () => _shareMenuItem(btnContext, menuItem, kitchenName),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                margin: const EdgeInsets.only(right: 6),
                                decoration: BoxDecoration(
                                  color: AppColors.outlineVariant.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.share, size: 12, color: AppColors.onSurfaceVariant),
                                    const SizedBox(width: 3),
                                    Text('Share', style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant).copyWith(fontSize: 11, fontWeight: FontWeight.w500)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          // Add to cart button or Out of stock / Allergy blocked badge
                          if (_getAllergenConflict(menuItem) != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.red.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: Colors.redAccent.withValues(alpha: 0.4)),
                              ),
                              child: const Text(
                                'Allergy Restricted',
                                style: TextStyle(color: Colors.redAccent, fontSize: 10, fontWeight: FontWeight.bold),
                              ),
                            )
                          else if (!menuItem.isAvailable || menuItem.remainingPortions <= 0)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: Colors.white24),
                              ),
                              child: Text(
                                'Sold Out',
                                style: AppTextStyles.labelSm(color: Colors.white54).copyWith(fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                            )
                          else
                            GestureDetector(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (context) => FoodDetailsScreen(menuItemId: menuItem.id, initialItem: menuItem)),
                                ).then((_) => _loadCartCount());
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.primary.withValues(alpha: 0.3),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    )
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.add, color: AppColors.onPrimary, size: 13),
                                    const SizedBox(width: 3),
                                    Text('Add', style: AppTextStyles.labelSm(color: AppColors.onPrimary).copyWith(fontSize: 12, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ),
                    ],
                  ),
                ],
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

// Fullscreen Image Viewer
class _FullscreenImageViewer extends StatefulWidget {
  final String imageUrl;
  final String heroTag;
  const _FullscreenImageViewer({required this.imageUrl, required this.heroTag});
  @override
  State<_FullscreenImageViewer> createState() => _FullscreenImageViewerState();
}

class _FullscreenImageViewerState extends State<_FullscreenImageViewer> {
  final TransformationController _transformationController = TransformationController();
  @override
  void dispose() { _transformationController.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GestureDetector(
        onTap: () => Navigator.pop(context),
        child: Stack(children: [
          Positioned.fill(child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Container(color: Colors.black.withValues(alpha: 0.85)),
          )),
          Center(child: Hero(
            tag: widget.heroTag,
            child: InteractiveViewer(
              transformationController: _transformationController,
              minScale: 0.8,
              maxScale: 5.0,
              child: Image.network(
                widget.imageUrl,
                fit: BoxFit.contain,
                width: MediaQuery.of(context).size.width,
                loadingBuilder: (ctx, child, progress) {
                  if (progress == null) return child;
                  return Center(child: CircularProgressIndicator(
                    value: progress.expectedTotalBytes != null ? progress.cumulativeBytesLoaded / progress.expectedTotalBytes! : null,
                    color: AppColors.primary,
                  ));
                },
              ),
            ),
          )),
          Positioned(
            top: MediaQuery.of(context).padding.top + 12,
            right: 16,
            child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                child: const Icon(Icons.close, color: Colors.white, size: 22),
              ),
            ),
          ),
          Positioned(
            bottom: MediaQuery.of(context).padding.bottom + 20,
            left: 0, right: 0,
            child: Center(child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(20)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.pinch, color: Colors.white70, size: 14),
                const SizedBox(width: 6),
                Text('Pinch to zoom  *  Tap to close', style: AppTextStyles.labelSm(color: Colors.white70)),
              ]),
            )),
          ),
        ]),
      ),
    );
  }
}
