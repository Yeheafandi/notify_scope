import 'dart:async';

import 'package:flutter/material.dart';
import 'package:notify_scope/notify_scope.dart';

import 'common.dart';

/// Money app. Shows: a loud channel for security and a quiet one for activity,
/// long texts, and a sign-out that clears the previous user's notifications.
class WalletApp extends StatelessWidget {
  const WalletApp({super.key});

  @override
  Widget build(BuildContext context) => DemoApp(
    seed: const Color(0xFF14213D),
    background: const Color(0xFFF3F4F7),
    channels: () => [
      NotifyChannel(
        'activity',
        name: tr('Transfers', 'التحويلات'),
        description: tr('Money in and out', 'الأموال الواردة والصادرة'),
        importance: NotifyImportance.high,
        enableVibration: false,
      ),
      NotifyChannel(
        'security',
        name: tr('Security alerts', 'تنبيهات الأمان'),
        description: tr('Never miss these', 'لا تفوّتها'),
        importance: NotifyImportance.max,
      ),
    ],
    routes: {
      'transfer': (tap) => openPage(
        _TransferPage(
          Transfer(
            '${tap.data['name']}',
            '${tap.data['name']}',
            num.tryParse('${tap.data['amount']}') ?? 0,
            tr('Today', 'اليوم'),
          ),
        ),
      ),
      'security': (tap) {
        if (tap.actionId != 'ok') openPage(const _SecurityPage());
      },
    },
    home: ValueListenableBuilder(
      valueListenable: signedIn,
      builder: (_, inside, _) => inside ? const _Home() : const _Welcome(),
    ),
  );
}

final ValueNotifier<bool> signedIn = ValueNotifier<bool>(false);

class Transfer {
  const Transfer(this.en, this.ar, this.amount, this.date, [this.icon]);
  final String en, ar, date;
  final num amount;
  final IconData? icon;
  String get name => tr(en, ar);
}

final ValueNotifier<List<Transfer>> transfers = ValueNotifier(const [
  Transfer('Corner Market', 'سوق الحي', -86.5, '18:42', Icons.shopping_basket),
  Transfer('Layla Hassan', 'ليلى حسن', 300, '15:10'),
  Transfer('Electricity', 'الكهرباء', -214, '09:30', Icons.bolt),
  Transfer('Salary', 'الراتب', 9400, '01/12', Icons.work_outline),
  Transfer('Yousef Nabil', 'يوسف نبيل', -150, '30/11'),
]);

num get _balance =>
    3560 + transfers.value.fold<num>(0, (sum, item) => sum + item.amount);

void _add(Transfer transfer) =>
    transfers.value = [transfer, ...transfers.value];

class _Welcome extends StatelessWidget {
  const _Welcome();

