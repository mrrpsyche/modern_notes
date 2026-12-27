import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const NotesApp());

const accent = Color(0xFF8B7CFF);
const files = MethodChannel('modern_notes/files');

const noteColors = [
  Color(0xFF2A2D3E),
  Color(0xFF3B2F4A),
  Color(0xFF1F3A3D),
  Color(0xFF3F2E2E),
  Color(0xFF2E3A2F),
  Color(0xFF3A3524),
];

Future<bool> confirm(BuildContext context, String title, String yes,
    [String no = 'Cancel']) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(no),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return ok == true;
}

class Note {
  final String id;
  final String title;
  final String body;
  final int colorIndex;
  final bool pinned;
  final DateTime updated;
  bool deleted;

  Note({
    required this.id,
    required this.title,
    required this.body,
    required this.colorIndex,
    required this.pinned,
    required this.updated,
    this.deleted = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'colorIndex': colorIndex,
        'pinned': pinned,
        'updated': updated.toIso8601String(),
        'deleted': deleted,
      };

  factory Note.fromJson(Map<String, dynamic> j) => Note(
        id: j['id'],
        title: j['title'],
        body: j['body'],
        colorIndex: j['colorIndex'],
        pinned: j['pinned'] ?? false,
        updated: DateTime.parse(j['updated']),
        deleted: j['deleted'] ?? false,
      );
}

class NotesApp extends StatelessWidget {
  const NotesApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'My Notes',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        fontFamily: 'Poppins',
        scaffoldBackgroundColor: const Color(0xFF12131A),
        colorScheme: const ColorScheme.dark(
          primary: accent,
          surface: Color(0xFF1A1B25),
        ),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Note> notes = [];
  String query = '';
  bool listView = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final list = jsonDecode(prefs.getString('notes') ?? '[]') as List;
    setState(() {
      listView = prefs.getBool('listView') ?? false;
      notes = list.map((e) => Note.fromJson(e)).toList();
      _sort();
    });
  }

