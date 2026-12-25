import 'dart:async';

import 'package:flutter/material.dart';
import 'package:notify_scope/notify_scope.dart';

import 'common.dart';

/// Food delivery. Shows: picture and buttons, one notification that follows the
/// order (same id), taps that open the right page, cancelling.
class FoodApp extends StatelessWidget {
  const FoodApp({super.key});

  @override
  Widget build(BuildContext context) => DemoApp(
    seed: const Color(0xFFE4572E),
    channels: () => [
      NotifyChannel(
        'orders',
        name: tr('Order updates', 'حالة الطلبات'),
        description: tr('From the kitchen to your door', 'من المطبخ إلى بابك'),
      ),
      NotifyChannel(
        'offers',
        name: tr('Offers', 'العروض'),
        importance: NotifyImportance.low,
      ),
    ],
    routes: {
      'order': (tap) {
        // After a tap that started the app, the order comes from the data.
        order.value ??= Order(
          restaurants[int.tryParse('${tap.data['restaurant']}') ?? 0],
          total: num.tryParse('${tap.data['total']}') ?? 0,
          step: int.tryParse('${tap.data['step']}') ?? 1,
        );
        navigator.currentState?.popUntil((route) => route.isFirst);
        openPage(TrackingPage(showHelp: tap.actionId == 'help'));
      },
    },
    onAction: onFoodAction,
    home: const _Home(),
  );
}

class Dish {
  const Dish(this.en, this.ar, this.price, this.photo);
  final String en, ar, photo;
  final num price;
}

class Restaurant {
  const Restaurant(
    this.en,
    this.ar,
    this.kindEn,
    this.kindAr,
    this.photo,
    this.rating,
    this.minutes,
    this.fee,
    this.menu,
  );
  final String en, ar, kindEn, kindAr, photo, minutes;
  final double rating;
  final num fee;
  final List<Dish> menu;
  String get name => tr(en, ar);
}

const restaurants = [
  Restaurant(
    'Forno 12',
    'فورنو 12',
    'Pizza · Italian',
    'بيتزا · إيطالي',
    'pizza.jpg',
    4.8,
    '25-35',
    9,
    [
      Dish('Pan pizza, chicken', 'بيتزا بان بالدجاج', 46, 'pizza.jpg'),
      Dish('Garden pizza', 'بيتزا الخضار', 39, 'pizza2.jpg'),
      Dish('Long pizza, pepperoni', 'بيتزا طويلة بيبروني', 52, 'pizza3.jpg'),
      Dish('Berry cheesecake', 'تشيز كيك بالتوت', 24, 'cake.jpg'),
    ],
  ),
  Restaurant(
    'Umi Sushi',
    'أومي سوشي',
    'Sushi · Japanese',
    'سوشي · ياباني',
    'sushi.jpg',
    4.7,
    '30-40',
    12,
    [
      Dish('Nigiri selection', 'تشكيلة نيغيري', 78, 'sushi.jpg'),
      Dish('Crunchy rolls', 'رولات مقرمشة', 44, 'sushi2.jpg'),
    ],
  ),
  Restaurant(
    'Sugar Corner',
    'ركن السكر',
    'Desserts · Coffee',
    'حلويات · قهوة',
    'cake.jpg',
    4.9,
    '15-25',
    0,
    [
      Dish('Berry cheesecake', 'تشيز كيك بالتوت', 24, 'cake.jpg'),
      Dish('Baked cheesecake', 'تشيز كيك مخبوز', 22, 'cake2.jpg'),
    ],
  ),
];

class Order {
  const Order(this.restaurant, {required this.total, this.step = 0});
  final Restaurant restaurant;
  final num total;

  /// 0 accepted, 1 cooking, 2 on the way, 3 delivered.
  final int step;
}

final ValueNotifier<Order?> order = ValueNotifier<Order?>(null);
Timer? _progress;
const int _orderNotice = 100;
const int _courierNotice = 101;

List<String> get _steps => [
  tr('Order accepted', 'تم قبول الطلب'),
  tr('Being prepared', 'قيد التحضير'),
  tr('On the way to you', 'في الطريق إليك'),
  tr('Delivered', 'تم التوصيل'),
];

List<String> get _eta => [
  tr('Arrives in 28 min', 'يصل خلال 28 دقيقة'),
  tr('Arrives in 22 min', 'يصل خلال 22 دقيقة'),
  tr('Arrives in 9 min', 'يصل خلال 9 دقائق'),
  tr('Enjoy your meal!', 'بالهناء والشفاء!'),
];

