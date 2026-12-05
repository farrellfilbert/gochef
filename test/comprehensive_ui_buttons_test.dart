import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_chef_app/models/kitchen_model.dart';
import 'package:go_chef_app/utils/kitchen_compliance.dart';
import 'package:go_chef_app/screens/auth/chef_register_screen.dart';
import 'package:go_chef_app/screens/auth/chef_login_screen.dart';
import 'package:go_chef_app/screens/auth/login_screen.dart';
import 'package:go_chef_app/screens/profile/become_chef_screen.dart';
import 'package:go_chef_app/screens/auth/sign_up_screen.dart';
import 'package:go_chef_app/screens/checkout/order_complete_screen.dart';
import 'package:go_chef_app/screens/profile/about_screen.dart';
import 'package:go_chef_app/screens/profile/contact_support_screen.dart';
import 'package:go_chef_app/screens/profile/help_center_screen.dart';
import 'package:go_chef_app/screens/search/search_results_screen.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  void setMobileViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  group('Comprehensive Interactive UI, Buttons & Optics Tests', () {
    testWidgets('ChefRegisterScreen: Baker chip selection, Social Media validation, and password toggle', (WidgetTester tester) async {
      setMobileViewport(tester);
      await tester.pumpWidget(const MaterialApp(home: ChefRegisterScreen()));
      await tester.pumpAndSettle();

      // Verify all Provider Category chips including Baker exist
      expect(find.text('Certified Chef'), findsOneWidget);
      expect(find.text('Vetted Cook'), findsOneWidget);
      expect(find.text('Caterer'), findsOneWidget);
      expect(find.text('Baker'), findsOneWidget);

      // Scroll down to Baker chip & tap it
      await tester.ensureVisible(find.text('Baker'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Baker'));
      await tester.pumpAndSettle();

      // Baker helper banner should appear
      expect(find.textContaining('cakes, cookies, muffins & pastries'), findsWidgets);

      // Fill required basic fields but leave Social Media blank
      await tester.enterText(find.byType(TextField).at(0), 'Chef Baker Test');
      await tester.enterText(find.byType(TextField).at(1), 'baker@test.com');
      await tester.enterText(find.byType(TextField).at(2), '+13105551234');
      await tester.enterText(find.byType(TextField).at(3), 'Sweet Muffin Studio');
      await tester.enterText(find.byType(TextField).at(4), 'Fresh artisan pastries daily');
      // Password is the last TextField (index 9 after 4 social fields)
      await tester.enterText(find.byType(TextField).at(9), 'Secret123!');

      // Toggle password visibility icon button
      final visOff = find.byIcon(Icons.visibility_off_outlined);
      await tester.ensureVisible(visOff);
      await tester.pumpAndSettle();
      await tester.tap(visOff);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);

      // Tap Register as Chef -> Must prompt for Social Media verification!
      final registerBtn = find.text('Register as Chef');
      await tester.ensureVisible(registerBtn);
      await tester.pumpAndSettle();
      await tester.tap(registerBtn);
      await tester.pumpAndSettle();

      expect(
        find.text('Please provide at least one social media profile for chef/identity verification'),
        findsOneWidget,
      );

      // Dismiss current snackbar & fill Instagram social field
      ScaffoldMessenger.of(tester.element(registerBtn)).clearSnackBars();
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(5), '@sweetmuffinstudio');
      await tester.ensureVisible(registerBtn);
      await tester.pumpAndSettle();
      await tester.tap(registerBtn);
      await tester.pumpAndSettle();

      // Now social validation passes and advances to photo check!
      expect(
        find.text('Please upload both a kitchen photo and a personal photo'),
        findsOneWidget,
      );
    });

    testWidgets('BecomeChefScreen: Baker chip, Add/Delete Certificate modal, and Social Media validation', (WidgetTester tester) async {
      setMobileViewport(tester);
      await tester.pumpWidget(const MaterialApp(home: BecomeChefScreen(userId: '1')));
      await tester.pumpAndSettle();

      expect(find.text('Open Your Kitchen'), findsOneWidget);
      expect(find.text('Baker'), findsOneWidget);

      // Select Baker category
      await tester.ensureVisible(find.text('Baker'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Baker'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Baker category is dedicated to cakes, cookies, muffins, and pastries.'), findsOneWidget);

      // Tap Add Document button -> opens modal -> add certificate -> delete certificate
      final addDocBtn = find.text('Add Document');
      await tester.ensureVisible(addDocBtn);
      await tester.pumpAndSettle();
      await tester.tap(addDocBtn);
      await tester.pumpAndSettle();

      expect(find.text('Add Certificate / Accreditation'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Certificate / License Title'), 'Cottage Bakery Permit #88');
      await tester.tap(find.text('Add Certificate'));
      await tester.pumpAndSettle();

      expect(find.text('Cottage Bakery Permit #88'), findsOneWidget);

      // Delete added certificate
      final delIcon = find.byIcon(Icons.delete_outline);
      await tester.ensureVisible(delIcon);
      await tester.pumpAndSettle();
      await tester.tap(delIcon);
      await tester.pumpAndSettle();
      expect(find.text('Cottage Bakery Permit #88'), findsNothing);

      // Fill Kitchen Name & Description, leave Social Media empty -> scroll & tap Open Kitchen
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 600));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), 'LA Pastry Lab');
      await tester.enterText(find.byType(TextFormField).at(1), 'Artisan cookies and muffins');

      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -900));
      await tester.pumpAndSettle();
      final openKitchenBtn = find.text('Open Kitchen');
      await tester.ensureVisible(openKitchenBtn);
      await tester.pumpAndSettle();
      await tester.tap(openKitchenBtn);
      await tester.pumpAndSettle();

      expect(
        find.text('Please provide at least one social media profile for chef/identity verification'),
        findsOneWidget,
      );
    });

    testWidgets('Sunset Logo Optics render cleanly without errors or layout overflow across screens', (WidgetTester tester) async {
      setMobileViewport(tester);

      // 1. SignUpScreen
      await tester.pumpWidget(const MaterialApp(home: SignUpScreen()));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);

      // 2. OrderCompleteScreen
      await tester.pumpWidget(const MaterialApp(
        home: OrderCompleteScreen(
          orderId: 'ORD-2026-9999',
          kitchenId: '28',
          kitchenName: 'Coronita',
          totalAmount: 29.50,
          itemsCount: 2,
          kitchenAvatar: '',
        ),
      ));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Payment Successful!'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 3. AboutScreen
      await tester.pumpWidget(const MaterialApp(home: AboutScreen()));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('About GoChef'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 4. ContactSupportScreen
      await tester.pumpWidget(const MaterialApp(home: ContactSupportScreen()));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Contact Support'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 5. HelpCenterScreen
      await tester.pumpWidget(const MaterialApp(home: HelpCenterScreen()));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Help Center: Support & FAQs'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 6. LoginScreen & ChefLoginScreen
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('The Grub Next Door'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const MaterialApp(home: ChefLoginScreen()));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Chef Portal'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SearchResultsScreen: Provider filter modal opens, displays Baker last, and selects Baker', (WidgetTester tester) async {
      setMobileViewport(tester);
      await tester.pumpWidget(const MaterialApp(home: SearchResultsScreen(initialQuery: '')));
      await tester.pump(const Duration(milliseconds: 500));

      // Scroll filter row horizontally to reveal Provider chip & tap it
      final providerChip = find.text('Provider');
      await tester.ensureVisible(providerChip);
      await tester.pumpAndSettle();
      await tester.tap(providerChip);
      await tester.pumpAndSettle();

      expect(find.text('Filter by Provider Type'), findsOneWidget);
      final choiceChips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)).toList();
      final lastLabel = (choiceChips.last.label as Text).data;
      // Confirm Baker is LAST in the sort/filter as requested!
      expect(lastLabel, equals('Baker'));

      await tester.tap(find.text('Baker'));
      await tester.pumpAndSettle();

      // Confirm filter chip label updated to 'Baker'
      expect(find.text('Baker'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('KitchenComplianceHelper marks Social Media Verification green when social handle provided', () {
      final withoutSocial = KitchenModel(id: 1, name: 'Test Kitchen');
      final itemsBefore = KitchenComplianceHelper.getComplianceItems(withoutSocial);
      final socialBefore = itemsBefore.firstWhere((i) => i.id == 'social_media');
      expect(socialBefore.isSubmitted, isFalse);

      final withSocial = withoutSocial.copyWith(socialInstagram: '@chef_bakery');
      final itemsAfter = KitchenComplianceHelper.getComplianceItems(withSocial);
      final socialAfter = itemsAfter.firstWhere((i) => i.id == 'social_media');
      expect(socialAfter.isSubmitted, isTrue);
      expect(socialAfter.statusText, contains('IG: @chef_bakery'));
    });
  });
}