  void _sort() => notes.sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        return b.updated.compareTo(a.updated);
      });

  String _encode() => jsonEncode(notes.map((n) => n.toJson()).toList());

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('notes', _encode());
  }

  void _update(VoidCallback change) {
    setState(() {
      change();
      _sort();
    });
    _save();
  }

  void _message(String text, {SnackBarAction? action}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(content: Text(text), action: action, persist: false),
    );
  }

  Future<void> _toggleView() async {
    setState(() => listView = !listView);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('listView', listView);
  }

  void _trash(Note note) {
    _update(() => note.deleted = true);
    _message(
      'Moved to Trash',
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () => _update(() => note.deleted = false),
      ),
    );
  }

  Future<void> _openTrash() async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            TrashPage(notes: notes, onChanged: () => _update(() {})),
      ),
    );
  }

  Future<void> _saveBackup() async {
    try {
      final saved = await files.invokeMethod<String>('save', _encode());
      if (mounted && saved != null) _message('Backup saved');
    } on PlatformException {
      if (mounted) _message('Could not save the backup');
    }
  }

  Future<void> _restoreFile() async {
    try {
      final text = await files.invokeMethod<String>('open');
      if (mounted && text != null) _restore(text);
    } on PlatformException {
      if (mounted) _message('Could not read that file');
    }
  }

  Future<void> _restoreClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (mounted) _restore(data?.text ?? '');
  }

  void _restore(String text) {
    try {
      final list = jsonDecode(text) as List;
      final restored = list.map((e) => Note.fromJson(e)).toList();
      _update(() {
        for (final note in restored) {
          final i = notes.indexWhere((n) => n.id == note.id);
          if (i < 0) {
            notes.add(note);
          } else if (notes[i].deleted) {
            notes[i] = note;
          }
        }
      });
      _message('Notes restored');
    } catch (_) {
      _message('That is not a notes backup');
    }
  }

  Future<void> _openEditor([Note? note]) async {
    final result = await Navigator.of(context).push<Note?>(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (_, __, ___) => EditorPage(note: note),
        transitionsBuilder: (_, anim, __, child) {
          final curved =
              CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.06), end: Offset.zero)
                  .animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
    if (result == null) return;
    _update(() {
      notes.removeWhere((n) => n.id == result.id);
      notes.add(result);
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = query.toLowerCase();
    final active = notes.where((n) => !n.deleted).toList();
    final shown = active
        .where((n) =>
            n.title.toLowerCase().contains(q) ||
            n.body.toLowerCase().contains(q))
        .toList();

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('My Notes',
                        style: TextStyle(
                            fontSize: 30, fontWeight: FontWeight.w700)),
                  ),
                  IconButton(
                    tooltip: listView ? 'Grid view' : 'List view',
                    icon: Icon(listView
                        ? Icons.grid_view_rounded
                        : Icons.view_agenda_rounded),
                    onPressed: _toggleView,
                  ),
                  PopupMenuButton<VoidCallback>(
                    onSelected: (action) => action(),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                          value: _saveBackup,
                          child: const Text('Save backup file')),
                      PopupMenuItem(
                          value: _restoreFile,
                          child: const Text('Restore from file')),
                      PopupMenuItem(
                          value: _restoreClipboard,
                          child: const Text('Restore from clipboard')),
                      PopupMenuItem(
                          value: _openTrash, child: const Text('Trash')),
                    ],
                  ),
                ],
              ),
              Text('${active.length} notes',
                  style: const TextStyle(color: Colors.white54)),
              const SizedBox(height: 18),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2030),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: TextField(
                  onChanged: (v) => setState(() => query = v),
                  decoration: const InputDecoration(
                    hintText: 'Search notes...',
                    prefixIcon: Icon(Icons.search_rounded),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Expanded(
                child: shown.isEmpty
                    ? const Center(
                        child: Text('No notes to show',
                            style: TextStyle(color: Colors.white38)),
                      )
                    : listView
                        ? ListView.separated(
                            padding: const EdgeInsets.only(bottom: 90),
                            itemCount: shown.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 12),
                            itemBuilder: (_, i) => SizedBox(
                                height: 130, child: _card(shown[i])),
                          )
                        : GridView.builder(
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.only(bottom: 90),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisSpacing: 14,
                              crossAxisSpacing: 14,
                              childAspectRatio: 0.85,
                            ),
                            itemCount: shown.length,
                            itemBuilder: (_, i) => _card(shown[i]),
                          ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        backgroundColor: accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New note'),
      ),
    );
  }

  Widget _card(Note n) {
    return GestureDetector(
      onTap: () => _openEditor(n),
      onLongPress: () => _trash(n),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: noteColors[n.colorIndex % noteColors.length],
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    n.title.isEmpty ? 'Untitled' : n.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w600),
                  ),
                ),
                if (n.pinned)
                  const Icon(Icons.push_pin_rounded, size: 16, color: accent),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Text(
                n.body,
                overflow: TextOverflow.fade,
                style: const TextStyle(color: Colors.white70, height: 1.4),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TrashPage extends StatefulWidget {
  final List<Note> notes;
  final VoidCallback onChanged;
  const TrashPage({super.key, required this.notes, required this.onChanged});

  @override
  State<TrashPage> createState() => _TrashPageState();
}

class _TrashPageState extends State<TrashPage> {
  void _restore(Note note) {
    setState(() => note.deleted = false);
    widget.onChanged();
  }

  Future<void> _deleteForever(Note note) async {
    final ok = await confirm(context, 'Delete forever?', 'Delete');
    if (!ok || !mounted) return;
    setState(() => widget.notes.remove(note));
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final deleted = widget.notes.where((n) => n.deleted).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Trash')),
      body: deleted.isEmpty
          ? const Center(child: Text('Trash is empty'))
          : ListView(
              children: [
                for (final n in deleted)
                  ListTile(
                    title: Text(n.title.isEmpty ? 'Untitled' : n.title),
                    subtitle: Text(n.body,
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Restore',
                          icon: const Icon(Icons.restore_rounded),
                          onPressed: () => _restore(n),
                        ),
                        IconButton(
                          tooltip: 'Delete forever',
                          icon: const Icon(Icons.delete_forever_rounded),
                          onPressed: () => _deleteForever(n),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class EditorPage extends StatefulWidget {
  final Note? note;
  const EditorPage({super.key, this.note});

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  late final TextEditingController title;
  late final TextEditingController body;
  late int colorIndex;
  late bool pinned;
  double fontSize = 16;

  @override
  void initState() {
    super.initState();
    title = TextEditingController(text: widget.note?.title ?? '');
    body = TextEditingController(text: widget.note?.body ?? '');
    colorIndex = widget.note?.colorIndex ?? 0;
    pinned = widget.note?.pinned ?? false;
    _loadFontSize();
  }

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    super.dispose();
  }

  Future<void> _loadFontSize() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => fontSize = prefs.getDouble('fontSize') ?? 16);
  }

  Future<void> _nextFontSize() async {
    const sizes = [14.0, 16.0, 19.0, 22.0];
    setState(() {
      fontSize = sizes[(sizes.indexOf(fontSize) + 1) % sizes.length];
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('fontSize', fontSize);
  }

  Note? _result() {
    final empty = title.text.trim().isEmpty && body.text.trim().isEmpty;
    if (widget.note == null && empty) return null;
    return Note(
      id: widget.note?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: title.text,
      body: body.text,
      colorIndex: colorIndex,
      pinned: pinned,
      updated: DateTime.now(),
    );
  }

  bool get _changed =>
      title.text != (widget.note?.title ?? '') ||
      body.text != (widget.note?.body ?? '') ||
      colorIndex != (widget.note?.colorIndex ?? 0) ||
      pinned != (widget.note?.pinned ?? false);

  Future<void> _leave() async {
    if (_changed &&
        !await confirm(
            context, 'Discard changes?', 'Discard', 'Keep editing')) {
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _share() async {
    final text = [title.text, body.text]
        .where((t) => t.trim().isNotEmpty)
        .join('\n\n');
    if (text.isEmpty) return;
    await files.invokeMethod('share', text);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        color: noteColors[colorIndex % noteColors.length],
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded),
              onPressed: _leave,
            ),
            actions: [
              TextButton.icon(
                onPressed: () => Navigator.of(context).pop(_result()),
                icon: const Icon(Icons.check_rounded),
                label: const Text('Save'),
              ),
              IconButton(
                tooltip: 'Share',
                icon: const Icon(Icons.share_rounded),
                onPressed: _share,
              ),
              IconButton(
                tooltip: 'Text size',
                icon: const Icon(Icons.format_size_rounded),
                onPressed: _nextFontSize,
              ),
              IconButton(
                tooltip: 'Pin note',
                icon: Icon(
                    pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined),
                onPressed: () => setState(() => pinned = !pinned),
              ),
            ],
          ),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Column(
                children: [
                  TextField(
                    controller: title,
                    style: const TextStyle(
                        fontSize: 26, fontWeight: FontWeight.w700),
                    decoration: const InputDecoration(
                      hintText: 'Title',
                      border: InputBorder.none,
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: body,
                      maxLines: null,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      style: TextStyle(fontSize: fontSize, height: 1.6),
                      decoration: const InputDecoration(
                        hintText: 'Start writing...',
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 64,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: noteColors.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 12),
                      itemBuilder: (_, i) => GestureDetector(
                        onTap: () => setState(() => colorIndex = i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 38,
                          margin: const EdgeInsets.symmetric(vertical: 13),
                          decoration: BoxDecoration(
                            color: noteColors[i],
                            shape: BoxShape.circle,
                            border: Border.all(
                              color:
                                  colorIndex == i ? accent : Colors.white24,
                              width: colorIndex == i ? 3 : 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
