import 'package:flutter/material.dart';
import 'package:notify_scope/notify_scope.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'common.dart';

/// Medicine reminders. Shows: daily and weekly schedules that survive closing
/// the app, the list of what is waiting, cancelling, and buttons that work
/// without opening the app.
class PillsApp extends StatelessWidget {
  const PillsApp({super.key});

  @override
  Widget build(BuildContext context) => DemoApp(
    seed: const Color(0xFF0F8B8D),
    background: const Color(0xFFF1F7F7),
    channels: () => [
      NotifyChannel(
        'doses',
        name: tr('Medicine reminders', 'مواعيد الأدوية'),
        description: tr('When a dose is due', 'عند حلول موعد الجرعة'),
        importance: NotifyImportance.max,
      ),
    ],
    routes: {
      'dose': (tap) {
        final context = navigator.currentContext;
        if (context == null) return;
        _showDose(context, Dose.fromData(tap.data));
      },
    },
    onAction: onDoseAction,
    home: const _Home(),
  );
}

/// One medicine at one time. It is kept only in the scheduled notification.
class Dose {
  const Dose(this.name, this.amount, this.when);

  Dose.fromData(Map<String, dynamic> data)
    : name = '${data['name']}',
      amount = '${data['amount']}',
      when = NotifyTime.daily(
        int.tryParse('${data['hour']}') ?? 0,
        int.tryParse('${data['minute']}') ?? 0,
      );

  final String name;
  final String amount;
  final NotifyTime when;

  String get key => '$name ${when.hour}:${when.minute}';

  bool get isToday =>
      when.weekday == null || when.weekday == DateTime.now().weekday;

  Map<String, dynamic> toData() => {
    'route': 'dose',
    'name': name,
    'amount': amount,
    'hour': '${when.hour}',
    'minute': '${when.minute}',
  };
}

/// The two buttons of a reminder. Runs without the app when it is closed.
@pragma('vm:entry-point')
Future<void> onDoseAction(NotifyTap tap, NotifySender notify) async {
  final dose = Dose.fromData(tap.data);
  if (tap.actionId == 'taken') await markTaken(dose);
  if (tap.actionId == 'snooze') {
    await _scheduleSnooze(notify, dose, ar: tap.data['ar'] == 'true');
  }
}

final ValueNotifier<Set<String>> taken = ValueNotifier(<String>{});

String _takenKey() {
  final now = DateTime.now();
  return 'taken ${now.year}-${now.month}-${now.day}';
}

/// Saved, because the button may be pressed while the app is closed.
Future<void> loadTaken() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  taken.value = {...?prefs.getStringList(_takenKey())};
}

Future<void> markTaken(Dose dose) async {
  await loadTaken();
  taken.value = {...taken.value, dose.key};
  final prefs = await SharedPreferences.getInstance();
  await prefs.setStringList(_takenKey(), taken.value.toList());
}

/// The language travels in the data: a button pressed while the app is closed
/// cannot know what the user chose in the app.
Future<void> _schedule(
  NotifySender notify,
  Dose dose, {
  NotifyTime? once,
  bool? ar,
}) {
  final isArabic = ar ?? arabic.value;
  return notify.schedule(
    'doses',
    when: once ?? dose.when,
    title: isArabic ? 'موعد ${dose.name}' : 'Time for ${dose.name}',
    body: dose.amount,
    data: {...dose.toData(), 'ar': '$isArabic'},
    actions: [
      NotifyAction('taken', isArabic ? 'تناولته' : 'Taken', opensApp: false),
      NotifyAction(
        'snooze',
        isArabic ? 'بعد 10 دقائق' : 'In 10 minutes',
        opensApp: false,
      ),
    ],
  );
}

Future<void> _scheduleSnooze(NotifySender notify, Dose dose, {bool? ar}) =>
    _schedule(
      notify,
      dose,
      once: NotifyTime.at(DateTime.now().add(const Duration(minutes: 10))),
      ar: ar,
    );

void _snooze(BuildContext context, Dose dose) {
  _scheduleSnooze(context.notify, dose);
  openPage(_Snoozed(dose));
}

String _time(BuildContext context, NotifyTime when) => MaterialLocalizations.of(
  context,
).formatTimeOfDay(TimeOfDay(hour: when.hour, minute: when.minute));

String _weekday(int day) => tr(
  const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][day - 1],
  const [
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ][day - 1],
);

