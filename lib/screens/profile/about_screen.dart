import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';
import '../legal/terms_of_service_screen.dart';
import '../legal/privacy_policy_screen.dart';
import '../legal/disclaimer_screen.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.midnight,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('About GoChef', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Image.asset(
                  'assets/images/logo_sunset_black.jpg',
                  width: 100,
                  height: 100,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Image.asset('assets/images/logo.png', width: 100, height: 100, fit: BoxFit.cover),
                ),
              ),
              const SizedBox(height: 8),
              Opacity(
                opacity: 0.95,
                child: Text(
                  'The GRUB Next Door',
                  style: AppTextStyles.bodyMd(color: Colors.white).copyWith(
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'GoChef • Version 2.1.1',
                style: AppTextStyles.labelSm(color: Colors.white70).copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),
              Text(
                'GoChef connects foodies with at-home; chefs, vetted cooks, food trucks, street vendors & caterers to provide home cooked room service like dining options nearby, convenient & good just for you!',
                style: AppTextStyles.bodyMd(color: Colors.white.withValues(alpha: 0.95)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              // Wakanda Kitchen background image under the about GoChef text
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  height: 200,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Image.network(
                    'https://thegrubnextdoor.com/uploads/img_6aec19e718fd9_1793858023.jpg',
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox(),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              _buildLink(context, 'Terms of Service', const TermsOfServiceScreen()),
              const SizedBox(height: 14),
              _buildLink(context, 'Privacy Policy', const PrivacyPolicyScreen()),
              const SizedBox(height: 14),
              _buildLink(context, 'Disclaimer', const DisclaimerScreen()),
              const SizedBox(height: 24),
              Text(
                '© 2026 GoChef x The GRUB Next Door! All rights reserved.',
                style: AppTextStyles.labelSm(color: Colors.white60),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLink(BuildContext context, String text, Widget destination) {
    return InkWell(
      onTap: () {
        Navigator.push(context, MaterialPageRoute(builder: (_) => destination));
      },
      child: Text(
        text,
        style: AppTextStyles.bodyMd(color: Colors.white).copyWith(
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
