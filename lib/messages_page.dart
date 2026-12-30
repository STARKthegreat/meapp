import 'package:material_ui/material_ui.dart';

import 'user_data.dart';

/// Words the user leaves for the days when they don't feel like it.
class MessagesPage extends StatefulWidget {
  final UserData data;

  const MessagesPage({super.key, required this.data});

  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage> {
  final _text = TextEditingController();
  late final Stream<List<Message>> _messages = widget.data.messages();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _add() {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    _text.clear();
    widget.data.addMessage(text).catchError(_showError);
  }

  void _showError(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Something went wrong: $error')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Messages to myself')),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<Message>>(
              stream: _messages,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('Error: ${snapshot.error}'));
                }
                final messages = snapshot.data;
                if (messages == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (messages.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Write to yourself while you\'re motivated. '
                        'Why did you start?',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                return ListView(
                  children: [
                    for (final message in messages)
                      ListTile(
                        key: ValueKey(message.id),
                        title: Text(message.text),
                        trailing: IconButton(
                          tooltip: 'Delete message',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => widget.data
                              .deleteMessage(message.id)
                              .catchError(_showError),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _text,
                      maxLength: 300,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'New message',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: _add, child: const Text('Add')),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
