import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';
import '../legal/terms_of_service_screen.dart';
import '../legal/privacy_policy_screen.dart';
import '../legal/disclaimer_screen.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  VideoPlayerController? _videoController;
  bool _isVideoReady = false;
  bool _isMuted = true;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  Future<void> _initVideo() async {
    try {
      final controller = VideoPlayerController.asset('assets/videos/gochef_about.mp4');
      _videoController = controller;
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(0.0);
      await controller.play();
      if (mounted) {
        setState(() => _isVideoReady = true);
      }
    } catch (_) {
      // Fallback gracefully in environments without platform video support (e.g. widget tests)
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  void _toggleMute() {
    final controller = _videoController;
    if (controller == null) return;
    setState(() {
      _isMuted = !_isMuted;
      controller.setVolume(_isMuted ? 0.0 : 1.0);
    });
  }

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
      body: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
                child: Column(
                  children: [
                    Image.asset(
                      'assets/images/logo.png',
                      width: 110,
                      height: 110,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) =>
                          Image.asset('assets/images/GoCheflogo.png', width: 110, height: 110, fit: BoxFit.contain),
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
                    const SizedBox(height: 16),
                    Text(
                      'GoChef connects millions of foodies with (Eat LOCAL) at-home chefs that offer; on-demand, fresh-to-order and quality care room-service like dining options for a cultural, culinary, communal experience we call ‘The GRUB Next Door’. -GoChef x There\'s No Plate Like Home!',
                      style: AppTextStyles.bodyMd(color: Colors.white.withValues(alpha: 0.95)),
                      textAlign: TextAlign.justify,
                    ),
                    const SizedBox(height: 24),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        height: 210,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: _isVideoReady && _videoController != null
                            ? Stack(
                                alignment: Alignment.center,
                                children: [
                                  SizedBox.expand(
                                    child: FittedBox(
                                      fit: BoxFit.cover,
                                      child: SizedBox(
                                        width: _videoController!.value.size.width,
                                        height: _videoController!.value.size.height,
                                        child: VideoPlayer(_videoController!),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    right: 10,
                                    bottom: 10,
                                    child: GestureDetector(
                                      onTap: _toggleMute,
                                      child: Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.6),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(
                                          _isMuted ? Icons.volume_off : Icons.volume_up,
                                          color: Colors.white,
                                          size: 18,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : Center(
                                child: Image.asset(
                                  'assets/images/GoCheflogo.png',
                                  width: 84,
                                  height: 84,
                                  fit: BoxFit.contain,
                                ),
                              ),
                      ),
                    ),
                    const Spacer(),
                    const SizedBox(height: 28),
                    _buildLink(context, 'Terms of Service', const TermsOfServiceScreen()),
                    const SizedBox(height: 12),
                    _buildLink(context, 'Privacy Policy', const PrivacyPolicyScreen()),
                    const SizedBox(height: 12),
                    _buildLink(context, 'Disclaimer', const DisclaimerScreen()),
                    const SizedBox(height: 18),
                    Text(
                      '© 2026 GoChef x The GRUB Next Door! All rights reserved.',
                      style: AppTextStyles.labelSm(color: Colors.white60),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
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
