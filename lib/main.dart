import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'theme/app_theme.dart';
import 'screens/auth/login_screen.dart';
import 'screens/home/home_screen.dart';
import 'screens/search/search_screen.dart';
import 'theme/app_colors.dart';
import 'screens/orders/order_history_screen.dart';
import 'screens/favorites/favorites_screen.dart';
import 'screens/profile/user_profile_screen.dart';
import 'services/api_service.dart';
import 'services/app_state_service.dart';
import 'screens/chef_dashboard/chef_main_navigation.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'screens/checkout/payment_success_screen.dart';

void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await AppStateService.init();
    
    GoogleFonts.config.allowRuntimeFetching = true;
    
    if (!kIsWeb) {
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
        ),
      );
    }

    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      debugPrint('FlutterError: ${details.exceptionAsString()}\n${details.stack}');
    };

    ErrorWidget.builder = (FlutterErrorDetails details) {
      if (kReleaseMode) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            backgroundColor: const Color(0xFF0F131C),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.restaurant_menu, color: Color(0xFFE42278), size: 64),
                    const SizedBox(height: 16),
                    const Text(
                      'Oops! Something went wrong',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'We encountered a small hiccup. Please restart or tap below to continue.',
                      style: TextStyle(color: Colors.white70, fontSize: 14),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: () {
                        runApp(const GoChefApp());
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE42278),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Reload GoChef', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      return Material(
        color: const Color(0xFF1E1E2C),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Text(
              'App Error:\n${details.exceptionAsString()}\n\n${details.stack?.toString() ?? ''}',
              style: const TextStyle(color: Colors.redAccent, fontSize: 12),
            ),
          ),
        ),
      );
    };

    runApp(const GoChefApp());
  }, (error, stack) {
    debugPrint('Uncaught error in zone: $error\n$stack');
  });
}

class GoChefApp extends StatelessWidget {
  const GoChefApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppStateService.themeModeNotifier,
      builder: (context, themeMode, _) {
        return ValueListenableBuilder<String>(
          valueListenable: AppStateService.languageNotifier,
          builder: (context, currentLanguage, _) {
            return MaterialApp(
              debugShowCheckedModeBanner: false,
              title: 'GoChef Premium',
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: themeMode,
              onGenerateRoute: (settings) {
                final baseQuery = Uri.base.queryParameters;
                final hasPaymentParams = baseQuery.containsKey('payment_intent') || 
                                         baseQuery.containsKey('order_id') || 
                                         baseQuery.containsKey('session_id') ||
                                         baseQuery.containsKey('payment_intent_client_secret');

                if (settings.name != null) {
                  final uri = Uri.parse(settings.name!);
                  if (uri.path.contains('payment_success') || (hasPaymentParams && (uri.path == '/' || uri.path.isEmpty))) {
                    final sessionId = uri.queryParameters['session_id'] ?? baseQuery['session_id'];
                    final paymentIntentId = uri.queryParameters['payment_intent'] ?? 
                                            uri.queryParameters['payment_intent_id'] ?? 
                                            baseQuery['payment_intent'] ?? 
                                            baseQuery['payment_intent_id'];
                    final orderId = uri.queryParameters['order_id'] ?? baseQuery['order_id'];
                    if (sessionId != null || paymentIntentId != null || orderId != null) {
                      return MaterialPageRoute(
                        builder: (context) => PaymentSuccessScreen(
                          sessionId: sessionId,
                          paymentIntentId: paymentIntentId,
                          orderId: orderId,
                        ),
                      );
                    }
                  }
                }
                // Fallback to home/default behavior to avoid crashing on unknown routes
                return MaterialPageRoute(builder: (context) => const AuthCheckScreen());
              },
              home: const AuthCheckScreen(),
            );
          },
        );
      },
    );
  }
}

// ==========================================
// AUTH CHECK SCREEN
// ==========================================

class AuthCheckScreen extends StatefulWidget {
  const AuthCheckScreen({super.key});

  @override
  State<AuthCheckScreen> createState() => _AuthCheckScreenState();
}

class _AuthCheckScreenState extends State<AuthCheckScreen> {
  bool _isLoading = true;
  bool _isLoggedIn = false;
  String _userRole = 'user';

  @override
  void initState() {
    super.initState();
    _checkAuth();
    // Absolute fallback: if still loading after 5 seconds, force to login
    Future.delayed(const Duration(seconds: 5), () {
      if (mounted && _isLoading) {
        setState(() {
          _isLoading = false;
          _isLoggedIn = false;
        });
      }
    });
  }

