import 'dart:async';

import 'package:flutter/material.dart';
import 'package:notify_scope/notify_scope.dart';

import 'common.dart';

/// Online shop. Shows: a big picture in the notification, the user's own
/// choices (optional topics), and the page for blocked notifications.
class ShopApp extends StatelessWidget {
  const ShopApp({super.key});

  @override
  Widget build(BuildContext context) => DemoApp(
    seed: const Color(0xFF5B3FD6),
    channels: () => [
      NotifyChannel(
        'prices',
        name: tr('Price alerts', 'تنبيهات الأسعار'),
        description: tr('For items you follow', 'للمنتجات التي تتابعها'),
      ),
      NotifyChannel(
        'news',
        name: tr('Shop news', 'أخبار المتجر'),
        importance: NotifyImportance.low,
      ),
    ],
    optionalTopics: () => [
      NotifyTopic(
        'offers',
        name: tr('Weekly offers', 'عروض الأسبوع'),
        description: tr('Every Thursday', 'كل يوم خميس'),
      ),
      NotifyTopic(
        'new_arrivals',
        name: tr('New arrivals', 'وصل حديثًا'),
        description: tr(
          'When a new collection is out',
          'عند وصول مجموعة جديدة',
        ),
      ),
      NotifyTopic(
        'restock',
        name: tr('Back in stock', 'عاد إلى المخزون'),
        description: tr('Items that were sold out', 'منتجات كانت قد نفدت'),
        enabledByDefault: false,
      ),
    ],
    routes: {
      'product': (tap) {
        final index = int.tryParse('${tap.data['product']}') ?? 0;
        if (index < 0 || index >= products.length) return;
        final product = products[index];
        // After a tap that started the app, the drop comes from the data.
        dropped.value = {...dropped.value, product};
        navigator.currentState?.popUntil((route) => route.isFirst);
        openPage(_ProductPage(product));
        if (tap.actionId == 'buy') {
          _addToCart(product);
          openPage(const _CartPage());
        }
      },
    },
    home: const _Home(),
  );
}

class Product {
  const Product(
    this.photo,
    this.en,
    this.ar,
    this.kind,
    this.price,
    this.lower,
  );

  final String photo, en, ar;
  final int kind;

  /// [lower] is the price after the drop.
  final num price, lower;

  String get name => tr(en, ar);
  num get now => dropped.value.contains(this) ? lower : price;
}

const products = [
  Product(
    'watch',
    'Heritage leather watch',
    'ساعة جلدية كلاسيكية',
    1,
    640,
    449,
  ),
  Product('headphones', 'Studio headphones', 'سماعات استوديو', 2, 420, 299),
  Product(
    'sunglasses',
    'Classic sunglasses',
    'نظارة شمسية كلاسيكية',
    3,
    180,
    126,
  ),
  Product(
    'watch2',
    'Chronograph, white dial',
    'ساعة كرونوغراف بيضاء',
    1,
    890,
    690,
  ),
  Product(
    'headphones2',
    'Over-ear headphones',
    'سماعات محيطة بالأذن',
    2,
    560,
    399,
  ),
  Product('sunglasses2', 'Heart sunglasses', 'نظارة على شكل قلب', 3, 150, 99),
];

final ValueNotifier<Set<Product>> dropped = ValueNotifier({});
final ValueNotifier<Set<Product>> followed = ValueNotifier({});
final ValueNotifier<Map<Product, int>> cart = ValueNotifier({});

void _addToCart(Product product) =>
    cart.value = {...cart.value, product: (cart.value[product] ?? 0) + 1};

void _changeCount(Product product, int by) {
  final count = (cart.value[product] ?? 0) + by;
  cart.value = {
    for (final MapEntry(:key, :value) in cart.value.entries)
      if (key != product) key: value else if (count > 0) key: count,
  };
}

