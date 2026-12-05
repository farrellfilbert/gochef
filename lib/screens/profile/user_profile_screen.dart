import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_chef_app/theme/app_colors.dart';
import 'package:go_chef_app/theme/app_text_styles.dart';
import 'settings_screen.dart';
import '../../models/user_model.dart';
import '../../services/api_service.dart';
import '../auth/login_screen.dart';
import '../orders/order_history_screen.dart';
import '../chat/inbox_screen.dart';
import '../../models/order_model.dart';
import 'address_selection_screen.dart';
import 'payment_methods_screen.dart';
import 'security_password_screen.dart';
import 'help_center_screen.dart';
import 'referral_screen.dart';
import 'about_screen.dart';
import 'become_chef_screen.dart';
import '../chef_dashboard/chef_main_navigation.dart';
import '../admin/admin_dashboard_screen.dart';
import '../../widgets/cart_icon_button.dart';
import '../../widgets/chat_icon_button.dart';
import '../../widgets/notification_bell.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'personal_information_screen.dart';

class UserProfileScreen extends StatefulWidget {
  const UserProfileScreen({super.key});

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class ProfileData {
  final UserModel user;
  final List<OrderModel> orders;
  final int bonusCoins;
  final int totalVouchers;
  ProfileData(this.user, this.orders, {this.bonusCoins = 0, this.totalVouchers = 25});
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  late Future<ProfileData> _profileFuture;
  Set<String> _claimedPerks = {};
  List<String> _userAllergies = [];

  @override
  void initState() {
    super.initState();
    _refreshProfile();
  }

  void _refreshProfile() {
    setState(() {
      _profileFuture = _loadData();
    });
  }

  Future<ProfileData> _loadData() async {
    final user = await ApiService.getProfile();
    final orders = await ApiService.getOrders(forChef: false);
    
    int bonusCoins = 0;
    int totalVouchers = 25;
    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = user.id;
      bonusCoins = prefs.getInt('user_coins_$userId') ?? 0;
      totalVouchers = prefs.getInt('user_vouchers_$userId') ?? 25;
      final claimedList = prefs.getStringList('user_claimed_perks_$userId') ?? [];
      _claimedPerks = claimedList.toSet();
      _userAllergies = prefs.getStringList('user_allergies') ?? [];
    } catch (_) {}

    return ProfileData(user, orders, bonusCoins: bonusCoins, totalVouchers: totalVouchers);
  }

