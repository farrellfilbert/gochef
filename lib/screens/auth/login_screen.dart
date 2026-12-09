import 'dart:ui';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';
import '../../main.dart';
import '../../services/api_service.dart';
import 'login_phone_otp_screen.dart';
import 'sign_up_screen.dart';
import 'chef_login_screen.dart';
import 'forgot_password_screen.dart';
import '../chef_dashboard/chef_main_navigation.dart';
import '../admin/admin_dashboard_screen.dart';

/// Login Main Screen — replicates Login Main.html exactly
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _emailController = TextEditingController();
  final FocusNode _emailFocusNode = FocusNode();
  final TextEditingController _passwordController = TextEditingController();
  final FocusNode _passwordFocusNode = FocusNode();
  bool _isLoading = false;
  bool _obscurePassword = true;

  late AnimationController _floatController;
  late Animation<double> _floatAnimation;

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat(reverse: true);
    _floatAnimation = Tween<double>(begin: 0, end: -20).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.easeInOut),
    );
    _emailFocusNode.addListener(() => setState(() {}));
    _passwordFocusNode.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _floatController.dispose();
    _emailController.dispose();
    _emailFocusNode.dispose();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  void _onContinue() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Email and password cannot be empty')),
      );
      return;
    }

    setState(() => _isLoading = true);
    
    try {
      final response = await http.post(
        Uri.parse('${ApiService.baseUrl}/login.php'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'password': password,
        }),
      );

      if (!mounted) return;
      setState(() => _isLoading = false);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
          if (data['success']) {
            final userRole = data['user']['role']?.toString() ?? 'user';
            await ApiService.saveUserId(
              data['user']['id'].toString(), 
              role: userRole, 
              kitchenId: data['user']['kitchen_id']?.toString()
            );
            if (!mounted) return;

            if (userRole == 'admin') {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (context) => const AdminDashboardScreen()),
              );
            } else if (userRole == 'chef') {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (context) => const ChefMainNavigation()),
              );
            } else {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (context) => const MainNavigation()),
              );
            }
          } else {
            _showError(data['error'] ?? 'Login failed');
          }
        } else {
          String errMsg = 'Invalid email or password';
          try {
            final errData = jsonDecode(response.body);
            if (errData['error'] != null) {
              errMsg = errData['error'];
            }
          } catch (_) {}

          if (response.statusCode == 403 || errMsg.toLowerCase().contains('suspended')) {
            showDialog(
              context: context,
              builder: (ctx) => AlertDialog(
                backgroundColor: AppColors.surface,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                title: const Row(
                  children: [
                    Icon(Icons.block, color: Colors.redAccent),
                    SizedBox(width: 10),
                    Text('Account Suspended', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  ],
                ),
                content: Text(
                  errMsg,
                  style: const TextStyle(color: AppColors.onSurfaceVariant, fontSize: 14),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('OK', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            );
          } else {
            _showError(errMsg);
          }
        }
      } catch (e) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        _showError('Error: $e');
      }
    }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.redAccent,
      ),
    );
  }

  Future<void> _onGoogleLogin() async {
    setState(() => _isLoading = true);
    try {
      final GoogleSignIn googleSignIn = GoogleSignIn(
        clientId: defaultTargetPlatform == TargetPlatform.iOS
            ? '1055253793767-b9fl45vdimn71g227lq2daf4ck2557e6.apps.googleusercontent.com'
            : '1055253793767-as9i19kkmka2ootv8rublt7qvo31ovrb.apps.googleusercontent.com',
        serverClientId: '1055253793767-as9i19kkmka2ootv8rublt7qvo31ovrb.apps.googleusercontent.com',
      );
      final GoogleSignInAccount? account = await googleSignIn.signIn();
      
      if (account != null) {
        final response = await http.post(
          Uri.parse('${ApiService.baseUrl}/login_google.php'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': account.email,
            'name': account.displayName ?? 'Google User',
            'google_id': account.id,
          }),
        );
        
        if (!mounted) return;
        
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
            if (data['success']) {
              final userRole = data['user']['role']?.toString() ?? 'user';
              await ApiService.saveUserId(
                data['user']['id'].toString(), 
                role: userRole, 
                kitchenId: data['user']['kitchen_id']?.toString()
              );
              if (!mounted) return;
              if (userRole == 'admin') {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (context) => const AdminDashboardScreen()),
                );
              } else if (userRole == 'chef') {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (context) => const ChefMainNavigation()),
                );
              } else {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (context) => const MainNavigation()),
                );
              }
            } else {
            _showError(data['error'] ?? 'Login failed');
          }
        } else {
          _showError('Server error during Google login');
        }
      }
    } catch (e) {
      if (!mounted) return;
      _showError('Google sign in failed or cancelled');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _onAppleLogin() async {
    setState(() => _isLoading = true);
    try {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );

      final fullName = [
        credential.givenName,
        credential.familyName,
      ].where((name) => name != null && name.trim().isNotEmpty).join(' ').trim();

      final response = await http.post(
        Uri.parse('${ApiService.baseUrl}/login_apple.php'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'apple_id': credential.userIdentifier,
          'email': credential.email ?? '',
          'name': fullName.isNotEmpty ? fullName : 'Apple User',
        }),
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          final userRole = data['user']['role']?.toString() ?? 'user';
          await ApiService.saveUserId(
            data['user']['id'].toString(),
            role: userRole,
            kitchenId: data['user']['kitchen_id']?.toString(),
          );
          if (!mounted) return;
          if (userRole == 'admin') {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const AdminDashboardScreen()),
            );
          } else if (userRole == 'chef') {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const ChefMainNavigation()),
            );
          } else {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const MainNavigation()),
            );
          }
        } else {
          _showError(data['error'] ?? 'Login failed');
        }
      } else {
        _showError('Server error during Apple login');
      }
    } catch (e) {
      if (!mounted) return;
      final errorStr = e.toString().toLowerCase();
      if (errorStr.contains('canceled') || errorStr.contains('cancelled')) {
        // User cancelled Apple dialog, dismiss cleanly
        return;
      } else if (errorStr.contains('1000') || errorStr.contains('unknown') || errorStr.contains('authorizationerror')) {
        _showError('Apple Sign In is currently unavailable on this device. Please sign in with Google or Email.');
      } else {
        _showError('Could not complete Apple sign in. Please try again or use another login method.');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.midnight,
      body: Stack(
        children: [
          // ─── Atmospheric Background Glows ───
          Positioned(
            top: -MediaQuery.of(context).size.height * 0.1,
            left: -MediaQuery.of(context).size.width * 0.1,
            child: Container(
              width: MediaQuery.of(context).size.width * 0.5,
              height: MediaQuery.of(context).size.height * 0.5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primary.withValues(alpha: 0.1),
              ),
            ),
          ),
          Positioned(
            bottom: -MediaQuery.of(context).size.height * 0.1,
            right: -MediaQuery.of(context).size.width * 0.1,
            child: Container(
              width: MediaQuery.of(context).size.width * 0.5,
              height: MediaQuery.of(context).size.height * 0.5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.tertiaryContainer.withValues(alpha: 0.05),
              ),
            ),
          ),
          // Blur the background glows
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: const SizedBox(),
            ),
          ),

          // ─── Main Content ───
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 48),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    children: [
                      // ─── Logo Area ───
                      _buildLogoArea(),
                      const SizedBox(height: 48),

                      // ─── Glassmorphism Card ───
                      _buildGlassCard(),

                      // ─── Footer ───
                      const SizedBox(height: 48),
                      _buildFooter(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogoArea() {
    return Column(
      children: [
        // Logo icon with subtle bounce/float (same as loading screen)
        AnimatedBuilder(
          animation: _floatAnimation,
          builder: (context, child) => Transform.translate(
            offset: Offset(0, _floatAnimation.value * 0.3),
            child: child,
          ),
          child: Image.asset(
            'assets/images/logo.png',
            width: 128,
            height: 128,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Image.asset(
              'assets/images/GoCheflogo.png',
              width: 128,
              height: 128,
              fit: BoxFit.contain,
            ),
          ),
        ),
        const SizedBox(height: 8),
        // Subtitle
        Opacity(
          opacity: 0.85,
          child: Text(
            'The Grub Next Door',
            style: AppTextStyles.bodyMd(color: Colors.white).copyWith(
              letterSpacing: 1.2,
              fontWeight: FontWeight.w600,
              fontSize: 15,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGlassCard() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(32),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 500),
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: AppColors.glassBackground,
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: AppColors.glassBorder),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 32,
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ─── Welcome Text ───
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'Welcome Back  ',
                        style: AppTextStyles.headlineLgMobile(color: AppColors.onSurface),
                      ),
                      const TextSpan(
                        text: '…There’s No Plates Like Home!',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                ),
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'Sign in to browse room service/like dining options near you!',
                  maxLines: 1,
                  style: AppTextStyles.bodyMd(color: AppColors.onSurfaceVariant),
                ),
              ),
              const SizedBox(height: 24),

              // ─── Social Login Buttons ───
              Row(
                children: [
                  Expanded(
                    child: _buildSocialButton(
                      'Google',
                      _buildGoogleIcon(),
                      onTap: _isLoading ? null : _onGoogleLogin,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildSocialButton(
                      'Apple',
                      _buildAppleIcon(),
                      onTap: _isLoading ? null : _onAppleLogin,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // ─── Separator ───
              _buildSeparator(),
              const SizedBox(height: 24),

              // ─── Email Input ───
              _buildEmailLabel(),
              const SizedBox(height: 8),
              _buildEmailInput(),
              const SizedBox(height: 16),
              _buildPasswordLabel(),
              const SizedBox(height: 8),
              _buildPasswordInput(),
              const SizedBox(height: 32),
              _buildContinueButton(),
              const SizedBox(height: 48),

              // ─── Bottom Links ───
              _buildBottomLinks(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSocialButton(String label, Widget icon, {VoidCallback? onTap}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppColors.outline.withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon,
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: AppTextStyles.labelMono(color: AppColors.onSurface),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGoogleIcon() {
    return SizedBox(
      width: 20,
      height: 20,
      child: CustomPaint(painter: _GoogleLogoPainter()),
    );
  }

  Widget _buildAppleIcon() {
    return const Icon(Icons.apple, color: Colors.white, size: 20);
  }

  Widget _buildSeparator() {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 1,
            color: AppColors.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
        Flexible(
          flex: 3,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Opacity(
              opacity: 0.6,
              child: Text(
                'OR CONTINUE WITH EMAIL',
                style: AppTextStyles.labelSm(color: AppColors.onSurfaceVariant).copyWith(
                  letterSpacing: 1.5,
                ),
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
        Expanded(
          child: Container(
            height: 1,
            color: AppColors.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
      ],
    );
  }

  Widget _buildEmailLabel() {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        'Email Address',
        style: AppTextStyles.labelMono(color: Colors.white70),
      ),
    );
  }

  Widget _buildEmailInput() {
    return AnimatedScale(
      scale: _emailFocusNode.hasFocus ? 1.01 : 1.0,
      duration: const Duration(milliseconds: 200),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _emailFocusNode.hasFocus
                ? Colors.white
                : AppColors.outlineVariant.withValues(alpha: 0.5),
          ),
          boxShadow: _emailFocusNode.hasFocus
              ? [
                  BoxShadow(
                    color: Colors.white.withValues(alpha: 0.15),
                    blurRadius: 8,
                  ),
                ]
              : null,
        ),
        child: TextField(
          controller: _emailController,
          focusNode: _emailFocusNode,
          keyboardType: TextInputType.emailAddress,
          style: AppTextStyles.bodyMd(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'chef@gochef.com',
            hintStyle: AppTextStyles.bodyMd(
              color: Colors.white38,
            ),
            prefixIcon: const Icon(
              Icons.mail_outlined,
              size: 20,
              color: Colors.white,
            ),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
              vertical: 14,
              horizontal: 16,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContinueButton() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AppColors.magentaGloss,
          borderRadius: BorderRadius.circular(9999),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.3),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: MaterialButton(
          onPressed: _isLoading ? null : _onContinue,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(9999),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _isLoading ? 'Loading...' : 'Continue',
                style: AppTextStyles.headlineMd(color: Colors.white),
              ),
              if (!_isLoading) ...[
                const SizedBox(width: 8),
                const Icon(Icons.arrow_forward, color: Colors.white, size: 20),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomLinks() {
    return Column(
      children: [
        // Login with Phone
        GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const LoginPhoneOtpScreen(),
              ),
            );
          },
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.smartphone,
                size: 18,
                color: Colors.white,
              ),
              const SizedBox(width: 8),
              Text(
                'Login with Phone',
                style: AppTextStyles.labelMono(color: Colors.white).copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Sign Up link
        Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [Text("Don't have an account? ",
              style: AppTextStyles.bodyMd(color: Colors.white70),
            ),
            GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const SignUpScreen(),
                  ),
                );
              },
              child: Text(
                'Sign Up',
                style: AppTextStyles.bodyMd(color: Colors.white).copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        // Login as Chef link
        Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [Text("Are you a chef? ",
              style: AppTextStyles.bodyMd(color: Colors.white70),
            ),
            GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const ChefLoginScreen(),
                  ),
                );
              },
              child: Text(
                'Login as Chef',
                style: AppTextStyles.bodyMd(color: Colors.white).copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFooter() {
    return Opacity(
      opacity: 0.5,
      child: Text(
        'TRUSTED BY 50,000+ URBAN CHEFS',
        style: AppTextStyles.labelSm(color: AppColors.onSecondaryContainer).copyWith(
          letterSpacing: 2,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }

  Widget _buildPasswordLabel() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              'Password',
              style: AppTextStyles.labelMono(color: Colors.white70),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => ForgotPasswordScreen(
                      initialEmail: _emailController.text.trim(),
                    ),
                  ),
                );
              },
              child: Text(
                'Forgot Password?',
                style: AppTextStyles.labelSm(color: Colors.white).copyWith(
                  fontWeight: FontWeight.bold,
                ),
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPasswordInput() {
    return AnimatedScale(
      scale: _passwordFocusNode.hasFocus ? 1.01 : 1.0,
      duration: const Duration(milliseconds: 200),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _passwordFocusNode.hasFocus
                ? Colors.white
                : AppColors.outlineVariant.withValues(alpha: 0.5),
          ),
          boxShadow: _passwordFocusNode.hasFocus
              ? [
                  BoxShadow(
                    color: Colors.white.withValues(alpha: 0.15),
                    blurRadius: 8,
                  ),
                ]
              : null,
        ),
        child: TextField(
          controller: _passwordController,
          focusNode: _passwordFocusNode,
          obscureText: _obscurePassword,
          style: AppTextStyles.bodyMd(color: Colors.white),
          decoration: InputDecoration(
            hintText: '••••••••',
            hintStyle: AppTextStyles.bodyMd(
              color: Colors.white38,
            ),
            prefixIcon: const Icon(
              Icons.lock_outline,
              size: 20,
              color: Colors.white,
            ),
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                size: 20,
                color: Colors.white70,
              ),
              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
            ),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
              vertical: 14,
              horizontal: 16,
            ),
          ),
        ),
      ),
    );
  }
}




/// Custom painter for the Google "G" logo
class _GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    // Simplified Google G logo with 4 color arcs
    final paint = Paint()..style = PaintingStyle.fill;

    // Blue part
    paint.color = const Color(0xFF4285F4);
    final path1 = Path()
      ..moveTo(w * 0.94, h * 0.51)
      ..cubicTo(w * 0.94, h * 0.44, w * 0.93, h * 0.38, w * 0.92, h * 0.32)
      ..lineTo(w * 0.5, h * 0.32)
      ..lineTo(w * 0.5, h * 0.5)
      ..lineTo(w * 0.75, h * 0.5)
      ..cubicTo(w * 0.74, h * 0.56, w * 0.71, h * 0.61, w * 0.66, h * 0.64)
      ..lineTo(w * 0.81, h * 0.75)
      ..cubicTo(w * 0.9, h * 0.67, w * 0.94, h * 0.55, w * 0.94, h * 0.51);
    canvas.drawPath(path1, paint);

    // Green part
    paint.color = const Color(0xFF34A853);
    final path2 = Path()
      ..moveTo(w * 0.5, h * 0.96)
      ..cubicTo(w * 0.62, h * 0.96, w * 0.73, h * 0.92, w * 0.81, h * 0.85)
      ..lineTo(w * 0.66, h * 0.73)
      ..cubicTo(w * 0.62, h * 0.76, w * 0.56, h * 0.77, w * 0.5, h * 0.77)
      ..cubicTo(w * 0.38, h * 0.77, w * 0.28, h * 0.69, w * 0.24, h * 0.58)
      ..lineTo(w * 0.09, h * 0.7)
      ..cubicTo(w * 0.17, h * 0.85, w * 0.32, h * 0.96, w * 0.5, h * 0.96);
    canvas.drawPath(path2, paint);

    // Yellow part
    paint.color = const Color(0xFFFBBC05);
    final path3 = Path()
      ..moveTo(w * 0.24, h * 0.59)
      ..cubicTo(w * 0.23, h * 0.56, w * 0.22, h * 0.53, w * 0.22, h * 0.5)
      ..cubicTo(w * 0.22, h * 0.47, w * 0.23, h * 0.44, w * 0.24, h * 0.41)
      ..lineTo(w * 0.09, h * 0.29)
      ..cubicTo(w * 0.06, h * 0.36, w * 0.04, h * 0.43, w * 0.04, h * 0.5)
      ..cubicTo(w * 0.04, h * 0.57, w * 0.06, h * 0.64, w * 0.09, h * 0.71)
      ..lineTo(w * 0.24, h * 0.59);
    canvas.drawPath(path3, paint);

    // Red part
    paint.color = const Color(0xFFEA4335);
    final path4 = Path()
      ..moveTo(w * 0.5, h * 0.22)
      ..cubicTo(w * 0.57, h * 0.22, w * 0.63, h * 0.25, w * 0.68, h * 0.29)
      ..lineTo(w * 0.81, h * 0.16)
      ..cubicTo(w * 0.73, h * 0.09, w * 0.62, h * 0.04, w * 0.5, h * 0.04)
      ..cubicTo(w * 0.32, h * 0.04, w * 0.17, h * 0.14, w * 0.09, h * 0.29)
      ..lineTo(w * 0.24, h * 0.41)
      ..cubicTo(w * 0.28, h * 0.31, w * 0.38, h * 0.22, w * 0.5, h * 0.22);
    canvas.drawPath(path4, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