void _placeOrder(NotifyScopeController notify, Restaurant from, num total) {
  order.value = Order(from, total: total);
  _announce(notify);
  _progress?.cancel();
  _progress = Timer.periodic(const Duration(seconds: 9), (timer) {
    final now = order.value;
    if (now == null || now.step == 3) return timer.cancel();
    order.value = Order(now.restaurant, total: now.total, step: now.step + 1);
    _announce(notify);
    if (order.value!.step == 2) _courierAsks(notify);
  });
}

/// The courier asks something; the answer is typed in the notification.
void _courierAsks(NotifyScopeController notify) => notify.show(
  'orders',
  id: _courierNotice,
  title: tr('Khaled, your courier', 'خالد، مندوب التوصيل'),
  body: tr('I am at the building. Which floor?', 'وصلت إلى المبنى. أي طابق؟'),
  data: {'ar': '${arabic.value}'},
  actions: [
    NotifyAction.reply(
      'reply',
      tr('Reply', 'رد'),
      hint: tr('Message', 'رسالة'),
    ),
  ],
);

/// Runs without the app when it is closed.
@pragma('vm:entry-point')
Future<void> onFoodAction(NotifyTap tap, NotifySender notify) async {
  final text = tap.reply;
  if (text == null) return;
  final ar = tap.data['ar'] == 'true';
  await notify.show(
    'orders',
    id: tap.notificationId,
    title: ar ? 'أُرسلت إلى خالد' : 'Sent to Khaled',
    body: text,
  );
}

/// The same id every time: the notification is updated, not repeated.
void _announce(NotifyScopeController notify) {
  final Order(:restaurant, :step, :total) = order.value!;
  notify.show(
    'orders',
    id: _orderNotice,
    title: step == 3 ? _steps[3] : '${_steps[step]} · ${_eta[step]}',
    body: switch (step) {
      2 => tr(
        'Khaled is bringing your order from ${restaurant.en}',
        'خالد يحضر طلبك من ${restaurant.ar}',
      ),
      3 => tr(
        'How was ${restaurant.en}? Tap to rate your order',
        'كيف كان طلبك من ${restaurant.ar}؟ اضغط للتقييم',
      ),
      _ => tr(
        '${restaurant.en} received your order #2481',
        'استلم ${restaurant.ar} طلبك رقم 2481',
      ),
    },
    image: NotifyImage.asset('assets/${restaurant.photo}'),
    data: {
      'route': 'order',
      'restaurant': '${restaurants.indexOf(restaurant)}',
      'total': '$total',
      'step': '$step',
    },
    actions: [
      if (step < 3) ...[
        NotifyAction('track', tr('Track order', 'تتبّع الطلب'), dismiss: false),
        NotifyAction('help', tr('Get help', 'مساعدة'), dismiss: false),
      ] else
        NotifyAction('rate', tr('Rate order', 'قيّم الطلب')),
    ],
  );
}

class _Home extends StatefulWidget {
  const _Home();

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  int _kind = 0;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    final kinds = [
      (Icons.local_fire_department, tr('Popular', 'الأشهر')),
      (Icons.local_pizza, tr('Pizza', 'بيتزا')),
      (Icons.set_meal, tr('Sushi', 'سوشي')),
      (Icons.cake, tr('Desserts', 'حلويات')),
    ];
    final shown = _kind == 0 ? restaurants : [restaurants[_kind - 1]];
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        title: Row(
          children: [
            Icon(Icons.location_on, color: color),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Deliver to', 'التوصيل إلى'),
                  style: const TextStyle(
                    fontSize: 12,
                    color: faint,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                Text(
                  tr('Home · Olive Street 14', 'المنزل · شارع الزيتون 14'),
                  style: const TextStyle(fontSize: 16),
                ),
              ],
            ),
          ],
        ),
        actions: const [LanguageButton()],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                const Icon(Icons.search, color: faint),
                const SizedBox(width: 10),
                Text(
                  tr('Restaurants and dishes', 'مطاعم وأطباق'),
                  style: const TextStyle(color: faint, fontSize: 15),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 42,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: kinds.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) => ChoiceChip(
                showCheckmark: false,
                avatar: Icon(
                  kinds[i].$1,
                  size: 18,
                  color: i == _kind ? Colors.white : color,
                ),
                label: Text(kinds[i].$2),
                labelStyle: TextStyle(
                  color: i == _kind ? Colors.white : ink,
                  fontWeight: FontWeight.w600,
                ),
                selected: i == _kind,
                selectedColor: color,
                backgroundColor: Colors.white,
                side: BorderSide.none,
                onSelected: (_) => setState(() => _kind = i),
              ),
            ),
          ),
          ValueListenableBuilder(
            valueListenable: order,
            builder: (context, order, _) => order == null
                ? const SizedBox(height: 6)
                : Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: _OrderBanner(order),
                  ),
          ),
          SectionTitle(tr('Near you', 'بالقرب منك')),
          for (final restaurant in shown) ...[
            _RestaurantCard(restaurant),
            const SizedBox(height: 14),
          ],
        ],
      ),
      bottomNavigationBar: NavigationBar(
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_filled),
            label: tr('Home', 'الرئيسية'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.receipt_long_outlined),
            label: tr('Orders', 'طلباتي'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline),
            label: tr('Account', 'حسابي'),
          ),
        ],
        onDestinationSelected: (i) {
          if (i == 1 && order.value != null) openPage(const TrackingPage());
        },
      ),
    );
  }
}

