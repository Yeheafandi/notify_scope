import 'package:flutter/services.dart' show appFlavor;
import 'package:flutter/widgets.dart';

import 'food.dart';
import 'pills.dart';
import 'shop.dart';
import 'wallet.dart';

/// Four demo apps in one code base. Run one with, for example:
/// `flutter run --flavor food`
void main() => runApp(switch (appFlavor) {
  'pills' => const PillsApp(),
  'shop' => const ShopApp(),
  'wallet' => const WalletApp(),
  _ => const FoodApp(),
});
