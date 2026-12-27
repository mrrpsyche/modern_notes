import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const NotesApp());

const accent = Color(0xFF8B7CFF);

const noteColors = [
  Color(0xFF2A2D3E),
  Color(0xFF3B2F4A),
  Color(0xFF1F3A3D),
  Color(0xFF3F2E2E),
  Color(0xFF2E3A2F),
  Color(0xFF3A3524),
];

class Note {
  final String id;
  final String title;
  final String body;
  final int colorIndex;
  final DateTime updated;

  Note({
    required this.id,
    required this.title,
    required this.body,
    required this.colorIndex,
    required this.updated,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'colorIndex': colorIndex,
        'updated': updated.toIso8601String(),
      };

  factory Note.fromJson(Map<String, dynamic> j) => Note(
        id: j['id'],
        title: j['title'],
        body: j['body'],
        colorIndex: j['colorIndex'],
        updated: DateTime.parse(j['updated']),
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
        scaffoldBackgroundColor: const Color(0xFF12131A),
        colorScheme: const ColorScheme.dark(
          primary: accent,
          surface: Color(0xFF1A1B25),
        ),
        textTheme: GoogleFonts.poppinsTextTheme(ThemeData.dark().textTheme),
        useMaterial3: true,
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('notes');
    if (raw == null) return;
    final list = jsonDecode(raw) as List;
    setState(() {
      notes = list.map((e) => Note.fromJson(e)).toList();
      _sort();
    });
  }

  void _sort() => notes.sort((a, b) => b.updated.compareTo(a.updated));

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'notes', jsonEncode(notes.map((n) => n.toJson()).toList()));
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
    setState(() {
      final i = notes.indexWhere((n) => n.id == result.id);
      if (i >= 0) {
        notes[i] = result;
      } else {
        notes.add(result);
      }
      _sort();
    });
    _save();
  }

  Future<void> _confirmDelete(Note note) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete note?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => notes.removeWhere((n) => n.id == note.id));
    _save();
  }

  @override
  Widget build(BuildContext context) {
    final q = query.toLowerCase();
    final shown = notes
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
              Text('My Notes',
                  style: GoogleFonts.poppins(
                      fontSize: 32, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('${notes.length} notes',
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
      onLongPress: () => _confirmDelete(n),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: noteColors[n.colorIndex % noteColors.length],
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              n.title.isEmpty ? 'Untitled' : n.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                  fontSize: 17, fontWeight: FontWeight.w600),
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

  @override
  void initState() {
    super.initState();
    title = TextEditingController(text: widget.note?.title ?? '');
    body = TextEditingController(text: widget.note?.body ?? '');
    colorIndex = widget.note?.colorIndex ?? 0;
  }

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    super.dispose();
  }

  Note? _result() {
    final empty = title.text.trim().isEmpty && body.text.trim().isEmpty;
    if (widget.note == null && empty) return null;
    return Note(
      id: widget.note?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: title.text,
      body: body.text,
      colorIndex: colorIndex,
      updated: DateTime.now(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_result());
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        color: noteColors[colorIndex],
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded),
              onPressed: () => Navigator.of(context).pop(_result()),
            ),
          ),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Column(
                children: [
                  TextField(
                    controller: title,
                    style: GoogleFonts.poppins(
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
                      style: GoogleFonts.poppins(fontSize: 16, height: 1.6),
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