import '../models/order_model.dart';
import '../models/promotion_model.dart';
import '../models/user_model.dart';

/// All data in Stage 1 is local. Stage 2 replaces this with Supabase.
class MockData {
  MockData._();

  static const user = UserModel(
    id: 'u-001',
    name: 'Thabo Mokoena',
    phone: '+27 82 555 0142',
    location: 'Cosmo City',
  );

  static const locations = <String>[
    'Cosmo City',
    'Johannesburg CBD',
    'Sandton',
    'Rosebank',
    'Pretoria',
  ];

  static const itemDescriptions = <String>[
    'Groceries',
    'Prescription',
    'Package',
    'Parcel',
  ];

  /// Set to `[]` to see the home screen with no promotions.
  static const promotions = <Promotion>[
    Promotion(
      id: 'weekly-special',
      title: 'Weekly Special',
      description: 'Get 20% off on your first grocery delivery today!',
      cta: 'Claim Now',
    ),
  ];

  static const budgetPresets = <int>[50, 80, 100, 150];
  static const budgetMin = 50;
  static const budgetMax = 150;

  static const recentOrders = <OrderModel>[
    OrderModel(
      id: 1001,
      category: 'Instant Courier',
      from: 'Cosmo City',
      to: 'Johannesburg CBD',
      status: OrderStatus.completed,
      budget: 80,
      rating: 4.8,
    ),
    OrderModel(
      id: 1002,
      category: 'Personal Convenience',
      from: 'Rosebank',
      to: 'Sandton',
      status: OrderStatus.completed,
      budget: 120,
      rating: 5.0,
    ),
    OrderModel(
      id: 1003,
      category: 'Instant Courier',
      from: 'Sandton',
      to: 'Cosmo City',
      status: OrderStatus.inProgress,
      budget: 65,
    ),
    OrderModel(
      id: 1004,
      category: 'Personal Convenience',
      from: 'Pretoria',
      to: 'Johannesburg CBD',
      status: OrderStatus.cancelled,
      budget: 150,
    ),
    OrderModel(
      id: 1005,
      category: 'Instant Courier',
      from: 'Johannesburg CBD',
      to: 'Rosebank',
      status: OrderStatus.completed,
      budget: 50,
      rating: 4.5,
    ),
  ];
}