class _Home extends StatefulWidget {
  const _Home();

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  List<(int, Dose)> _doses = [];
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    await loadTaken();
    if (!mounted) return;
    if ((await context.notify.scheduled()).isEmpty) {
      for (final dose in [
        Dose(
          tr('Vitamin D', 'فيتامين د'),
          tr('1 capsule after breakfast', 'كبسولة بعد الفطور'),
          const NotifyTime.daily(8),
        ),
        Dose(
          tr('Iron', 'حديد'),
          tr('1 tablet with juice', 'حبة مع عصير'),
          const NotifyTime.daily(14, 30),
        ),
        Dose(
          tr('Omega 3', 'أوميغا 3'),
          tr('2 capsules with dinner', 'كبسولتان مع العشاء'),
          const NotifyTime.daily(20),
        ),
        Dose(
          tr('B12', 'فيتامين ب12'),
          tr('1 tablet, once a week', 'حبة مرة في الأسبوع'),
          const NotifyTime.weekly(DateTime.friday, 10),
        ),
      ]) {
        if (!mounted) return;
        await _schedule(context.notify, dose);
      }
    }
    await _load();
  }

  /// The package remembers the schedules, so there is no other storage.
  Future<void> _load() async {
    if (!mounted) return;
    final waiting = await context.notify.scheduled();
    if (!mounted) return;
    setState(() {
      _doses = [
        for (final item in waiting)
          if (item.when.repeats)
            (
              item.id,
              Dose('${item.data['name']}', '${item.data['amount']}', item.when),
            ),
      ]..sort((a, b) => _minutes(a.$2).compareTo(_minutes(b.$2)));
    });
  }

  static int _minutes(Dose dose) => dose.when.hour * 60 + dose.when.minute;

  Future<void> _add() async {
    final dose = await navigator.currentState!.push<Dose>(
      MaterialPageRoute(builder: (_) => const _AddPage()),
    );
    if (dose == null || !mounted) return;
    await _schedule(context.notify, dose);
    await _load();
  }

  Future<void> _delete(int id) async {
    await context.notify.cancel(id);
    await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      toolbarHeight: 68,
      title: Text(
        _tab == 0
            ? tr('Good day, Sara', 'أهلًا سارة')
            : tr('Reminders', 'التذكيرات'),
        style: const TextStyle(fontSize: 24),
      ),
      actions: const [LanguageButton()],
    ),
    body: _tab == 0 ? _today() : _reminders(),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _add,
      backgroundColor: Theme.of(context).colorScheme.primary,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.add),
      label: Text(tr('Add medicine', 'إضافة دواء')),
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tab,
      onDestinationSelected: (i) => setState(() => _tab = i),
      destinations: [
        NavigationDestination(
          icon: const Icon(Icons.today),
          label: tr('Today', 'اليوم'),
        ),
        NavigationDestination(
          icon: const Icon(Icons.alarm),
          label: tr('Reminders', 'التذكيرات'),
        ),
      ],
    ),
  );

  Widget _today() => ValueListenableBuilder(
    valueListenable: taken,
    builder: (context, done, _) {
      final today = [
        for (final (_, dose) in _doses)
          if (dose.isToday) dose,
      ];
      final count = today.where((dose) => done.contains(dose.key)).length;
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          const _Week(),
          const SizedBox(height: 14),
          _Progress(done: count, all: today.length),
          const SizedBox(height: 8),
          SectionTitle(tr("Today's doses", 'جرعات اليوم')),
          for (final dose in today) ...[
            _DoseTile(dose, done: done.contains(dose.key)),
            const SizedBox(height: 10),
          ],
        ],
      );
    },
  );

  Widget _reminders() => ListView(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
    children: [
      for (final (id, dose) in _doses) ...[
        Panel(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 6, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _time(context, dose.when),
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${dose.name} · ${dose.when.weekday == null ? tr('every day', 'كل يوم') : tr('every ${_weekday(dose.when.weekday!)}', 'كل ${_weekday(dose.when.weekday!)}')}',
                      style: const TextStyle(color: faint, fontSize: 15),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: tr('Delete ${dose.name}', 'حذف ${dose.name}'),
                icon: const Icon(Icons.delete_outline, color: faint),
                onPressed: () => _delete(id),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
    ],
  );
}

class _Week extends StatelessWidget {
  const _Week();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    final now = DateTime.now();
    return Row(
      children: [
        for (var i = -3; i <= 3; i++)
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: i == 0 ? color : Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  FittedBox(
                    child: Text(
                      _weekday(
                        DateTime(now.year, now.month, now.day + i).weekday,
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        color: i == 0 ? Colors.white70 : faint,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${DateTime(now.year, now.month, now.day + i).day}',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: i == 0 ? Colors.white : ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.done, required this.all});

  final int done;
  final int all;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Panel(
      child: Row(
        children: [
          SizedBox.square(
            dimension: 72,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: all == 0 ? 0 : done / all,
                  strokeWidth: 8,
                  strokeCap: StrokeCap.round,
                  color: color,
                  backgroundColor: color.withValues(alpha: .14),
                ),
                Center(
                  child: Text(
                    '$done/$all',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  done == all && all > 0
                      ? tr('All done for today', 'أنهيت جرعات اليوم')
                      : tr(
                          '${all - done} doses left today',
                          'الجرعات المتبقية اليوم: ${all - done}',
                        ),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr(
                    'We remind you even when the app is closed',
                    'نذكّرك حتى لو كان التطبيق مغلقًا',
                  ),
                  style: const TextStyle(color: faint),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DoseTile extends StatelessWidget {
  const _DoseTile(this.dose, {required this.done});

  final Dose dose;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Panel(
      padding: const EdgeInsets.all(14),
      onTap: () => _showDose(context, dose),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: color.withValues(alpha: .12),
            child: Icon(Icons.medication, color: color),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dose.name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(dose.amount, style: const TextStyle(color: faint)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _time(context, dose.when),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 10),
          Icon(
            done ? Icons.check_circle : Icons.circle_outlined,
            color: done ? color : Colors.black26,
            size: 28,
          ),
        ],
      ),
    );
  }
}

void _showDose(BuildContext context, Dose dose) => showModalBottomSheet<void>(
  context: context,
  builder: (context) => SafeArea(
    minimum: const EdgeInsets.fromLTRB(24, 28, 24, 20),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.medication,
          size: 56,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 10),
        Text(
          dose.name,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          '${dose.amount} · ${_time(context, dose.when)}',
          style: const TextStyle(color: faint, fontSize: 16),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () {
              markTaken(dose);
              Navigator.pop(context);
            },
            child: Text(tr('I took it', 'تناولته')),
          ),
        ),
        TextButton(
          onPressed: () {
            Navigator.pop(context);
            _snooze(navigator.currentContext!, dose);
          },
          child: Text(tr('Remind me in 10 minutes', 'ذكّرني بعد 10 دقائق')),
        ),
      ],
    ),
  ),
);

class _Snoozed extends StatelessWidget {
  const _Snoozed(this.dose);

  final Dose dose;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.snooze,
              size: 72,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              tr('We will remind you again', 'سنذكّرك مرة أخرى'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              tr('${dose.name}, in 10 minutes', '${dose.name} بعد 10 دقائق'),
              style: const TextStyle(color: faint, fontSize: 16),
            ),
          ],
        ),
      ),
    ),
  );
}