class _OrderBanner extends StatelessWidget {
  const _OrderBanner(this.order);

  final Order order;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.primary,
    borderRadius: BorderRadius.circular(18),
    child: ListTile(
      onTap: () => openPage(const TrackingPage()),
      textColor: Colors.white,
      iconColor: Colors.white,
      leading: const Icon(Icons.delivery_dining, size: 30),
      title: Text(
        _steps[order.step],
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(_eta[order.step]),
      trailing: const Icon(Icons.chevron_right),
    ),
  );
}

class _RestaurantCard extends StatelessWidget {
  const _RestaurantCard(this.restaurant);

  final Restaurant restaurant;

  @override
  Widget build(BuildContext context) => Panel(
    padding: EdgeInsets.zero,
    onTap: () => openPage(_MenuPage(restaurant)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Image.asset(
          'assets/${restaurant.photo}',
          height: 150,
          width: double.infinity,
          fit: BoxFit.cover,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      restaurant.name,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Icon(Icons.star_rounded, color: Color(0xFFF2A71B)),
                  Text(
                    ' ${restaurant.rating}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                tr(restaurant.kindEn, restaurant.kindAr),
                style: const TextStyle(color: faint),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(Icons.schedule, size: 16, color: faint),
                  Text(' ${restaurant.minutes} ${tr('min', 'دقيقة')}'),
                  const SizedBox(width: 18),
                  const Icon(Icons.delivery_dining, size: 18, color: faint),
                  Text(
                    restaurant.fee == 0
                        ? tr(' Free delivery', ' توصيل مجاني')
                        : ' ${money(restaurant.fee)}',
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _MenuPage extends StatefulWidget {
  const _MenuPage(this.restaurant);

  final Restaurant restaurant;

  @override
  State<_MenuPage> createState() => _MenuPageState();
}

class _MenuPageState extends State<_MenuPage> {
  final Map<Dish, int> _cart = {};

  num get _total =>
      _cart.entries.fold(0, (sum, e) => sum + e.key.price * e.value);

  void _order() {
    final total = _total + widget.restaurant.fee;
    _placeOrder(context.notify, widget.restaurant, total);
    Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(builder: (_) => const TrackingPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    final restaurant = widget.restaurant;
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            systemOverlayStyle: lightBarIcons,
            expandedHeight: 220,
            backgroundColor: color,
            foregroundColor: Colors.white,
            flexibleSpace: FlexibleSpaceBar(
              title: Text(
                restaurant.name,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              background: Image.asset(
                'assets/${restaurant.photo}',
                fit: BoxFit.cover,
                color: Colors.black38,
                colorBlendMode: BlendMode.darken,
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverList.list(
              children: [
                SectionTitle(tr('Most ordered', 'الأكثر طلبًا')),
                for (final dish in restaurant.menu) ...[
                  Panel(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.asset(
                            'assets/${dish.photo}',
                            width: 84,
                            height: 84,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr(dish.en, dish.ar),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                money(dish.price),
                                style: TextStyle(
                                  color: color,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_cart[dish] case final count?)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              '$count',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        IconButton.filled(
                          tooltip: tr('Add ${dish.en}', 'أضف ${dish.ar}'),
                          onPressed: () => setState(
                            () => _cart.update(
                              dish,
                              (n) => n + 1,
                              ifAbsent: () => 1,
                            ),
                          ),
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: _cart.isEmpty
          ? null
          : SafeArea(
              minimum: const EdgeInsets.all(16),
              child: FilledButton(
                onPressed: _order,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(tr('Place order', 'أرسل الطلب')),
                    Text(money(_total + restaurant.fee)),
                  ],
                ),
              ),
            ),
    );
  }
}

class TrackingPage extends StatelessWidget {
  const TrackingPage({super.key, this.showHelp = false});

  /// Opened with the notification's "Get help" button.
  final bool showHelp;

  void _cancel(BuildContext context) {
    _progress?.cancel();
    order.value = null;
    context.notify.cancel(_orderNotice);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Order #2481', 'الطلب رقم 2481'))),
      body: ValueListenableBuilder(
        valueListenable: order,
        builder: (context, order, _) {
          if (order == null) return const SizedBox();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: SizedBox(
                  height: 230,
                  child: CustomPaint(
                    painter: _MapPainter(color, order.step / 3),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _eta[order.step],
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 14),
                    for (var i = 0; i < 4; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Row(
                          children: [
                            Icon(
                              i <= order.step
                                  ? Icons.check_circle
                                  : Icons.radio_button_unchecked,
                              color: i <= order.step ? color : Colors.black26,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              _steps[i],
                              style: TextStyle(
                                fontSize: 16,
                                color: i <= order.step ? ink : faint,
                                fontWeight: i == order.step
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Panel(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: color.withValues(alpha: .12),
                    child: Icon(
                      showHelp ? Icons.support_agent : Icons.two_wheeler,
                      color: color,
                    ),
                  ),
                  title: Text(
                    showHelp
                        ? tr('How can we help?', 'كيف نساعدك؟')
                        : tr('Khaled, your courier', 'خالد، مندوب التوصيل'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    showHelp
                        ? tr('Support replies in a minute', 'نرد خلال دقيقة')
                        : tr('Motorbike · 4.9', 'دراجة نارية · 4.9'),
                  ),
                  trailing: Icon(
                    showHelp ? Icons.chat_bubble_outline : Icons.call_outlined,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Panel(
                child: Row(
                  children: [
                    Expanded(child: Text(order.restaurant.name)),
                    Text(
                      money(order.total),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              if (order.step < 2)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextButton(
                    onPressed: () => _cancel(context),
                    child: Text(tr('Cancel order', 'إلغاء الطلب')),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// A simple street map with the courier's route.
class _MapPainter extends CustomPainter {
  const _MapPainter(this.color, this.progress);

  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFE9EDE6),
    );
    canvas.drawRRect(
      RRect.fromLTRBR(
        w * .56,
        h * .08,
        w * .84,
        h * .4,
        const Radius.circular(10),
      ),
      Paint()..color = const Color(0xFFC9E3BF),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, h * .92)
        ..quadraticBezierTo(w * .3, h * .74, w * .52, h)
        ..lineTo(0, h),
      Paint()..color = const Color(0xFFB7DCEB),
    );
    final street = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13;
    for (final (from, to) in [
      (Offset(0, h * .26), Offset(w, h * .2)),
      (Offset(0, h * .62), Offset(w, h * .55)),
      (Offset(w * .2, 0), Offset(w * .26, h)),
      (Offset(w * .5, 0), Offset(w * .53, h)),
      (Offset(w * .88, 0), Offset(w * .86, h)),
    ]) {
      canvas.drawLine(from, to, street);
    }
    final route = Path()
      ..moveTo(w * .215, h * .25)
      ..lineTo(w * .235, h * .603)
      ..lineTo(w * .865, h * .56)
      ..lineTo(w * .858, h * .84);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(route, line);
    final metric = route.computeMetrics().first;
    void pin(double at, IconData icon, double size) {
      final center = metric.getTangentForOffset(metric.length * at)!.position;
      canvas.drawCircle(center, size, Paint()..color = Colors.white);
      canvas.drawCircle(center, size - 3, Paint()..color = color);
      final glyph = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontFamily: icon.fontFamily,
            fontSize: size * 1.15,
            color: Colors.white,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      glyph.paint(canvas, center - glyph.size.center(Offset.zero));
    }

    pin(0, Icons.restaurant, 15);
    pin(1, Icons.home, 15);
    if (progress > .5 && progress < 1) pin(.62, Icons.two_wheeler, 21);
  }

  @override
  bool shouldRepaint(_MapPainter old) => old.progress != progress;
}
