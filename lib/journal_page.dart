import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'user_data.dart';

void openJournalEntry(BuildContext context, UserData data, String day) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => JournalEntryPage(data: data, day: day),
    ),
  );
}

/// Past journal entries, newest first.
class JournalPage extends StatefulWidget {
  final UserData data;
  final VoidCallback onWrite;

  const JournalPage({super.key, required this.data, required this.onWrite});

  @override
  State<JournalPage> createState() => _JournalPageState();
}

class _JournalPageState extends State<JournalPage> {
  static const _pageSize = 30;

  int _limit = _pageSize;
  late Stream<List<JournalEntry>> _entries = widget.data.entries(_limit);

  void _showOlder() => setState(() {
    _limit += _pageSize;
    _entries = widget.data.entries(_limit);
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: const Text('Journal'),
      ),
      body: StreamBuilder<List<JournalEntry>>(
        stream: _entries,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          final entries = snapshot.data;
          if (entries == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: widget.onWrite,
                  child: const Text('Write today'),
                ),
              ),
              if (entries.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Your entries will show up here.',
                    textAlign: TextAlign.center,
                  ),
                ),
              for (final entry in entries)
                ListTile(
                  key: ValueKey(entry.day),
                  title: Text(_formatDay(context, entry.day)),
                  subtitle: Text(
                    entry.text.values.firstWhere(
                      (text) => text.trim().isNotEmpty,
                      orElse: () => 'Empty',
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () =>
                      openJournalEntry(context, widget.data, entry.day),
                ),
              if (entries.length == _limit)
                TextButton(
                  onPressed: _showOlder,
                  child: const Text('Show older entries'),
                ),
            ],
          );
        },
      ),
    );
  }
}

String _formatDay(BuildContext context, String day) =>
    MaterialLocalizations.of(context).formatMediumDate(DateTime.parse(day));

/// Writes one day's entry, saving as the user types.
class JournalEntryPage extends StatefulWidget {
  final UserData data;
  final String day;

  const JournalEntryPage({super.key, required this.data, required this.day});

  @override
  State<JournalEntryPage> createState() => _JournalEntryPageState();
}

class _JournalEntryPageState extends State<JournalEntryPage> {
  static const _saveDelay = Duration(seconds: 1);

  final _controllers = {
    for (final section in journalSections) section.key: TextEditingController(),
  };
  late final AppLifecycleListener _lifecycle;
  late ScaffoldMessengerState _messenger;

  /// The text last handed to Firestore, or null until the entry has loaded.
  Map<String, String>? _saved;
  Object? _loadError;
  Timer? _saveTimer;

  @override
  void initState() {
    super.initState();
    // Android may close the app without warning once it is in the background.
    _lifecycle = AppLifecycleListener(onInactive: _save);
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.of(context);
  }

  @override
  void dispose() {
    _save();
    _lifecycle.dispose();
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final entry = await widget.data.entry(widget.day);
      if (!mounted) return;
      setState(() {
        _saved = {...entry.text};
        entry.text.forEach((key, text) => _controllers[key]!.text = text);
      });
    } catch (error) {
      if (mounted) setState(() => _loadError = error);
    }
  }

  void _saveSoon() {
    _saveTimer?.cancel();
    _saveTimer = Timer(_saveDelay, _save);
  }

  void _save() {
    _saveTimer?.cancel();
    final saved = _saved;
    if (saved == null) return;
    final changed = {
      for (final MapEntry(:key, value: controller) in _controllers.entries)
        if (controller.text != saved[key]) key: controller.text,
    };
    if (changed.isEmpty) return;
    final before = {for (final key in changed.keys) key: saved[key]!};
    saved.addAll(changed);
    widget.data.saveEntry(widget.day, changed).catchError((Object error) {
      // Mark the sections unsaved again, so the next save retries them.
      saved.addAll(before);
      _messenger.showSnackBar(
        SnackBar(content: Text('Your entry was not saved: $error')),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_formatDay(context, widget.day)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loadError != null) {
      return Center(child: Text('Error: $_loadError'));
    }
    if (_saved == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          for (final section in journalSections)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: TextField(
                controller: _controllers[section.key],
                onChanged: (_) => _saveSoon(),
                minLines: 2,
                maxLines: null,
                maxLength: 5000,
                buildCounter: (
                  _, {
                  required currentLength,
                  required isFocused,
                  maxLength,
                }) => null,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: section.label,
                  hintText: section.hint,
                  alignLabelWithHint: true,
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
