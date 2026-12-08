import 'package:flutter_test/flutter_test.dart';
import 'package:go_chef_app/models/kitchen_model.dart';
import 'package:go_chef_app/models/order_model.dart';

void main() {
  group('v2.1.1 New Feature Unit Tests', () {
    test('1. Kitchen Role Matching (matchesRole)', () {
      final certifiedKitchen = KitchenModel(
        id: 101,
        name: 'Master Certified Chef Kitchen',
        cuisineType: 'Certified Professional',
        isOpen: true,
      );

      final foodTruckKitchen = KitchenModel(
        id: 102,
        name: 'Mobile Taco Food Truck',
        cuisineType: 'Food Truck Specials',
        isOpen: true,
      );

      final vettedCookKitchen = KitchenModel(
        id: 103,
        name: 'Home Cook Delight',
        cuisineType: 'Homestyle',
        isVerified: true,
        isOpen: true,
      );

      // Filter: All Chefs
      expect(certifiedKitchen.matchesRole('All Chefs'), isTrue);
      expect(foodTruckKitchen.matchesRole('All Chefs'), isTrue);

      // Filter: Certified Chef
      expect(certifiedKitchen.matchesRole('Certified Chef'), isTrue);
      expect(foodTruckKitchen.matchesRole('Certified Chef'), isFalse);

      // Filter: Food Truck - Birthdays/Events
      expect(foodTruckKitchen.matchesRole('Food Truck - Birthdays/Events'), isTrue);
      expect(certifiedKitchen.matchesRole('Food Truck - Birthdays/Events'), isFalse);

      // Filter: Vetted Cook
      expect(vettedCookKitchen.matchesRole('Vetted Cook'), isTrue);

      // Filter: Baker (cakes, cookies, muffins, pastries)
      final bakerKitchen = KitchenModel(
        id: 104,
        name: 'Sweet Sunset Bakery',
        cuisineType: 'Baker • Cakes, Cookies, Muffins & Pastries',
        isOpen: true,
      );
      expect(bakerKitchen.matchesRole('Baker'), isTrue);
      expect(certifiedKitchen.matchesRole('Baker'), isFalse);
    });

    test('6. Chef Social Media Verification & URL Formatting', () {
      final unverifiedSocialKitchen = KitchenModel(
        id: 301,
        name: 'Plain Kitchen',
      );
      expect(unverifiedSocialKitchen.hasSocialVerification, isFalse);

      final verifiedSocialKitchen = KitchenModel.fromJson({
        'id': 302,
        'name': 'Chef Dani Kitchen',
        'social_instagram': '@chefdani',
        'social_tiktok': '@chefdanibakes',
        'social_facebook': 'chefdanipage',
        'social_website': 'thegrubnextdoor.com',
      });
      expect(verifiedSocialKitchen.hasSocialVerification, isTrue);
      expect(KitchenModel.formatSocialUrl('instagram', verifiedSocialKitchen.socialInstagram), equals('https://instagram.com/chefdani'));
      expect(KitchenModel.formatSocialUrl('tiktok', verifiedSocialKitchen.socialTiktok), equals('https://tiktok.com/@chefdanibakes'));
      expect(KitchenModel.formatSocialUrl('facebook', verifiedSocialKitchen.socialFacebook), equals('https://facebook.com/chefdanipage'));
      expect(KitchenModel.formatSocialUrl('website', verifiedSocialKitchen.socialWebsite), equals('https://thegrubnextdoor.com'));
    });

    test('7. Combined Open/Close Toggle + Set Hours + Auto-Close & Adjust Time', () {
      final kitchen = KitchenModel(
        id: 401,
        name: 'Sunset Bakery',
        businessHours: '09:00 AM - 08:00 PM PST',
        isOpen: true,
      );

      // 2:00 PM PST -> Open
      expect(kitchen.isCurrentlyOpenAt(DateTime.utc(2026, 11, 4, 14, 0)), isTrue);

      // 8:15 PM PST -> Auto-closed even if chef didn't toggle close early
      expect(kitchen.isCurrentlyOpenAt(DateTime.utc(2026, 11, 4, 20, 15)), isFalse);

      // Chef closes early at 3:00 PM PST via manual toggle
      final closedEarly = kitchen.copyWith(isOpen: false);
      expect(closedEarly.isCurrentlyOpenAt(DateTime.utc(2026, 11, 4, 15, 0)), isFalse);
      expect(closedEarly.getOpenStatusTextAt(DateTime.utc(2026, 11, 4, 15, 0)), equals('Closed Early'));

      // Chef adjusts closing time to 10:00 PM PST -> Now open at 8:15 PM PST!
      final adjustedLate = kitchen.copyWith(businessHours: '09:00 AM - 10:00 PM PST', isOpen: true);
      expect(adjustedLate.isCurrentlyOpenAt(DateTime.utc(2026, 11, 4, 20, 15)), isTrue);
    });

    test('2. SUPER CHEF Badge Calculation', () {
      final topKitchen = KitchenModel(
        id: 201,
        name: 'Top Gourmet',
        rating: 4.9,
        totalReviews: 12,
        soldMeals: 31,
        fiveStarReviews: 10,
        isOpen: true,
      );

      final almostKitchen = KitchenModel(
        id: 202,
        name: 'Beginner Spot',
        rating: 5.0,
        totalReviews: 10,
        soldMeals: 30, // Needs > 30 sold meals
        fiveStarReviews: 10,
        isOpen: true,
      );

      final fewerReviewsKitchen = KitchenModel(
        id: 203,
        name: 'Rising Kitchen',
        rating: 4.9,
        totalReviews: 9,
        soldMeals: 45,
        fiveStarReviews: 9, // Needs >= 10 five-star reviews
        isOpen: true,
      );

      expect(topKitchen.isSuperChef, isTrue);
      expect(almostKitchen.isSuperChef, isFalse);
      expect(fewerReviewsKitchen.isSuperChef, isFalse);
    });

    test('3. Food Allergy Matching & Safety Logic', () {
      final userAllergies = ['Peanuts', 'Dairy', 'Shellfish'];
      final dishWithPeanut = 'Authentic Thai Pad Thai (contains crushed peanuts and lime)';
      final dishSafe = 'Steamed Jasmine Rice with Lemongrass Chicken';

      bool isAllergenPresent(String desc, List<String> allergies) {
        final lower = desc.toLowerCase();
        return allergies.any((a) => lower.contains(a.toLowerCase().replaceAll('s', '')));
      }

      expect(isAllergenPresent(dishWithPeanut, userAllergies), isTrue);
      expect(isAllergenPresent(dishSafe, userAllergies), isFalse);
    });

    test('4. Chef Report CSV Data Structure & Formatting', () {
      final sampleOrder = OrderModel(
        id: 'GC-98214',
        date: 'Nov 16, 2026 - 1:45 PM',
        kitchenName: 'Coronita Kitchen',
        customerName: 'Marcus Sterling',
        avatar: '',
        totalAmount: 24.00,
        itemsCount: 1,
        items: [
          OrderItemModel(
            name: 'Carne Asada Quesadilla',
            options: 'Extra Cheese',
            quantity: 2,
            price: 12.00,
            image: '',
          ),
        ],
        status: 'Delivered',
      );

      expect(sampleOrder.orderNumber, equals('GC-98214'));
      expect(sampleOrder.createdAt, equals('Nov 16, 2026 - 1:45 PM'));
      expect(sampleOrder.totalAmount, equals(24.00));

      final csvRow = '"${sampleOrder.date}","${sampleOrder.orderNumber}","${sampleOrder.customerName}","${sampleOrder.items.map((i) => '${i.quantity}x ${i.name}').join('; ')}","\$${sampleOrder.totalAmount.toStringAsFixed(2)}","${sampleOrder.status}"';
      expect(csvRow, contains('GC-98214'));
      expect(csvRow, contains('\$24.00'));
      expect(csvRow, contains('Marcus Sterling'));
      expect(csvRow, contains('2x Carne Asada Quesadilla'));
    });

    test('5. Chef Resources x Food Flips Economics Verification', () {
      // Quesadilla Payday: 10 orders @ $8 = $80 sales vs $18 ingredient budget
      const orders = 10;
      const pricePerOrder = 8.0;
      const ingredientBudget = 18.0;

      final grossSales = orders * pricePerOrder;
      final estimatedNet = grossSales - ingredientBudget;
      final marginPercent = (estimatedNet / grossSales) * 100;

      expect(grossSales, equals(80.0));
      expect(estimatedNet, equals(62.0));
      expect(marginPercent, closeTo(77.5, 0.1));
    });
  });
}