  // ==========================================
  // FOOD ALLERGIES & SAFETY MODAL
  // ==========================================
  void _showAllergiesDialog() async {
    final prefs = await SharedPreferences.getInstance();
    final allAvailableAllergens = [
      'Peanuts',
      'Tree Nuts',
      'Dairy / Milk',
      'Gluten / Wheat',
      'Eggs',
      'Shellfish',
      'Fish',
      'Soy',
      'Sesame',
    ];
    List<String> currentSelected = List<String>.from(_userAllergies);

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          return Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF161922) : Colors.white,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.health_and_safety, color: AppColors.primary, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Food Allergies & Safety',
                              style: TextStyle(
                                color: isDark ? Colors.white : const Color(0xFF1E232E),
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Network-wide meal safety blocking',
                              style: TextStyle(
                                color: isDark ? Colors.white60 : Colors.black54,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 18),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Select any allergens you must avoid. GoChef will automatically disable and restrict ordering for any meals in the entire network containing these ingredients.',
                            style: TextStyle(color: Colors.amber, fontSize: 12, height: 1.3),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: allAvailableAllergens.map((allergen) {
                      final isSelected = currentSelected.contains(allergen);
                      return FilterChip(
                        selected: isSelected,
                        label: Text(
                          allergen,
                          style: TextStyle(
                            color: isSelected ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            fontSize: 13,
                          ),
                        ),
                        selectedColor: AppColors.primary,
                        backgroundColor: isDark ? const Color(0xFF222632) : const Color(0xFFF1F5F9),
                        checkmarkColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: BorderSide(
                            color: isSelected ? AppColors.primary : (isDark ? Colors.white12 : Colors.black12),
                          ),
                        ),
                        onSelected: (selected) {
                          setModalState(() {
                            if (selected) {
                              currentSelected.add(allergen);
                            } else {
                              currentSelected.remove(allergen);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: () async {
                        await prefs.setStringList('user_allergies', currentSelected);
                        if (mounted) {
                          setState(() {
                            _userAllergies = currentSelected;
                          });
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                currentSelected.isEmpty
                                    ? 'Allergies updated: No restrictions set.'
                                    : 'Saved ${currentSelected.length} allergy restriction(s). Network meals restricted!',
                              ),
                              backgroundColor: Colors.green,
                            ),
                          );
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text('Save Safety Preferences', style: TextStyle(fontWeight: FontWeight.bold)),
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

  // ==========================================
  // LOYALTY HISTORY & DETAILS MODAL
  // ==========================================
  void _showLoyaltyHistoryModal({
    required int loyaltyPoints,
    required int orderPoints,
    required int bonusCoins,
    required List<OrderModel> orders,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          minChildSize: 0.5,
          maxChildSize: 0.95,
          expand: false,
          builder: (context, scrollController) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
              child: Column(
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
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Loyalty Points Activity', style: AppTextStyles.headlineMd(color: Colors.white)),
                          Text('Total: $loyaltyPoints pts available', style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant)),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.stars, color: AppColors.primary, size: 24),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Points Summary Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.1)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('From Orders', style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant)),
                              const SizedBox(height: 4),
                              Text('$orderPoints pts', style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 16)),
                            ],
                          ),
                        ),
                        Container(width: 1, height: 32, color: AppColors.outlineVariant.withValues(alpha: 0.2)),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(left: 16.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Daily & Bonuses', style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant)),
                                const SizedBox(height: 4),
                                Text('$bonusCoins pts', style: AppTextStyles.headlineMd(color: AppColors.primary).copyWith(fontSize: 16)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text('Recent Point Transactions', style: AppTextStyles.bodyLg(color: Colors.white).copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  Expanded(
                    child: orders.isNotEmpty
                        ? ListView.separated(
                            controller: scrollController,
                            itemCount: orders.length,
                            separatorBuilder: (context, index) => const SizedBox(height: 10),
                            itemBuilder: (context, idx) {
                              final order = orders[idx];
                              final earned = (order.totalAmount * 10).toInt();
                              return Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: Colors.green.withValues(alpha: 0.15),
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(Icons.add, color: Colors.greenAccent, size: 16),
                                        ),
                                        const SizedBox(width: 12),
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(order.kitchenName, style: AppTextStyles.bodyMd(color: Colors.white).copyWith(fontWeight: FontWeight.bold, fontSize: 13)),
                                            Text(order.date, style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant).copyWith(fontSize: 11)),
                                          ],
                                        ),
                                      ],
                                    ),
                                    Text('+$earned pts', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold, fontSize: 14)),
                                  ],
                                ),
                              );
                            },
                          )
                        : Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24.0),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.receipt_long, color: AppColors.onSurfaceVariant, size: 40),
                                  const SizedBox(height: 12),
                                  Text('No order activity yet', style: AppTextStyles.bodyMd(color: Colors.white)),
                                  const SizedBox(height: 4),
                                  Text('Order food or claim daily coins to earn loyalty points!', style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant), textAlign: TextAlign.center),
                                ],
                              ),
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

  // ==========================================
  // TIER BENEFITS MODAL
  // ==========================================
  void _showTierBenefitsModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(24.0),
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
              const SizedBox(height: 20),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryContainer.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.workspace_premium, color: AppColors.primary, size: 30),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Gourmet Membership Tiers', style: AppTextStyles.headlineMd(color: Colors.white)),
                      Text('Your Status: Gold Member', style: AppTextStyles.labelSm(color: AppColors.primary)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _buildTierCard('Silver Tier', '0 - 499 pts', 'Standard Delivery, 1x Points per \$1', false),
              const SizedBox(height: 10),
              _buildTierCard('Gold Tier (Current)', '500 - 1,499 pts', 'Free Delivery > \$20, 1.25x Points, Priority Prep', true),
              const SizedBox(height: 10),
              _buildTierCard('Platinum Tier', '1,500+ pts', 'Unlimited Free Delivery, 1.5x Points, VIP Concierge', false),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.onPrimary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Text('Got it!', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTierCard(String title, String pts, String perks, bool isCurrent) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isCurrent ? AppColors.primary.withValues(alpha: 0.1) : AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isCurrent ? AppColors.primary : AppColors.outlineVariant.withValues(alpha: 0.1)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(title, style: AppTextStyles.bodyLg(color: isCurrent ? AppColors.primary : Colors.white).copyWith(fontWeight: FontWeight.bold, fontSize: 13)),
                    if (isCurrent) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.check_circle, color: AppColors.primary, size: 14),
                    ]
                  ],
                ),
                const SizedBox(height: 2),
                Text(perks, style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant).copyWith(fontSize: 11)),
              ],
            ),
          ),
          Text(pts, style: AppTextStyles.labelSm(color: Colors.white70).copyWith(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  // ==========================================
  // REWARDS GALLERY MODAL & CLAIM PERK
  // ==========================================
  void _showRewardsGalleryModal(int currentPoints) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(24.0),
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
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Rewards Catalog', style: AppTextStyles.headlineMd(color: Colors.white)),
                  Text('$currentPoints pts balance', style: AppTextStyles.labelSm(color: AppColors.primary)),
                ],
              ),
              const SizedBox(height: 16),
              _buildPerkRow('Free Delivery Voucher', 'Valid for next 3 days', 0, Icons.delivery_dining, Colors.orange, currentPoints),
              const SizedBox(height: 12),
              _buildPerkRow('10% Off Entire Order', 'Redeem with 500 points', 500, Icons.percent, Colors.pinkAccent, currentPoints),
              const SizedBox(height: 12),
              _buildPerkRow('Free Chef Mocktail', 'With any gourmet entree', 0, Icons.wine_bar, Colors.purpleAccent, currentPoints),
              const SizedBox(height: 12),
              _buildPerkRow('\$15 Chef Special Voucher', 'Redeem with 1,000 points', 1000, Icons.card_giftcard, Colors.greenAccent, currentPoints),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: AppColors.outlineVariant.withValues(alpha: 0.3)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Text('Close', style: TextStyle(color: Colors.white)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPerkRow(String title, String subtitle, int cost, IconData icon, Color color, int currentPoints) {
    final bool canClaim = cost == 0 || currentPoints >= cost;
    final bool isClaimed = _claimedPerks.contains(title);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.bodyMd(color: Colors.white).copyWith(fontWeight: FontWeight.bold, fontSize: 13)),
                Text(subtitle, style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant).copyWith(fontSize: 11)),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: (isClaimed || !canClaim) ? null : () {
              Navigator.pop(context);
              _claimPerk(title, cost, currentPoints: currentPoints);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: isClaimed ? const Color(0xFF2E384D) : (canClaim ? AppColors.primary : AppColors.surfaceContainerHighest),
              foregroundColor: isClaimed ? Colors.white70 : (canClaim ? AppColors.onPrimary : AppColors.onSurfaceVariant),
              disabledBackgroundColor: isClaimed ? const Color(0xFF2E384D) : AppColors.surfaceContainerHighest,
              disabledForegroundColor: isClaimed ? Colors.white70 : AppColors.onSurfaceVariant,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              minimumSize: Size.zero,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(
              isClaimed ? 'Claimed ✓' : (cost > 0 ? '$cost pts' : 'Claim'),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _claimPerk(String perkTitle, int cost, {int currentPoints = 0}) async {
    if (_claimedPerks.contains(perkTitle)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('You have already claimed "$perkTitle"')),
      );
      return;
    }

    if (cost > 0 && currentPoints < cost) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              const Icon(Icons.lock, color: Colors.orangeAccent),
              const SizedBox(width: 10),
              Text('Points Needed', style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 18)),
            ],
          ),
          content: Text(
            'You need $cost loyalty points to redeem "$perkTitle".\n\nYou currently have $currentPoints pts.',
            style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    try {
      final user = await ApiService.getProfile();
      final prefs = await SharedPreferences.getInstance();
      final userId = user.id;

      if (cost > 0) {
        final currentBonus = prefs.getInt('user_coins_$userId') ?? 0;
        await prefs.setInt('user_coins_$userId', (currentBonus - cost).clamp(0, 999999));
      }

      final currentVouchers = prefs.getInt('user_vouchers_$userId') ?? 25;
      await prefs.setInt('user_vouchers_$userId', currentVouchers + 1);

      _claimedPerks.add(perkTitle);
      await prefs.setStringList('user_claimed_perks_$userId', _claimedPerks.toList());

      _refreshProfile();
    } catch (_) {}

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.celebration, color: AppColors.primary),
            const SizedBox(width: 10),
            Text('Perk Unlocked! 🎉', style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 18)),
          ],
        ),
        content: Text(
          '"$perkTitle" has been claimed and added to your vouchers wallet!',
          style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Great!'),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // CALORIES DETAILS & EDIT GOAL MODAL
  // ==========================================
  void _showCaloriesModal(dynamic userId, int initialDailyGoal, int initialWeeklyGoal, Map<String, dynamic>? calData) {
    int currentDailyGoal = initialDailyGoal;
    final goalController = TextEditingController(text: currentDailyGoal.toString());
    bool isSaving = false;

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
            final int dailyCal = calData?['daily_calories'] ?? 0;
            final int weeklyCal = calData?['weekly_calories'] ?? 0;
            final int dailyGoal = currentDailyGoal;
            final int weeklyGoal = currentDailyGoal * 7;
            final int dailyPct = ((dailyCal / dailyGoal) * 100).toInt().clamp(0, 100);
            final int weeklyPct = ((weeklyCal / weeklyGoal) * 100).toInt().clamp(0, 100);

            final List todayMeals = calData?['today_meals'] ?? [];

            return Container(
              height: MediaQuery.of(context).size.height * 0.85,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40, height: 4,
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
                              color: Colors.orange.withValues(alpha: 0.15),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.local_fire_department, color: Colors.orangeAccent, size: 24),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Calories Intake & Goals', style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 18)),
                              const Text('GoChef Personal Nutrition Target', style: TextStyle(color: Colors.white54, fontSize: 12)),
                            ],
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Expanded(
                    child: ListView(
                      children: [
                        // Today & Weekly Cards Row
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1C2029),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Text('Today', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 13)),
                                        Text('$dailyPct%', style: const TextStyle(color: Colors.orangeAccent, fontWeight: FontWeight.bold, fontSize: 12)),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text('$dailyCal kcal', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 20)),
                                    const SizedBox(height: 2),
                                    Text('Goal: $dailyGoal kcal', style: const TextStyle(color: Colors.white38, fontSize: 11)),
                                    const SizedBox(height: 8),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: LinearProgressIndicator(
                                        value: (dailyCal / dailyGoal).clamp(0.0, 1.0),
                                        minHeight: 5,
                                        backgroundColor: Colors.white12,
                                        valueColor: const AlwaysStoppedAnimation<Color>(Colors.orangeAccent),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1C2029),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: Colors.orange.withValues(alpha: 0.2)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Text('Weekly', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 13)),
                                        Text('$weeklyPct%', style: const TextStyle(color: Colors.orangeAccent, fontWeight: FontWeight.bold, fontSize: 12)),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text('$weeklyCal kcal', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 20)),
                                    const SizedBox(height: 2),
                                    Text('Goal: $weeklyGoal kcal', style: const TextStyle(color: Colors.white38, fontSize: 11)),
                                    const SizedBox(height: 8),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: LinearProgressIndicator(
                                        value: (weeklyCal / weeklyGoal).clamp(0.0, 1.0),
                                        minHeight: 5,
                                        backgroundColor: Colors.white12,
                                        valueColor: const AlwaysStoppedAnimation<Color>(Colors.orangeAccent),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),

                        // Section 2: Edit Custom Calorie Goal
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceContainerHigh.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.2)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.tune, color: Colors.white, size: 18),
                                  const SizedBox(width: 8),
                                  Text('Set Your Daily Target', style: AppTextStyles.bodyMd(color: Colors.white).copyWith(fontWeight: FontWeight.bold)),
                                ],
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Everyone has different dietary goals. Select a preset or type your custom daily target.',
                                style: TextStyle(color: Colors.white60, fontSize: 12),
                              ),
                              const SizedBox(height: 14),

                              // Quick preset chips
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  _buildCaloriePresetChip('1,500 kcal (Cut)', 1500, currentDailyGoal, (v) {
                                    setModalState(() {
                                      currentDailyGoal = v;
                                      goalController.text = v.toString();
                                    });
                                  }),
                                  _buildCaloriePresetChip('1,800 kcal (Lean)', 1800, currentDailyGoal, (v) {
                                    setModalState(() {
                                      currentDailyGoal = v;
                                      goalController.text = v.toString();
                                    });
                                  }),
                                  _buildCaloriePresetChip('2,000 kcal (Standard)', 2000, currentDailyGoal, (v) {
                                    setModalState(() {
                                      currentDailyGoal = v;
                                      goalController.text = v.toString();
                                    });
                                  }),
                                  _buildCaloriePresetChip('2,500 kcal (Bulking)', 2500, currentDailyGoal, (v) {
                                    setModalState(() {
                                      currentDailyGoal = v;
                                      goalController.text = v.toString();
                                    });
                                  }),
                                  _buildCaloriePresetChip('3,000 kcal (Athlete)', 3000, currentDailyGoal, (v) {
                                    setModalState(() {
                                      currentDailyGoal = v;
                                      goalController.text = v.toString();
                                    });
                                  }),
                                ],
                              ),
                              const SizedBox(height: 16),

                              // Input & Save Button
                              Row(
                                children: [
                                  Expanded(
                                    child: Container(
                                      height: 48,
                                      padding: const EdgeInsets.symmetric(horizontal: 14),
                                      decoration: BoxDecoration(
                                        color: AppColors.surface,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: Colors.white24),
                                      ),
                                      child: TextField(
                                        controller: goalController,
                                        keyboardType: TextInputType.number,
                                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                                        decoration: const InputDecoration(
                                          border: InputBorder.none,
                                          suffixText: 'kcal / day',
                                          suffixStyle: TextStyle(color: Colors.white60, fontSize: 13),
                                          isDense: true,
                                          contentPadding: EdgeInsets.symmetric(vertical: 14),
                                        ),
                                        onChanged: (val) {
                                          final parsed = int.tryParse(val);
                                          if (parsed != null && parsed >= 500 && parsed <= 10000) {
                                            setModalState(() => currentDailyGoal = parsed);
                                          }
                                        },
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  ElevatedButton(
                                    onPressed: isSaving ? null : () async {
                                      final target = int.tryParse(goalController.text) ?? currentDailyGoal;
                                      if (target < 500 || target > 10000) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('Please enter a target between 500 and 10,000 kcal')),
                                        );
                                        return;
                                      }
                                      setModalState(() => isSaving = true);
                                      final success = await ApiService.updateUserCaloriesGoal(userId, target);
                                      setModalState(() => isSaving = false);
                                      if (success) {
                                        _refreshProfile();
                                        Navigator.pop(ctx);
                                        if (mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              backgroundColor: Colors.green.shade800,
                                              content: Text('✅ Daily target updated to $target kcal! Weekly goal set to ${target * 7} kcal.'),
                                            ),
                                          );
                                        }
                                      }
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.white,
                                      foregroundColor: Colors.black,
                                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                    child: isSaving
                                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                                        : const Text('Save Goal', style: TextStyle(fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Section 3: Today's Meals Intake History
                        Text("Today's GoChef Meals", style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 16)),
                        const SizedBox(height: 10),
                        if (todayMeals.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.1)),
                            ),
                            child: const Center(
                              child: Text(
                                'No GoChef meals ordered today yet.\nOrder any meal to automatically log its calories!',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.white54, fontSize: 13),
                              ),
                            ),
                          )
                        else
                          ...todayMeals.map((order) {
                            final items = order['items'] as List? ?? [];
                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.15)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text('Order #${order['order_id']}', style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 12)),
                                      Text('${order['total_calories']} kcal', style: const TextStyle(color: Colors.orangeAccent, fontWeight: FontWeight.bold, fontSize: 14)),
                                    ],
                                  ),
                                  const Divider(color: Colors.white12, height: 16),
                                  ...items.map((it) => Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 2),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text('${it['name']} x${it['quantity']}', style: const TextStyle(color: Colors.white, fontSize: 13)),
                                        Text('${it['total_calories']} kcal', style: const TextStyle(color: Colors.white60, fontSize: 12)),
                                      ],
                                    ),
                                  )),
                                ],
                              ),
                            );
                          }),
                        const SizedBox(height: 20),
                      ],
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

  Widget _buildCaloriePresetChip(String label, int value, int current, Function(int) onSelect) {
    final bool isSel = current == value;
    return GestureDetector(
      onTap: () => onSelect(value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSel ? Colors.white : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isSel ? Colors.white : Colors.white24),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSel ? Colors.black : Colors.white,
            fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  // ==========================================
  // MAIN BUILD
  // ==========================================
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final appBarBg = isDark ? AppColors.surface.withValues(alpha: 0.8) : Colors.white;
    final appBarBorder = isDark ? AppColors.outlineVariant.withValues(alpha: 0.2) : const Color(0xFFE2E5EA);
    final headerTextColor = isDark ? Colors.white : const Color(0xFF1E232E);
    final headerSubtextColor = isDark ? AppColors.onSurfaceVariant : const Color(0xFF6B7280);
    final iconColor = isDark ? Colors.white : const Color(0xFF1E232E);

    return Scaffold(
      backgroundColor: isDark ? AppColors.background : const Color(0xFFF7F8FA),
      appBar: AppBar(
        toolbarHeight: 80,
        backgroundColor: appBarBg,
        elevation: 0,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/logo_sunset_black.jpg',
                width: 34,
                height: 34,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Image.asset(
                  'assets/images/GoCheflogo.png',
                  width: 34,
                  height: 34,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('GoChef', style: AppTextStyles.headlineLgMobile(color: headerTextColor).copyWith(fontSize: 20)),
                Text(
                  'Your Profile',
                  style: AppTextStyles.labelSm(color: headerSubtextColor),
                ),
              ],
            ),
          ],
        ),
        actions: [
          ChatIconButton(iconColor: iconColor),
          CartIconButton(iconColor: iconColor),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: NotificationBell(iconColor: iconColor),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: appBarBorder, height: 1),
        ),
      ),
      body: FutureBuilder<ProfileData>(
        future: _profileFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: AppColors.primary));
          }
          if (snapshot.hasError) {
            final errorStr = snapshot.error.toString();
            final isNotLoggedIn = errorStr.contains('Not logged in') || errorStr.contains('user_id');

            if (isNotLoggedIn) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                        ),
                        child: const Icon(Icons.person_outline, size: 56, color: AppColors.primary),
                      ),
                      const SizedBox(height: 24),
                      Text('Welcome to GoChef', style: AppTextStyles.headlineLgMobile(color: Colors.white)),
                      const SizedBox(height: 8),
                      const Text(
                        'Sign in to manage your profile, view orders, and redeem dining rewards.',
                        style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 28),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const LoginScreen()),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          child: const Text('Sign In / Register', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.cloud_off, size: 48, color: Colors.white54),
                    const SizedBox(height: 16),
                    Text('Connection Problem', style: AppTextStyles.headlineMd(color: Colors.white)),
                    const SizedBox(height: 8),
                    const Text(
                      'Unable to load your profile at the moment. Please check your connection and tap retry.',
                      style: TextStyle(color: Colors.white60, fontSize: 13),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: _refreshProfile,
                      icon: const Icon(Icons.refresh, color: Colors.white),
                      label: const Text('Retry', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: Text('Failed to load profile: No data', style: TextStyle(color: Colors.white)));
          }
          final user = snapshot.data!.user;
          final orders = snapshot.data!.orders;
          final bonusCoins = snapshot.data!.bonusCoins;

          double totalSpent = 0;
          for (var o in orders) {
            totalSpent += o.totalAmount;
          }
          int orderPoints = (totalSpent * 10).toInt();
          int loyaltyPoints = orderPoints + bonusCoins;

          OrderModel? lastOrder;
          if (orders.isNotEmpty) {
            lastOrder = orders.first;
          }

          return RefreshIndicator(
            color: AppColors.primary,
            backgroundColor: AppColors.surface,
            onRefresh: () async => _refreshProfile(),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(top: 24, left: 20, right: 20, bottom: 120),
              child: Column(
                children: [
                  // Profile Header
                  Column(
                    children: [
                      GestureDetector(
                        onTap: () async {
                          final updated = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PersonalInformationScreen(initialUser: user),
                            ),
                          );
                          if (updated == true) {
                            _refreshProfile();
                          }
                        },
                        child: Stack(
                          alignment: Alignment.bottomRight,
                          children: [
                            Container(
                              width: 96,
                              height: 96,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: AppColors.primaryContainer, width: 2),
                                boxShadow: [BoxShadow(color: AppColors.primaryContainer.withValues(alpha: 0.3), blurRadius: 15)],
                                image: DecorationImage(
                                  image: (user.avatar.isNotEmpty
                                      ? CachedNetworkImageProvider(user.avatar) as ImageProvider
                                      : NetworkImage(user.effectiveAvatar)),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: const BoxDecoration(
                                color: AppColors.primaryContainer,
                                shape: BoxShape.circle,
                                boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 4)],
                              ),
                              child: const Icon(Icons.edit, color: AppColors.onPrimaryContainer, size: 16),
                            )
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(user.name, style: AppTextStyles.headlineLgMobile(color: AppColors.onSurface)),
                      const SizedBox(height: 4),
                      // Gourmet Gold Member Badge (Tap to view tier perks)
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(32),
                          onTap: _showTierBenefitsModal,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.primaryContainer.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(32),
                              border: Border.all(color: AppColors.primaryContainer.withValues(alpha: 0.2)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.stars, color: AppColors.primary, size: 16),
                                const SizedBox(width: 8),
                                Text('GOURMET GOLD MEMBER', style: AppTextStyles.labelSm(color: AppColors.primary).copyWith(letterSpacing: 1, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),

                  // Loyalty Dashboard Card (100% Clickable)
                  Material(
                    color: const Color(0xFF1C2029).withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _showLoyaltyHistoryModal(
                        loyaltyPoints: loyaltyPoints,
                        orderPoints: orderPoints,
                        bonusCoins: bonusCoins,
                        orders: orders,
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.1)),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('LOYALTY POINTS', style: AppTextStyles.labelSm(color: Colors.white70)),
                                    const SizedBox(height: 4),
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text('$loyaltyPoints', style: AppTextStyles.displayLgMobile(color: Colors.white).copyWith(height: 1)),
                                        Padding(
                                          padding: const EdgeInsets.only(bottom: 4, left: 4),
                                          child: Text('pts', style: AppTextStyles.bodyMd(color: Colors.white70)),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceContainerHighest.withValues(alpha: 0.5),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(Icons.history, color: AppColors.onSurfaceVariant),
                                )
                              ],
                            ),
                            const SizedBox(height: 24),
                            // Progress to Platinum (Clickable)
                            GestureDetector(
                              onTap: _showTierBenefitsModal,
                              child: Column(
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text('Progress to Platinum', style: AppTextStyles.labelSm(color: Colors.white70)),
                                      Text('250 pts left', style: AppTextStyles.labelSm(color: Colors.white).copyWith(fontWeight: FontWeight.bold)),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Container(
                                    height: 8,
                                    width: double.infinity,
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: FractionallySizedBox(
                                      alignment: Alignment.centerLeft,
                                      widthFactor: (loyaltyPoints / 1500).clamp(0.1, 1.0),
                                      child: Container(
                                        decoration: BoxDecoration(
                                          gradient: const LinearGradient(colors: [AppColors.primaryContainer, AppColors.tertiaryContainer]),
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 24),
                            // Recent Activity Row (Clickable)
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceContainerLow.withValues(alpha: 0.4),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.1)),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('Recent Activity', style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant)),
                                        const SizedBox(height: 4),
                                        if (lastOrder != null)
                                          Text('+${(lastOrder.totalAmount * 10).toInt()} pts from "${lastOrder.kitchenName}"', style: AppTextStyles.bodyMd(color: AppColors.onSurface), overflow: TextOverflow.ellipsis)
                                        else if (bonusCoins > 0)
                                          Text('+$bonusCoins pts from Daily Check-ins', style: AppTextStyles.bodyMd(color: AppColors.onSurface))
                                        else
                                          Text('No recent activity', style: AppTextStyles.bodyMd(color: AppColors.onSurface)),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.arrow_forward_ios, color: Colors.white, size: 16),
                                ],
                              ),
                            )
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Rewards Gallery
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Rewards Gallery', style: AppTextStyles.headlineMd(color: AppColors.onSurface)),
                      GestureDetector(
                        onTap: () => _showRewardsGalleryModal(loyaltyPoints),
                        child: Text('View All', style: AppTextStyles.labelSm(color: Colors.white).copyWith(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 160,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _buildRewardCard(
                          icon: Icons.delivery_dining,
                          color: AppColors.primary,
                          title: 'Free Delivery',
                          subtitle: 'Valid for 3 days',
                          buttonText: 'Claim',
                          isLocked: false,
                          isClaimed: _claimedPerks.contains('Free Delivery'),
                          onTap: () => _claimPerk('Free Delivery', 0, currentPoints: loyaltyPoints),
                        ),
                        const SizedBox(width: 16),
                        _buildRewardCard(
                          icon: Icons.percent,
                          color: AppColors.tertiary,
                          title: '10% Off Order',
                          subtitle: '500 Points',
                          buttonText: loyaltyPoints >= 500 ? 'Claim' : '500 pts',
                          isLocked: loyaltyPoints < 500,
                          isClaimed: _claimedPerks.contains('10% Off Order'),
                          onTap: () => _claimPerk('10% Off Order', 500, currentPoints: loyaltyPoints),
                        ),
                        const SizedBox(width: 16),
                        _buildRewardCard(
                          icon: Icons.wine_bar,
                          color: AppColors.primary,
                          title: 'Free Mocktail',
                          subtitle: 'With any entree',
                          buttonText: 'Claim',
                          isLocked: false,
                          isClaimed: _claimedPerks.contains('Free Mocktail'),
                          onTap: () => _claimPerk('Free Mocktail', 0, currentPoints: loyaltyPoints),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Calories Tracker Card (Daily & Weekly - Tap to open management & edit goal)
                  FutureBuilder<Map<String, dynamic>?>(
                    future: ApiService.getUserCalories(user.id),
                    builder: (context, calSnap) {
                      final int dailyCal = calSnap.data?['daily_calories'] ?? 0;
                      final int weeklyCal = calSnap.data?['weekly_calories'] ?? 0;
                      final int dailyGoal = calSnap.data?['daily_goal'] ?? 2000;
                      final int weeklyGoal = calSnap.data?['weekly_goal'] ?? 14000;
                      final int dailyPct = calSnap.data?['daily_percentage'] ?? ((dailyCal / dailyGoal) * 100).toInt().clamp(0, 100);

                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => _showCaloriesModal(user.id, dailyGoal, weeklyGoal, calSnap.data),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 32),
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1C2029).withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.orange.withValues(alpha: 0.25)),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.orange.withValues(alpha: 0.05),
                                  blurRadius: 16,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Header
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: Colors.orange.withValues(alpha: 0.15),
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(Icons.local_fire_department, color: Colors.orangeAccent, size: 22),
                                        ),
                                        const SizedBox(width: 12),
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Calories Tracker',
                                              style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontSize: 16, fontWeight: FontWeight.bold),
                                            ),
                                            Text(
                                              'Tap to customize target & meals',
                                              style: AppTextStyles.labelSm(color: Colors.orangeAccent).copyWith(fontSize: 11),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: Colors.orange.withValues(alpha: 0.12),
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
                                          ),
                                          child: Text(
                                            '$dailyPct% Daily',
                                            style: const TextStyle(color: Colors.orangeAccent, fontWeight: FontWeight.bold, fontSize: 11),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        const Icon(Icons.arrow_forward_ios, color: Colors.white70, size: 12),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 18),

                                // Daily & Weekly Stats Row
                                Row(
                                  children: [
                                    // Daily Box
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.all(14),
                                        decoration: BoxDecoration(
                                          color: AppColors.surfaceContainerLow,
                                          borderRadius: BorderRadius.circular(14),
                                          border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.15)),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                const Icon(Icons.today, size: 14, color: Colors.white70),
                                                const SizedBox(width: 6),
                                                Text('Daily', style: AppTextStyles.labelSm(color: Colors.white70).copyWith(fontWeight: FontWeight.w600)),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            Row(
                                              crossAxisAlignment: CrossAxisAlignment.baseline,
                                              textBaseline: TextBaseline.alphabetic,
                                              children: [
                                                Text(
                                                  '$dailyCal',
                                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 22),
                                                ),
                                                const SizedBox(width: 4),
                                                const Text('kcal', style: TextStyle(color: Colors.white54, fontSize: 12)),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text('Target: $dailyGoal kcal', style: const TextStyle(color: Colors.white38, fontSize: 10)),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),

                                    // Weekly Box
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.all(14),
                                        decoration: BoxDecoration(
                                          color: AppColors.surfaceContainerLow,
                                          borderRadius: BorderRadius.circular(14),
                                          border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.15)),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                const Icon(Icons.date_range, size: 14, color: Colors.white70),
                                                const SizedBox(width: 6),
                                                Text('Weekly', style: AppTextStyles.labelSm(color: Colors.white70).copyWith(fontWeight: FontWeight.w600)),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            Row(
                                              crossAxisAlignment: CrossAxisAlignment.baseline,
                                              textBaseline: TextBaseline.alphabetic,
                                              children: [
                                                Text(
                                                  '$weeklyCal',
                                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 22),
                                                ),
                                                const SizedBox(width: 4),
                                                const Text('kcal', style: TextStyle(color: Colors.white54, fontSize: 12)),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text('Target: $weeklyGoal kcal', style: const TextStyle(color: Colors.white38, fontSize: 10)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),

                                // Daily Progress Bar
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    value: (dailyCal / dailyGoal).clamp(0.0, 1.0),
                                    minHeight: 6,
                                    backgroundColor: Colors.white12,
                                    valueColor: const AlwaysStoppedAnimation<Color>(Colors.orangeAccent),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),

                  // Account Management List
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Account Management', style: AppTextStyles.headlineMd(color: isDark ? Colors.white : const Color(0xFF1E232E))),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1C2029).withValues(alpha: 0.7) : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isDark ? AppColors.outlineVariant.withValues(alpha: 0.1) : const Color(0xFFE2E5EA)),
                    ),
                    child: Column(
                      children: [
                        _buildListTile(Icons.person_outline, 'Personal Information', () async {
                          final updated = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PersonalInformationScreen(initialUser: user),
                            ),
                          );
                          if (updated == true) {
                            _refreshProfile();
                          }
                        }),
                        Divider(color: isDark ? AppColors.outlineVariant.withValues(alpha: 0.1) : const Color(0xFFE2E5EA), height: 1),
                        _buildListTile(Icons.inbox, 'Messages / Inbox', () {
                          Navigator.push(context, MaterialPageRoute(builder: (context) => const InboxScreen()));
                        }),
                        Divider(color: isDark ? AppColors.outlineVariant.withValues(alpha: 0.1) : const Color(0xFFE2E5EA), height: 1),
                        _buildListTile(Icons.credit_card, 'Payment Methods', () {
                          Navigator.push(context, MaterialPageRoute(builder: (context) => const PaymentMethodsScreen()));
                        }),
                        Divider(color: isDark ? AppColors.outlineVariant.withValues(alpha: 0.1) : const Color(0xFFE2E5EA), height: 1),
                        _buildListTile(Icons.location_on, 'Delivery Addresses', () {
                          Navigator.push(context, MaterialPageRoute(builder: (context) => const AddressSelectionScreen(isSelectionMode: false)));
                        }),
                        Divider(color: isDark ? AppColors.outlineVariant.withValues(alpha: 0.1) : const Color(0xFFE2E5EA), height: 1),
                        _buildListTile(Icons.health_and_safety_outlined, 'Food Allergies & Safety', () {
                          _showAllergiesDialog();
                        }),
                        Divider(color: isDark ? AppColors.outlineVariant.withValues(alpha: 0.1) : const Color(0xFFE2E5EA), height: 1),
                        _buildListTile(Icons.card_giftcard, 'Invite Neighbors & Earn \$10', () {
                          Navigator.push(context, MaterialPageRoute(builder: (context) => const ReferralScreen()));
                        }),
                        Divider(color: isDark ? AppColors.outlineVariant.withValues(alpha: 0.1) : const Color(0xFFE2E5EA), height: 1),
                        _buildListTile(Icons.receipt_long, 'Order History', () {
                          Navigator.push(context, MaterialPageRoute(builder: (context) => const OrderHistoryScreen()));
                        }),
                        Divider(color: isDark ? AppColors.outlineVariant.withValues(alpha: 0.1) : const Color(0xFFE2E5EA), height: 1),
                        _buildListTile(Icons.security, 'Security & Password', () {
                          Navigator.push(context, MaterialPageRoute(builder: (context) => const SecurityPasswordScreen()));
                        }),
                        Divider(color: isDark ? AppColors.outlineVariant.withValues(alpha: 0.1) : const Color(0xFFE2E5EA), height: 1),
                        _buildListTile(Icons.settings, 'Settings', () {
                          Navigator.push(context, MaterialPageRoute(builder: (context) => const SettingsScreen()));
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Support & About
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Support & About', style: AppTextStyles.headlineMd(color: isDark ? Colors.white : const Color(0xFF1E232E))),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1C2029).withValues(alpha: 0.7) : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isDark ? AppColors.outlineVariant.withValues(alpha: 0.1) : const Color(0xFFE2E5EA)),
                    ),
                    child: Column(
                      children: [
                        _buildListTile(Icons.help_outline, 'Help Center: Support & FAQs', () {
                          Navigator.push(context, MaterialPageRoute(builder: (context) => const HelpCenterScreen()));
                        }),
                        Divider(color: isDark ? AppColors.outlineVariant.withValues(alpha: 0.1) : const Color(0xFFE2E5EA), height: 1),
                        _buildListTile(Icons.description_outlined, 'About GoChef', () {
                          Navigator.push(context, MaterialPageRoute(builder: (context) => const AboutScreen()));
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Switch to Admin Dashboard / Switch to Chef Dashboard / Become a Chef
                  if (user.role == 'admin')
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => const AdminDashboardScreen()),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.amber.shade700,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.shield, color: Colors.white),
                            const SizedBox(width: 8),
                            Text('Open Admin Control Panel', style: AppTextStyles.bodyMd(color: Colors.white).copyWith(fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    )
                  else if (user.role == 'chef')
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: ElevatedButton(
                        onPressed: () async {
                          await ApiService.saveUserId(user.id, role: 'chef', kitchenId: user.kitchenId);
                          if (context.mounted) {
                            Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(builder: (context) => const ChefMainNavigation()),
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.storefront, color: AppColors.onPrimary),
                            const SizedBox(width: 8),
                            Text('Switch to Chef Dashboard', style: AppTextStyles.bodyMd(color: AppColors.onPrimary).copyWith(fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.push(context, MaterialPageRoute(builder: (context) => BecomeChefScreen(userId: user.id)));
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.storefront, color: AppColors.onPrimary),
                            const SizedBox(width: 8),
                            Text('Become a Chef', style: AppTextStyles.bodyMd(color: AppColors.onPrimary).copyWith(fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ),

                  const SizedBox(height: 16),

                  // Logout Button
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: OutlinedButton(
                      onPressed: () async {
                        final shouldLogout = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            backgroundColor: AppColors.surfaceContainerHigh,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                            title: const Text('Log out?', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                            content: const Text('Are you sure you want to log out?', style: TextStyle(color: AppColors.onSurfaceVariant)),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Cancel', style: TextStyle(color: Colors.white70)),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.error,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Log Out', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        );

                        if (shouldLogout == true && context.mounted) {
                          await ApiService.logout();
                          if (context.mounted) {
                            Navigator.of(context).pushAndRemoveUntil(
                              MaterialPageRoute(builder: (context) => const LoginScreen()),
                              (Route<dynamic> route) => false,
                            );
                          }
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.redAccent),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.logout, color: Colors.redAccent),
                          const SizedBox(width: 8),
                          Text('Log Out', style: AppTextStyles.bodyMd(color: Colors.redAccent)),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),
                  Center(
                    child: Text(
                      'GoChef x The GRUB Next Door!',
                      style: AppTextStyles.labelSm(color: Colors.white60).copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildListTile(IconData icon, String title, VoidCallback? onTap) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final itemTextColor = isDark ? Colors.white : const Color(0xFF1E232E);
    final itemIconColor = isDark ? Colors.white : const Color(0xFF1E232E);
    final itemTrailingColor = isDark ? Colors.white70 : const Color(0xFF6B7280);

    return ListTile(
      leading: Icon(icon, color: itemIconColor),
      title: Text(title, style: AppTextStyles.bodyLg(color: itemTextColor)),
      trailing: Icon(Icons.arrow_forward_ios, color: itemTrailingColor, size: 16),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      onTap: onTap,
    );
  }

  Widget _buildRewardCard({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required String buttonText,
    required bool isLocked,
    bool isClaimed = false,
    required VoidCallback? onTap,
  }) {
    return Container(
      width: 160,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
            ),
            child: Icon(icon, color: Colors.white, size: 24),
          ),
          const Spacer(),
          Text(title, style: AppTextStyles.bodyMd(color: AppColors.onSurface)),
          const SizedBox(height: 2),
          Text(subtitle, style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant)),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 32,
            child: ElevatedButton(
              onPressed: (isClaimed || isLocked) ? null : onTap,
              style: ElevatedButton.styleFrom(
                backgroundColor: isClaimed 
                    ? const Color(0xFF2E384D)
                    : (isLocked ? AppColors.surfaceContainerHighest : color),
                foregroundColor: isClaimed ? Colors.white70 : (isLocked ? AppColors.onSurfaceVariant : Colors.white),
                disabledBackgroundColor: isClaimed ? const Color(0xFF2E384D) : AppColors.surfaceContainerHighest,
                disabledForegroundColor: isClaimed ? Colors.white70 : AppColors.onSurfaceVariant,
                elevation: 0,
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: Text(
                isClaimed ? 'Claimed ✓' : buttonText,
                style: AppTextStyles.labelSm(color: isClaimed ? Colors.white70 : (isLocked ? AppColors.onSurfaceVariant : Colors.white)).copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