  Future<void> _checkAuth() async {
    try {
      final userId = await ApiService.getUserId().timeout(
        const Duration(seconds: 3),
        onTimeout: () => null,
      );
      
      String role = 'user';
      if (userId != null && userId.isNotEmpty) {
        try {
          final profile = await ApiService.getProfile().timeout(const Duration(seconds: 3));
          final localRole = await ApiService.getUserRole();
          
          if (localRole != null && localRole.isNotEmpty) {
            role = localRole;
          } else {
            role = (profile.role == 'chef') ? 'chef' : 'user';
          }
          await ApiService.saveUserId(profile.id, role: role, kitchenId: profile.kitchenId);
        } catch (_) {
          final localRole = await ApiService.getUserRole();
          role = localRole ?? 'user';
        }
      }
      
      if (!mounted) return;
      setState(() {
        _isLoggedIn = userId != null && userId.isNotEmpty;
        _userRole = role;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoggedIn = false;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Check if URL has Stripe payment return parameters
    final baseQuery = Uri.base.queryParameters;
    final hasPaymentParams = baseQuery.containsKey('payment_intent') || 
                             baseQuery.containsKey('order_id') || 
                             baseQuery.containsKey('session_id') ||
                             baseQuery.containsKey('payment_intent_client_secret');

    if (hasPaymentParams) {
      final sessionId = baseQuery['session_id'];
      final paymentIntentId = baseQuery['payment_intent'] ?? 
                              baseQuery['payment_intent_id'];
      final orderId = baseQuery['order_id'];
      if (sessionId != null || paymentIntentId != null || orderId != null) {
        return PaymentSuccessScreen(
          sessionId: sessionId,
          paymentIntentId: paymentIntentId,
          orderId: orderId,
        );
      }
    }

    if (_isLoading) {
      return const Scaffold(
        backgroundColor: AppColors.midnight,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }
    if (_isLoggedIn) {
      if (_userRole == 'admin') {
        return const AdminDashboardScreen();
      }
      if (_userRole == 'chef') {
        return const ChefMainNavigation();
      }
      return const MainNavigation();
    }
    return const LoginScreen();
  }
}

// ==========================================
// MAIN NAVIGATION (BOTTOM TABS)
// ==========================================

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _currentIndex = 0;

  final List<Widget> _screens = [
    const HomeScreen(),
    const SearchScreen(),
    const OrderHistoryScreen(),
    const FavoritesScreen(),
    const UserProfileScreen(),
  ];

  @override
  void initState() {
    super.initState();
    ApiService.getProfile().then((_) {}, onError: (_) {});
  }

  Widget _buildProfileNavIcon({
    required String? avatarUrl,
    required bool isActive,
    required Color fallbackColor,
  }) {
    final trimmed = avatarUrl?.trim() ?? '';
    if (trimmed.isEmpty) {
      return Icon(isActive ? Icons.person : Icons.person_outline, color: fallbackColor);
    }
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isActive ? AppColors.primary : fallbackColor.withValues(alpha: 0.45),
          width: isActive ? 2.0 : 1.2,
        ),
      ),
      child: ClipOval(
        child: Image.network(
          trimmed,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Icon(
            isActive ? Icons.person : Icons.person_outline,
            color: fallbackColor,
            size: 18,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final navBg = isDark ? AppColors.surface.withValues(alpha: 0.95) : Colors.white;
    final navBorder = isDark ? AppColors.outlineVariant.withValues(alpha: 0.2) : const Color(0xFFE2E5EA);
    final selectedColor = isDark ? Colors.white : AppColors.primary;
    final unselectedColor = isDark ? Colors.white70 : const Color(0xFF8E8E93);

    return Scaffold(
      backgroundColor: isDark ? AppColors.midnight : const Color(0xFFF7F8FA),
      body: _screens[_currentIndex],
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: navBg,
          border: Border(
            top: BorderSide(
              color: navBorder,
              width: 1,
            ),
          ),
        ),
        child: Theme(
          data: ThemeData(
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
          ),
          child: BottomNavigationBar(
            backgroundColor: navBg,
            selectedItemColor: selectedColor,
            unselectedItemColor: unselectedColor,
            selectedLabelStyle: TextStyle(color: selectedColor, fontWeight: FontWeight.bold, fontSize: 12),
            unselectedLabelStyle: TextStyle(color: unselectedColor, fontSize: 12),
            currentIndex: _currentIndex,
            onTap: (index) => setState(() => _currentIndex = index),
            type: BottomNavigationBarType.fixed,
            elevation: 0,
            items: [
              BottomNavigationBarItem(
                icon: Image.asset(
                  'assets/images/home_nav.png',
                  width: 24,
                  height: 24,
                  fit: BoxFit.contain,
                  color: unselectedColor,
                ),
                activeIcon: Image.asset(
                  'assets/images/home_nav.png',
                  width: 24,
                  height: 24,
                  fit: BoxFit.contain,
                  color: selectedColor,
                ),
                label: AppStateService.tr('home'),
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.local_offer_outlined, color: unselectedColor),
                activeIcon: Icon(Icons.local_offer, color: selectedColor),
                label: AppStateService.tr('promo'),
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.receipt_long_outlined, color: unselectedColor),
                activeIcon: Icon(Icons.receipt_long, color: selectedColor),
                label: AppStateService.tr('orders'),
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.favorite_outline, color: unselectedColor),
                activeIcon: Icon(Icons.favorite, color: selectedColor),
                label: AppStateService.tr('favorites'),
              ),
              BottomNavigationBarItem(
                icon: ValueListenableBuilder<String?>(
                  valueListenable: ApiService.profileAvatarNotifier,
                  builder: (_, avatarUrl, __) => _buildProfileNavIcon(
                    avatarUrl: avatarUrl,
                    isActive: false,
                    fallbackColor: unselectedColor,
                  ),
                ),
                activeIcon: ValueListenableBuilder<String?>(
                  valueListenable: ApiService.profileAvatarNotifier,
                  builder: (_, avatarUrl, __) => _buildProfileNavIcon(
                    avatarUrl: avatarUrl,
                    isActive: true,
                    fallbackColor: selectedColor,
                  ),
                ),
                label: AppStateService.tr('profile'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
