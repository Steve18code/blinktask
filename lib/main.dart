import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Uncomment when integrating notifications
// import 'package:flutter_local_notifications/flutter_local_notifications.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ThreeTasksApp());
}

class ThreeTasksApp extends StatelessWidget {
  const ThreeTasksApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ThreeTasks',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF00A3A3),
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      home: const TodayScreen(),
    );
  }
}

// ===== Models =====
class Task {
  final String id;
  String title;
  bool done;

  Task({required this.id, required this.title, this.done = false});

  Map<String, dynamic> toJson() => {"id": id, "title": title, "done": done};
  factory Task.fromJson(Map<String, dynamic> j) =>
      Task(id: j['id'], title: j['title'], done: j['done'] ?? false);
}

class DayPack {
  final String yyyymmdd;
  List<Task> tasks;

  DayPack({required this.yyyymmdd, required this.tasks});

  Map<String, dynamic> toJson() =>
      {'date': yyyymmdd, 'tasks': tasks.map((e) => e.toJson()).toList()};

  factory DayPack.fromJson(Map<String, dynamic> j) => DayPack(
        yyyymmdd: j['date'],
        tasks: (j['tasks'] as List).map((e) => Task.fromJson(e)).toList(),
      );
}

// ===== Storage =====
class BlinkStore {
  static const _kDays = 'ThreeTasks_days_v1';
  static const _kStreak = 'ThreeTasks_streak_v1';
  static const _kLastDoneDate = 'ThreeTasks_lastdone_v1';

  Future<Map<String, DayPack>> loadAllDays() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kDays);
    if (raw == null) return {};
    final decoded = jsonDecode(raw) as List;
    return {
      for (final e in decoded)
        DayPack.fromJson(e).yyyymmdd: DayPack.fromJson(e)
    };
  }

  Future<void> saveAllDays(Map<String, DayPack> days) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _kDays, jsonEncode(days.values.map((e) => e.toJson()).toList()));
  }

  Future<int> loadStreak() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_kStreak) ?? 0;
  }

  Future<void> saveStreak(int streak) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kStreak, streak);
  }

  Future<String?> loadLastDoneDate() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kLastDoneDate);
  }

  Future<void> saveLastDoneDate(String date) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLastDoneDate, date);
  }
}

// ===== Utilities =====
String dateKey(DateTime d) =>
    DateFormat('yyyyMMdd').format(DateTime(d.year, d.month, d.day));
String prettyDate(DateTime d) => DateFormat('EEE, MMM d, yyyy').format(d);
DateTime parseKey(String k) => DateTime.parse(
    "${k.substring(0, 4)}-${k.substring(4, 6)}-${k.substring(6, 8)}");