class _AddPage extends StatefulWidget {
  const _AddPage();

  @override
  State<_AddPage> createState() => _AddPageState();
}

class _AddPageState extends State<_AddPage> {
  final _name = TextEditingController();
  final _amount = TextEditingController();
  int? _day;
  TimeOfDay _at = TimeOfDay.now();

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(context: context, initialTime: _at);
    if (time != null) setState(() => _at = time);
  }

  void _save() {
    final day = _day;
    Navigator.pop(
      context,
      Dose(
        _name.text.trim(),
        _amount.text.trim(),
        day == null
            ? NotifyTime.daily(_at.hour, _at.minute)
            : NotifyTime.weekly(day, _at.hour, _at.minute),
      ),
    );
  }

  InputDecoration _field(String label) => InputDecoration(
    labelText: label,
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr('Add medicine', 'إضافة دواء'))),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _name,
          onChanged: (_) => setState(() {}),
          decoration: _field(tr('Name', 'اسم الدواء')),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _amount,
          decoration: _field(tr('Dose, e.g. 1 tablet', 'الجرعة، مثل: حبة')),
        ),
        const SizedBox(height: 12),
        Panel(
          onTap: _pickTime,
          child: Row(
            children: [
              const Icon(Icons.schedule),
              const SizedBox(width: 12),
              Expanded(child: Text(tr('Time', 'الوقت'))),
              Text(
                _at.format(context),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        SectionTitle(tr('Repeat', 'التكرار')),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            ChoiceChip(
              label: Text(tr('Every day', 'كل يوم')),
              selected: _day == null,
              onSelected: (_) => setState(() => _day = null),
            ),
            for (var day = 1; day <= 7; day++)
              ChoiceChip(
                label: Text(_weekday(day)),
                selected: _day == day,
                onSelected: (_) => setState(() => _day = day),
              ),
          ],
        ),
      ],
    ),
    bottomNavigationBar: SafeArea(
      minimum: const EdgeInsets.all(16),
      child: FilledButton(
        onPressed: _name.text.trim().isEmpty ? null : _save,
        child: Text(tr('Save reminder', 'حفظ التذكير')),
      ),
    ),
  );
}