void _follow(NotifyScopeController notify, Product product) {
  if (followed.value.contains(product)) {
    followed.value = {...followed.value}..remove(product);
    return;
  }
  followed.value = {...followed.value, product};
  Timer(const Duration(seconds: 6), () {
    if (!followed.value.contains(product)) return;
    dropped.value = {...dropped.value, product};
    final index = products.indexOf(product);
    notify.show(
      'prices',
      id: 100 + index,
      title: tr('Price drop: ${product.name}', 'انخفض السعر: ${product.name}'),
      body: tr(
        'Now ${money(product.lower)} instead of ${money(product.price)}',
        'الآن ${money(product.lower)} بدلًا من ${money(product.price)}',
      ),
      image: NotifyImage.asset('assets/${product.photo}.jpg'),
      data: {'route': 'product', 'product': '$index'},
      actions: [
        NotifyAction('buy', tr('Buy now', 'اشترِ الآن')),
        NotifyAction('view', tr('View item', 'عرض المنتج')),
      ],
    );
  });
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
      tr('All', 'الكل'),
      tr('Watches', 'ساعات'),
      tr('Audio', 'صوتيات'),
      tr('Eyewear', 'نظارات'),
    ];
    final shown = [
      for (final product in products)
        if (_kind == 0 || product.kind == _kind) product,
    ];
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Text(
          tr('Rukn', 'ركن'),
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w900,
            color: color,
          ),
        ),
        actions: const [LanguageButton(), _CartButton()],
      ),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            sliver: SliverList.list(
              children: [
                Panel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.search, color: faint),
                      const SizedBox(width: 10),
                      Text(
                        tr('Search products', 'ابحث عن منتج'),
                        style: const TextStyle(color: faint, fontSize: 15),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _Banner(
                  tr('Winter\ncollection', 'مجموعة\nالشتاء'),
                  tr('Free delivery until Friday', 'توصيل مجاني حتى الجمعة'),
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
                      label: Text(kinds[i]),
                      labelStyle: TextStyle(
                        color: i == _kind ? Colors.white : ink,
                        fontWeight: FontWeight.w600,
                      ),
                      selected: i == _kind,
                      selectedColor: ink,
                      backgroundColor: Colors.white,
                      side: BorderSide.none,
                      onSelected: (_) => setState(() => _kind = i),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisExtent: 246,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: shown.length,
              itemBuilder: (_, i) => _ProductCard(shown[i]),
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.storefront),
            label: tr('Shop', 'المتجر'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.shopping_bag_outlined),
            label: tr('Bag', 'السلة'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.notifications_outlined),
            label: tr('Alerts', 'التنبيهات'),
          ),
        ],
        onDestinationSelected: (i) {
          if (i == 1) openPage(const _CartPage());
          if (i == 2) openPage(const _SettingsPage());
        },
      ),
    );
  }
}

class _CartButton extends StatelessWidget {
  const _CartButton();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: cart,
    builder: (_, items, _) => IconButton(
      tooltip: tr('Bag', 'السلة'),
      onPressed: () => openPage(const _CartPage()),
      icon: Badge(
        isLabelVisible: items.isNotEmpty,
        label: Text('${items.values.fold(0, (sum, count) => sum + count)}'),
        child: const Icon(Icons.shopping_bag_outlined),
      ),
    ),
  );
}

class _Banner extends StatelessWidget {
  const _Banner(this.title, this.text);

  final String title, text;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: SizedBox(
      height: 158,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset('assets/watch.jpg', fit: BoxFit.cover),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
                colors: [
                  Colors.black.withValues(alpha: .78),
                  Colors.black.withValues(alpha: .05),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  text,
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Price extends StatelessWidget {
  const _Price(this.product, {this.size = 16});

  final Product product;
  final double size;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: dropped,
    builder: (_, low, _) => Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          money(product.now),
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w800,
            color: low.contains(product) ? const Color(0xFFC8313B) : ink,
          ),
        ),
        if (low.contains(product))
          Text(
            money(product.price),
            style: TextStyle(
              fontSize: size * .8,
              color: faint,
              decoration: TextDecoration.lineThrough,
            ),
          ),
      ],
    ),
  );
}

class _ProductCard extends StatelessWidget {
  const _ProductCard(this.product);

  final Product product;