// ===== Today Screen =====
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  final store = BlinkStore();
  Map<String, DayPack> _days = {};
  late DateTime _today;
  int _streak = 0;
  bool _loading = true;
  late String _quote;

  final _quotes = [
    "Focus on less, but better.",
    "Small steps daily lead to massive results.",
    "Discipline beats motivation.",
    "What you finish today compounds tomorrow.",
    "Three tasks a day keep chaos away.",
  ];

  @override
  void initState() {
    super.initState();
    _today = DateTime.now();
    _quote = _quotes[Random().nextInt(_quotes.length)];
    _init();
  }

  Future<void> _init() async {
    _days = await store.loadAllDays();
    _streak = await store.loadStreak();
    final key = dateKey(_today);
    _days.putIfAbsent(key, () => DayPack(yyyymmdd: key, tasks: []));
    setState(() => _loading = false);
  }

  DayPack get _todayPack => _days[dateKey(_today)]!;

  Future<void> _persist() => store.saveAllDays(_days);

  Future<void> _addTask() async {
    if (_todayPack.tasks.length >= 3) {
      _snack("Only 3 tasks per day — stay focused!");
      return;
    }
    final title = await _promptText(context,
        title: 'New Task', hint: 'What matters most today?');
    if (title == null || title.trim().isEmpty) return;
    setState(() => _todayPack.tasks.add(Task(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        title: title.trim())));
    await _persist();
  }

  Future<void> _editTask(Task t) async {
    final title = await _promptText(context,
        title: 'Edit Task', initial: t.title);
    if (title == null || title.trim().isEmpty) return;
    setState(() => t.title = title.trim());
    await _persist();
  }

  Future<void> _toggleDone(Task t) async {
    setState(() => t.done = !t.done);
    await _persist();
    await _checkStreakIfCompletedAll();
  }

  Future<void> _checkStreakIfCompletedAll() async {
    if (_todayPack.tasks.isEmpty) return;
    if (!_todayPack.tasks.every((t) => t.done)) return;

    final todayK = _todayPack.yyyymmdd;
    final last = await store.loadLastDoneDate();

    if (last == null) {
      _streak = 1;
    } else {
      final lastDate = parseKey(last);
      final yesterday = _today.subtract(const Duration(days: 1));
      _streak = dateKey(lastDate) == dateKey(yesterday) ? _streak + 1 : 1;
    }

    await store.saveStreak(_streak);
    await store.saveLastDoneDate(todayK);

    if (mounted) {
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('🔥 All Done!'),
          content: Text('You nailed all 3 tasks.\nCurrent streak: $_streak days'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Nice!'),
            ),
          ],
        ),
      );
    }
  }

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final tasks = _todayPack.tasks;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ThreeTasks'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => HistoryScreen(days: _days, streak: _streak)),
              );
              setState(() {});
            },
          ),
        ],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 400),
        child: ListView(
          key: ValueKey(tasks.length),
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Text(prettyDate(_today),
                    style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                _StreakChip(streak: _streak),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  Theme.of(context).colorScheme.secondaryContainer,
                  Theme.of(context).colorScheme.surfaceVariant
                ]),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(_quote,
                  style: Theme.of(context)
                      .textTheme
                      .bodyLarge
                      ?.copyWith(fontStyle: FontStyle.italic)),
            ),
            const SizedBox(height: 20),
            ...tasks.map(
              (t) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: Card(
                  key: ValueKey(t.id),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  child: ListTile(
                    leading: Checkbox(
                      value: t.done,
                      onChanged: (_) => _toggleDone(t),
                    ),
                    title: Text(
                      t.title,
                      style: TextStyle(
                        decoration:
                            t.done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) async {
                        if (v == 'edit') await _editTask(t);
                        if (v == 'delete') {
                          setState(() => tasks.remove(t));
                          await _persist();
                        }
                      },
                      itemBuilder: (c) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (tasks.length < 3)
              ListTile(
                leading: const Icon(Icons.add_circle_outline),
                title: const Text('Add a task'),
                onTap: _addTask,
              ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: tasks.length >= 3 ? null : _addTask,
        icon: const Icon(Icons.add),
        label: Text('Add (${tasks.length}/3)'),
      ),
    );
  }
}

// ===== Reusable Widgets =====
class _StreakChip extends StatelessWidget {
  final int streak;
  const _StreakChip({required this.streak});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: streak > 0
            ? Colors.orangeAccent.withOpacity(0.2)
            : Theme.of(context).colorScheme.surfaceVariant,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.local_fire_department, size: 18, color: Colors.orange),
          const SizedBox(width: 4),
          Text('Streak: $streak',
              style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class HistoryScreen extends StatelessWidget {
  final Map<String, DayPack> days;
  final int streak;
  const HistoryScreen({super.key, required this.days, required this.streak});

  @override
  Widget build(BuildContext context) {
    final sorted = days.values.toList()
      ..sort((a, b) => b.yyyymmdd.compareTo(a.yyyymmdd));
    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: ListView.builder(
        itemCount: sorted.length,
        itemBuilder: (context, index) {
          final pack = sorted[index];
          final date = parseKey(pack.yyyymmdd);
          final done = pack.tasks.where((t) => t.done).length;
          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: ExpansionTile(
              title: Row(
                children: [
                  Text(prettyDate(date)),
                  const Spacer(),
                  Text("$done / ${pack.tasks.length} done",
                      style: const TextStyle(fontWeight: FontWeight.w500))
                ],
              ),
              children: pack.tasks.isEmpty
                  ? [const ListTile(title: Text('No tasks'))]
                  : pack.tasks
                      .map((t) => ListTile(
                            leading: Icon(
                              t.done
                                  ? Icons.check_circle
                                  : Icons.radio_button_unchecked,
                              color: t.done
                                  ? Colors.green
                                  : Colors.grey,
                            ),
                            title: Text(t.title),
                          ))
                      .toList(),
            ),
          );
        },
      ),
    );
  }
}

// ===== Prompt Helper =====
Future<String?> _promptText(BuildContext context,
    {required String title, String? hint, String? initial}) async {
  final ctrl = TextEditingController(text: initial ?? '');
  return showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        decoration: InputDecoration(hintText: hint ?? ''),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, ctrl.text), child: const Text('Save')),
      ],
    ),
  );
}