  void _signIn(NotifyScopeController notify) {
    signedIn.value = true;
    Timer(const Duration(seconds: 3), () {
      if (!signedIn.value) return;
      notify.show(
        'security',
        id: 1,
        title: tr('New sign-in to your account', 'تسجيل دخول جديد إلى حسابك'),
        body: tr(
          'Your account was opened on an Android phone just now. If this was '
              'you, there is nothing to do. If not, lock your account right '
              'away and we will call you within a few minutes.',
          'فُتح حسابك الآن على هاتف أندرويد. إذا كنت أنت من فتحه فلا داعي لأي '
              'إجراء. وإذا لم تكن أنت، فأوقف حسابك فورًا وسنتصل بك خلال دقائق.',
        ),
        data: const {'route': 'security'},
        actions: [
          NotifyAction('ok', tr('It was me', 'أنا من دخل')),
          NotifyAction('lock', tr('Lock account', 'إيقاف الحساب')),
        ],
      );
    });
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: lightBarIcons.copyWith(
      systemNavigationBarColor: Theme.of(context).colorScheme.primary,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
    child: Scaffold(
      backgroundColor: Theme.of(context).colorScheme.primary,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Align(
                alignment: AlignmentDirectional.centerEnd,
                child: LanguageButton(color: Colors.white),
              ),
              const Spacer(),
              const Icon(
                Icons.account_balance_wallet,
                size: 72,
                color: Color(0xFFFCA311),
              ),
              const SizedBox(height: 20),
              Text(
                tr('Welcome back, Sara', 'أهلًا بعودتك، سارة'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(flex: 2),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFFCA311),
                  foregroundColor: ink,
                ),
                onPressed: () => _signIn(context.notify),
                icon: const Icon(Icons.fingerprint),
                label: Text(tr('Sign in', 'تسجيل الدخول')),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Home extends StatefulWidget {
  const _Home();

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  bool _hidden = false;

  void _request() {
    final notify = context.notify;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr('Request sent to Omar Khalil', 'أُرسل الطلب إلى عمر خليل'),
        ),
      ),
    );
    Timer(const Duration(seconds: 6), () {
      if (!signedIn.value) return;
      _add(Transfer('Omar Khalil', 'عمر خليل', 250, tr('Now', 'الآن')));
      final name = tr('Omar Khalil', 'عمر خليل');
      notify.show(
        'activity',
        title: tr('You received ${money(250)}', 'وصلك ${money(250)}'),
        body: tr(
          'From $name. New balance: ${money(_balance)}',
          'من $name. الرصيد الجديد: ${money(_balance)}',
        ),
        data: {'route': 'transfer', 'name': name, 'amount': '250'},
      );
    });
  }

  Future<void> _signOut() async {
    // Nothing of this user stays on the phone or arrives later.
    await context.notify.signOut();
    signedIn.value = false;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      toolbarHeight: 68,
      title: Row(
        children: [
          const CircleAvatar(
            backgroundColor: Color(0xFFFCA311),
            child: Text(
              'S',
              style: TextStyle(color: ink, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 12),
          Text(tr('Hello, Sara', 'مرحبًا سارة')),
        ],
      ),
      actions: [
        const LanguageButton(),
        IconButton(
          tooltip: tr('Sign out', 'تسجيل الخروج'),
          onPressed: _signOut,
          icon: const Icon(Icons.logout),
        ),
      ],
    ),
    body: ValueListenableBuilder(
      valueListenable: transfers,
      builder: (context, items, _) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          _card(),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _action(Icons.north_east, tr('Send', 'إرسال')),
              _action(Icons.south_west, tr('Request', 'طلب'), onTap: _request),
              _action(Icons.receipt_long, tr('Bills', 'فواتير')),
              _action(Icons.add_card, tr('Top up', 'شحن')),
            ],
          ),
          const SizedBox(height: 8),
          SectionTitle(tr('Latest activity', 'آخر الحركات')),
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [for (final item in items) _Row(item)]),
          ),
        ],
      ),
    ),
  );

  Widget _card() => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF14213D), Color(0xFF2D4A86)],
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr('Available balance', 'الرصيد المتاح'),
                style: const TextStyle(color: Colors.white70, fontSize: 15),
              ),
            ),
            IconButton(
              tooltip: tr('Hide balance', 'إخفاء الرصيد'),
              color: Colors.white70,
              onPressed: () => setState(() => _hidden = !_hidden),
              icon: Icon(_hidden ? Icons.visibility_off : Icons.visibility),
            ),
          ],
        ),
        Text(
          _hidden ? '••••••' : money(_balance),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 34,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 26),
        const Row(
          children: [
            Text(
              '••••  4821',
              textDirection: TextDirection.ltr,
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                letterSpacing: 1.5,
              ),
            ),
            Spacer(),
            Icon(Icons.contactless, color: Color(0xFFFCA311), size: 28),
          ],
        ),
      ],
    ),
  );

  Widget _action(IconData icon, String label, {VoidCallback? onTap}) => Column(
    children: [
      IconButton.filled(
        tooltip: label,
        style: IconButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: Theme.of(context).colorScheme.primary,
          disabledBackgroundColor: Colors.white,
          disabledForegroundColor: Theme.of(context).colorScheme.primary,
          fixedSize: const Size.square(58),
        ),
        onPressed: onTap,
        icon: Icon(icon),
      ),
      const SizedBox(height: 6),
      Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
    ],
  );
}

class _Row extends StatelessWidget {
  const _Row(this.item);

  final Transfer item;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: () => openPage(_TransferPage(item)),
    leading: CircleAvatar(
      backgroundColor: const Color(0xFFE8EBF2),
      foregroundColor: Theme.of(context).colorScheme.primary,
      child: item.icon == null
          ? Text(item.name.characters.first)
          : Icon(item.icon, size: 21),
    ),
    title: Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text(item.date),
    trailing: Text(
      money(item.amount),
      textDirection: arabic.value ? null : TextDirection.ltr,
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: item.amount > 0 ? const Color(0xFF1E8E5A) : ink,
      ),
    ),
  );
}

class _TransferPage extends StatelessWidget {
  const _TransferPage(this.item);

  final Transfer item;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr('Transfer details', 'تفاصيل التحويل'))),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
          child: Column(
            children: [
              const Icon(
                Icons.check_circle,
                size: 60,
                color: Color(0xFF1E8E5A),
              ),
              const SizedBox(height: 14),
              Text(
                money(item.amount.abs()),
                style: const TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                item.amount > 0
                    ? tr('received from ${item.name}', 'وصلك من ${item.name}')
                    : tr('paid to ${item.name}', 'دُفع إلى ${item.name}'),
                style: const TextStyle(color: faint, fontSize: 16),
              ),
              const Divider(height: 44),
              for (final (label, value) in [
                (tr('Status', 'الحالة'), tr('Completed', 'مكتمل')),
                (tr('Date', 'التاريخ'), item.date),
                (tr('Reference', 'المرجع'), 'MS-774120'),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      Text(label, style: const TextStyle(color: faint)),
                      const Spacer(),
                      Text(
                        value,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _SecurityPage extends StatelessWidget {
  const _SecurityPage();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr('Security', 'الأمان'))),
    body: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 24),
          const Icon(Icons.gpp_maybe, size: 80, color: Color(0xFFD64933)),
          const SizedBox(height: 16),
          Text(
            tr('Was this you?', 'هل كنت أنت؟'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            tr(
              'Android phone · just now\nLocking stops cards and transfers '
                  'until you call us.',
              'هاتف أندرويد · الآن\nالإيقاف يعطّل البطاقات والتحويلات حتى '
                  'تتصل بنا.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(color: faint, fontSize: 16, height: 1.5),
          ),
          const Spacer(),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFD64933),
            ),
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Lock my account', 'أوقف حسابي')),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('It was me', 'أنا من دخل')),
          ),
        ],
      ),
    ),
  );
}