  @override
  Widget build(BuildContext context) => Panel(
    padding: EdgeInsets.zero,
    onTap: () => openPage(_ProductPage(product)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Image.asset(
            'assets/${product.photo}.jpg',
            width: double.infinity,
            fit: BoxFit.cover,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                product.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              _Price(product),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ProductPage extends StatelessWidget {
  const _ProductPage(this.product);

  final Product product;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Scaffold(
      appBar: AppBar(actions: const [_CartButton()]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Image.asset(
              'assets/${product.photo}.jpg',
              height: 320,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            product.name,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.star, size: 18, color: Color(0xFFF2A900)),
              const SizedBox(width: 4),
              Text(
                tr('4.7 · 128 reviews', '4.7 · 128 تقييمًا'),
                style: const TextStyle(color: faint),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _Price(product, size: 26),
          const SizedBox(height: 16),
          ValueListenableBuilder(
            valueListenable: followed,
            builder: (context, items, _) => Panel(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 8),
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Icon(
                  items.contains(product)
                      ? Icons.notifications_active
                      : Icons.notifications_none,
                  color: color,
                ),
                title: Text(
                  tr('Tell me when the price drops', 'أخبرني إذا انخفض السعر'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                value: items.contains(product),
                onChanged: (_) => _follow(context.notify, product),
              ),
            ),
          ),
          const SizedBox(height: 16),
          for (final (icon, text) in [
            (
              Icons.local_shipping_outlined,
              tr('Delivery in 2 days', 'التوصيل خلال يومين'),
            ),
            (
              Icons.autorenew,
              tr('Free returns for 30 days', 'إرجاع مجاني خلال 30 يومًا'),
            ),
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(icon, color: faint, size: 22),
                  const SizedBox(width: 12),
                  Text(text, style: const TextStyle(fontSize: 15)),
                ],
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(16),
        child: FilledButton(
          onPressed: () => _addToCart(product),
          child: Text(tr('Add to bag', 'أضف إلى السلة')),
        ),
      ),
    );
  }
}

class _CartPage extends StatelessWidget {
  const _CartPage();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: cart,
    builder: (context, items, _) {
      final total = items.entries.fold<num>(
        0,
        (sum, item) => sum + item.key.now * item.value,
      );
      return Scaffold(
        appBar: AppBar(title: Text(tr('Bag', 'السلة'))),
        body: items.isEmpty
            ? Center(
                child: Text(
                  tr('Your bag is empty', 'سلتك فارغة'),
                  style: const TextStyle(color: faint, fontSize: 16),
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final MapEntry(:key, :value) in items.entries) ...[
                    _CartRow(key, value),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
        bottomNavigationBar: items.isEmpty
            ? null
            : SafeArea(
                minimum: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: () {},
                  child: Text(
                    tr('Checkout · ${money(total)}', 'الدفع · ${money(total)}'),
                  ),
                ),
              ),
      );
    },
  );
}

class _CartRow extends StatelessWidget {
  const _CartRow(this.product, this.count);

  final Product product;
  final int count;

  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.all(12),
    child: Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.asset(
            'assets/${product.photo}.jpg',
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
                product.name,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              _Price(product),
              Row(
                children: [
                  IconButton(
                    tooltip: tr('One less', 'إنقاص'),
                    onPressed: () => _changeCount(product, -1),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text('$count', style: const TextStyle(fontSize: 16)),
                  IconButton(
                    tooltip: tr('One more', 'زيادة'),
                    onPressed: () => _changeCount(product, 1),
                    icon: const Icon(Icons.add_circle_outline),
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

class _SettingsPage extends StatelessWidget {
  const _SettingsPage();

  Future<void> _allow(NotifyScopeController notify) async {
    // Android stops showing the dialog once the user has refused it.
    if (!await notify.requestPermission()) await notify.openSettings();
  }

  @override
  Widget build(BuildContext context) {
    final notify = context.notify;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Notifications', 'الإشعارات'))),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          notify.settingsListenable,
          notify.enabledListenable,
        ]),
        builder: (context, _) {
          final settings = notify.settingsListenable.value;
          final allowed = notify.enabledListenable.value ?? true;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              if (!allowed) _Blocked(onAllow: () => _allow(notify)),
              SectionTitle(tr('What interests you', 'ما يهمك')),
              Panel(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    for (final (:topic, :enabled) in settings.topics)
                      SwitchListTile(
                        title: Text(
                          topic.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(topic.description ?? ''),
                        value: enabled,
                        onChanged: allowed
                            ? (on) => notify.setTopicEnabled(topic.id, on)
                            : null,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SectionTitle(tr('Sound and display', 'الصوت والعرض')),
              Panel(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    for (final (:channel, :enabled) in settings.channels)
                      ListTile(
                        title: Text(
                          channel.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          allowed && enabled
                              ? tr('On', 'مفعّلة')
                              : tr('Off', 'متوقفة'),
                        ),
                        trailing: const Icon(Icons.open_in_new, size: 20),
                        onTap: notify.openSettings,
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Blocked extends StatelessWidget {
  const _Blocked({required this.onAllow});

  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: const Color(0xFFFFEFD9),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.notifications_off, color: Color(0xFF9A5B00)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                tr('Notifications are off', 'الإشعارات متوقفة'),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          tr(
            'You will miss price drops on the items you follow.',
            'لن يصلك انخفاض أسعار المنتجات التي تتابعها.',
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: onAllow,
          child: Text(tr('Turn on', 'تشغيل الإشعارات')),
        ),
      ],
    ),
  );
}
