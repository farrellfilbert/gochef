import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';

class HelpCenterScreen extends StatefulWidget {
  const HelpCenterScreen({super.key});

  @override
  State<HelpCenterScreen> createState() => _HelpCenterScreenState();
}

class _HelpCenterScreenState extends State<HelpCenterScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  final List<Map<String, String>> _allFaqs = [
    {
      'q': 'How do I track my live order?',
      'a': 'You can track your order in real-time from the "Tracking" bottom navigation menu or through your Order History. You\'ll see live progress: Scheduled, Preparing, Driver Pickup, and Out for Delivery with estimated time.',
    },
    {
      'q': 'How does Dine-In Booking work?',
      'a': 'When checking out, switch your order type to "Dine-In Booking". Select your preferred table reservation date and time slot. Enjoy the culinary experience directly at the chef\'s kitchen with zero delivery fee!',
    },
    {
      'q': 'Can I send photos to the chef in Live Chat?',
      'a': 'Yes! In the live chat screen with any kitchen, simply tap the camera icon next to the message input. You can attach photos of food preferences, dietary notes, or delivery landmark photos.',
    },
    {
      'q': 'Can I change my delivery address after ordering?',
      'a': 'If the order is still in "Pending" status, you can message the chef directly via Live Chat to adjust your delivery destination. You can also save multiple permanent addresses in your User Profile.',
    },
    {
      'q': 'What payment methods do you accept?',
      'a': 'We accept all major Credit and Debit Cards (Mastercard, Visa, American Express), Apple Pay, Google Pay, and Cash on Delivery.',
    },
    {
      'q': 'How do promo codes and discount vouchers work?',
      'a': 'Enter your valid promo code on the Checkout screen and tap "Apply". Your discount will be calculated automatically and deducted from your order subtotal before payment.',
    },
    {
      'q': 'How do I leave a review and rating for the chef?',
      'a': 'Once your order is marked "Completed", a ⭐ Rate Your Experience banner will appear on your tracking screen and Order History. Tap it to select 1-5 stars, choose quick feedback tags, and leave a review!',
    },
    {
      'q': 'How is the 5-mile kitchen radius calculated?',
      'a': 'Our Map Explorer automatically shows all verified private chefs and boutique kitchens located within a 5-mile radius from your location to ensure food arrives piping hot and fresh.',
    },
    {
      'q': 'What if I have severe food allergies or dietary preferences?',
      'a': 'Each dish displays detailed descriptions and allergy badges (Vegan, Halal, Gluten-Free, Nut-Free). You can also leave specific preparation notes during checkout or message the chef directly.',
    },
    {
      'q': 'How do I cancel or modify an order?',
      'a': 'Orders can be cancelled directly while still in "Pending" status. If preparation has begun, please contact the chef immediately via the in-app Live Chat or text our support line.',
    },
    {
      'q': 'What is the refund policy?',
      'a': 'If an order is cancelled or an item is unavailable, a full refund is automatically issued back to your original payment method within 1 to 3 business days.',
    },
    {
      'q': 'How can I become a Chef on GoChef x The GRUB Next Door?',
      'a': 'Go to your User Profile and tap "Become a Chef". Fill out your kitchen profile details, submit your food safety documentation, and our team will verify your kitchen within 24 hours!',
    },
    {
      'q': 'How do I contact customer support?',
      'a': 'You can reach us 24/7 through our AI Support Assistant on the Contact Support page, text us at +1 (555) 123-4567, or email support@thegrubnextdoor.com.',
    },
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filteredFaqs = _searchQuery.isEmpty
        ? _allFaqs
        : _allFaqs.where((faq) {
            return faq['q']!.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                faq['a']!.toLowerCase().contains(_searchQuery.toLowerCase());
          }).toList();

    return Scaffold(
      backgroundColor: AppColors.midnight,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Help Center: Support & FAQs', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // GoChef Logo Centered at Top of Page
          Center(
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Image.asset(
                    'assets/images/logo_sunset_black.jpg',
                    width: 90,
                    height: 90,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Image.asset('assets/images/logo.png', width: 90, height: 90, fit: BoxFit.cover),
                  ),
                ),
                const SizedBox(height: 6),
                Opacity(
                  opacity: 0.9,
                  child: Text(
                    'The Grub Next Door',
                    style: AppTextStyles.bodyMd(color: Colors.white).copyWith(
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'How can we help you?',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                ),
                const SizedBox(height: 4),
                const Text(
                  'GoChef x The GRUB Next Door Knowledge Base',
                  style: TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Direct Support Card (Text Line & Email Us)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.support_agent, color: AppColors.primary, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Direct Customer Support',
                        style: AppTextStyles.bodyMd(color: Colors.white).copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.sms_outlined, color: Colors.greenAccent, size: 18),
                    const SizedBox(width: 8),
                    const Text('Text Line: ', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
                    Expanded(
                      child: SelectableText(
                        '+1 (818) 925-8152',
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.email_outlined, color: Colors.lightBlueAccent, size: 18),
                    const SizedBox(width: 8),
                    const Text('Email Us: ', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
                    Expanded(
                      child: SelectableText(
                        'Hello@GoChef.com',
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Search Field
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white24),
            ),
            child: TextField(
              controller: _searchController,
              cursorColor: Colors.white,
              onChanged: (val) {
                setState(() {
                  _searchQuery = val.trim();
                });
              },
              decoration: InputDecoration(
                hintText: 'Search FAQs, topics, delivery, dine-in...',
                hintStyle: const TextStyle(color: Colors.white70),
                prefixIcon: const Icon(Icons.search, color: Colors.white),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, color: Colors.white70, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                border: InputBorder.none,
              ),
              style: const TextStyle(color: Colors.white),
            ),
          ),
          const SizedBox(height: 24),

          Text(
            'Frequently Asked Questions (${filteredFaqs.length})',
            style: AppTextStyles.headlineMd(color: Colors.white).copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),

          if (filteredFaqs.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Column(
                  children: [
                    const Icon(Icons.search_off, size: 48, color: Colors.white38),
                    const SizedBox(height: 8),
                    Text(
                      'No matching answers found for "$_searchQuery"',
                      style: const TextStyle(color: Colors.white60, fontSize: 14),
                    ),
                  ],
                ),
              ),
            )
          else
            ...filteredFaqs.map((faq) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _buildFaqItem(faq['q']!, faq['a']!),
                )),
        ],
      ),
    );
  }

  Widget _buildFaqItem(String question, String answer) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(
          question,
          style: AppTextStyles.bodyMd(color: AppColors.onSurface).copyWith(fontWeight: FontWeight.bold),
        ),
        iconColor: AppColors.primary,
        collapsedIconColor: AppColors.onSurfaceVariant,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Text(
              answer,
              style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant).copyWith(height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
