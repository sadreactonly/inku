import 'dart:async';
import 'package:ink_ui/ink.dart';
import 'bridge.dart';
import 'reader.dart';

Widget bar(List<Widget> children) => Row(
  mainAxisSize: MainAxisSize.max,
  mainAxisAlignment: MainAxisAlignment.spaceBetween,
  children: children,
);
Widget action(String label, void Function()? fn, {bool primary = false}) =>
    fn == null
    ? Text(label, style: const TextStyle(fontSize: 39, color: 155))
    : Button(onPressed: fn, filled: primary, child: Text(label, fontSize: 40));

class Inbox extends StatefulWidget {
  const Inbox(this.request, {super.key});
  final Request request;
  @override
  State<Inbox> createState() => _Inbox();
}

class _Inbox extends State<Inbox> {
  final search = TextEditingController();
  List<Json> threads = [];
  List<String> cursors = [''];
  String next = '', query = '', info = 'Connecting...';
  bool busy = false;
  @override
  void initState() {
    scheduleMicrotask(() => load([''], ''));
  }

  @override
  void dispose() {
    search.dispose();
  }

  Future<void> load(List<String> trail, String term) async {
    if (!mounted || busy) return;
    setState(() {
      busy = true;
      info = 'Connecting...';
    });
    try {
      final data = await widget.request({
        'action': 'list',
        'query': term,
        if (trail.last != '') 'cursor': trail.last,
      });
      if (!mounted) return;
      final items = List<Json>.from(data['threads']);
      setState(() {
        threads = items;
        query = term;
        next = data['cursor'] ?? '';
        cursors = trail;
        info = items.isEmpty
            ? 'No conversations found'
            : term.isEmpty
            ? 'Recent conversations'
            : 'Results for “$term”';
      });
    } catch (e) {
      if (mounted)
        setState(
          () => info = e is BridgeError
              ? e.message
              : 'Unexpected bridge response.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    title: 'InkCodex',
    body: Padding(
      padding: EdgeInsets.all(48),
      child: Column(
        spacing: 24,
        children: [
          bar([
            Expanded(
              child: TextField(
                controller: search,
                hintText: 'Search conversations',
                enabled: !busy,
                maxLength: 160,
                onSubmitted: (v) => load([''], v.trim()),
              ),
            ),
            const SizedBox(width: 20),
            action(
              'Refresh',
              busy ? null : () => load([''], search.text.trim()),
            ),
          ]),
          Text(info, fontSize: 38),
          Expanded(
            child: Column(
              spacing: 12,
              children: [
                for (final thread in threads)
                  GestureDetector(
                    onTap: () {
                      if (!busy)
                        Navigator.of(
                          context,
                        ).push(Chat(widget.request, thread));
                    },
                    child: Container(
                      width: 1176,
                      height: 170,
                      padding: EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 6,
                        children: [
                          const Divider(),
                          Text(
                            thread['project'] ?? '',
                            fontSize: 32,
                            textAlign: TextAlign.left,
                          ),
                          Text(
                            thread['title'] ?? 'Untitled',
                            fontSize: 46,
                            textAlign: TextAlign.left,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          bar([
            action(
              'Previous',
              busy || cursors.length == 1
                  ? null
                  : () => load(cursors.sublist(0, cursors.length - 1), query),
            ),
            Text('Page ${cursors.length}', fontSize: 36),
            action(
              'Next',
              busy || next.isEmpty
                  ? null
                  : () => load([...cursors, next], query),
            ),
          ]),
        ],
      ),
    ),
  );
}

class Chat extends StatefulWidget {
  const Chat(this.request, this.thread, {super.key});
  final Request request;
  final Json thread;
  @override
  State<Chat> createState() => _Chat();
}

class _Chat extends State<Chat> {
  final draft = TextEditingController();
  Timer? timer;
  int polls = 0;
  List<List<Line>> pages = [];
  List<String> trail = [''];
  int page = 0;
  String older = '', last = '', info = 'Loading...', waiting = '';
  bool busy = false, ready = false;
  @override
  void initState() {
    scheduleMicrotask(() => read(['']));
  }

  @override
  void dispose() {
    timer?.cancel();
    draft.dispose();
  }

  Future<void> read(
    List<String> target, {
    bool fromNewer = false,
    bool poll = false,
    bool fromOlder = false,
  }) async {
    if (!mounted || busy) return;
    timer?.cancel();
    busy = true;
    if (!poll) polls = 0;
    if (!poll)
      setState(() {
        ready = false;
        info = 'Loading...';
      });
    try {
      final data = await widget.request({
        'action': 'read',
        'format': 'messages',
        'id': widget.thread['id'],
        if (target.last != '') 'cursor': target.last,
      });
      if (!mounted) return;
      final latest = target.length == 1;
      final id = data['last'] as String;
      final pending =
          latest &&
          (data['status'] == 'inProgress' ||
              (waiting.isNotEmpty && waiting != id));
      if (pending) {
        if (++polls > 75) {
          waiting = '';
          throw const BridgeError('Automatic checks paused. Tap Latest.');
        }
        timer = Timer(const Duration(seconds: 4), () => read([''], poll: true));
        if (poll) return;
      } else if (latest) {
        waiting = '';
      }
      final messages =
          data['messages'] as List? ??
          [
            {'role': 'assistant', 'text': data['text'] ?? ''},
          ];
      final view = paginate(messages);
      setState(() {
        pages = view;
        trail = target;
        older = data['cursor'] ?? '';
        page = view.isEmpty
            ? 0
            : fromNewer
            ? view.length - 1
            : latest && !fromOlder
            ? view.lastIndexWhere((p) => !p.first.text.endsWith('continued'))
            : 0;
        if (latest) last = id;
        ready = latest && !pending;
        info = pending
            ? 'Waiting for Codex...'
            : data['status'] == 'failed'
            ? 'Turn failed'
            : view.isEmpty
            ? 'No messages yet'
            : latest
            ? 'Read-only session'
            : 'Earlier messages';
      });
    } catch (e) {
      if (mounted)
        setState(() {
          ready = false;
          info = e is BridgeError ? e.message : 'Unexpected bridge response.';
        });
    } finally {
      busy = false;
    }
  }

  Future<void> send() async {
    final text = draft.text.trim();
    if (!ready || busy) return;
    if (text.isEmpty) {
      setState(() => info = 'Type a message first.');
      return;
    }
    if (text.length > 8000) {
      setState(() => info = 'Shorten your message.');
      return;
    }
    setState(() {
      busy = true;
      ready = false;
      info = 'Sending...';
    });
    try {
      final result = await widget.request({
        'action': 'send',
        'id': widget.thread['id'],
        'last': last,
        'nonce': nonce(),
        'text': text,
      });
      if (!mounted) return;
      waiting = result['turn'] as String;
      draft.clear();
      busy = false;
      await read(['']);
    } catch (e) {
      if (mounted)
        setState(() {
          busy = false;
          info = e is BridgeError ? e.message : 'Check latest before retrying.';
        });
    }
  }

  void move(int delta) {
    if (busy) return;
    final index = page + delta;
    if (index >= 0 && index < pages.length) {
      setState(() => page = index);
    } else if (delta < 0 && older.isNotEmpty) {
      read([...trail, older], fromNewer: true);
    } else if (delta > 0 && trail.length > 1) {
      read(trail.sublist(0, trail.length - 1), fromOlder: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    title: 'InkCodex',
    body: Padding(
      padding: EdgeInsets.all(40),
      child: Column(
        spacing: 18,
        children: [
          bar([
            action(
              'Start',
              pages.isEmpty ? null : () => setState(() => page = 0),
            ),
            Expanded(child: Text(widget.thread['title'], fontSize: 40)),
            action('Latest', () => read([''])),
          ]),
          Expanded(
            child: Column(
              children: [
                if (pages.isNotEmpty)
                  for (final line in pages[page]) renderLine(line),
              ],
            ),
          ),
          Text(info, fontSize: 35),
          bar([
            action(
              'Older',
              page > 0 || older.isNotEmpty ? () => move(-1) : null,
            ),
            Text(
              pages.isEmpty ? '—' : '${page + 1} / ${pages.length}',
              fontSize: 36,
            ),
            action(
              'Newer',
              page + 1 < pages.length || trail.length > 1
                  ? () => move(1)
                  : null,
            ),
          ]),
          bar([
            Expanded(
              child: TextField(
                controller: draft,
                hintText: 'Ask Codex',
                maxLength: 8000,
                enabled: ready,
              ),
            ),
            const SizedBox(width: 20),
            action('Send', ready ? send : null, primary: true),
          ]),
        ],
      ),
    ),
  );
}
