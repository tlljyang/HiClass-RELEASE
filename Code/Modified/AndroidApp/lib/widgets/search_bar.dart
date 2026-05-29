import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/course.dart';
import '../providers/course_provider.dart';

class CourseSearchBar extends ConsumerStatefulWidget {
  final void Function(Course)? onSelected;
  final void Function(String)? onSubmitted;

  const CourseSearchBar({super.key, this.onSelected, this.onSubmitted});

  @override
  ConsumerState<CourseSearchBar> createState() => _CourseSearchBarState();
}

class _CourseSearchBarState extends ConsumerState<CourseSearchBar> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  List<Course> _suggestions = [];
  bool _showSuggestions = false;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onChanged(String query) {
    ref.read(searchQueryProvider.notifier).state = query;
    final courses = ref.read(preloadedCoursesProvider).when(
          data: (c) => c,
          loading: () => <Course>[],
          error: (_, _) => <Course>[],
        );
    if (query.isEmpty) {
      setState(() => _suggestions = []);
      return;
    }
    final q = query.toLowerCase();
    setState(() {
      _suggestions = courses
          .where((c) =>
              c.code.toLowerCase().contains(q) ||
              c.title.toLowerCase().contains(q) ||
              c.instructor.toLowerCase().contains(q) ||
              c.classroom.toLowerCase().contains(q))
          .take(10)
          .toList();
      _showSuggestions = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextField(
          controller: _controller,
          focusNode: _focusNode,
          decoration: InputDecoration(
            hintText: 'Search courses...',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _controller.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _controller.clear();
                      _onChanged('');
                    },
                  )
                : null,
          ),
          onChanged: _onChanged,
          onSubmitted: (v) {
            setState(() => _showSuggestions = false);
            widget.onSubmitted?.call(v);
          },
        ),
        if (_showSuggestions && _suggestions.isNotEmpty)
          Container(
            constraints: const BoxConstraints(maxHeight: 240),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(4),
            ),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: _suggestions.length,
              itemBuilder: (context, index) {
                final c = _suggestions[index];
                return ListTile(
                  dense: true,
                  title: Text('${c.code} - ${c.title}'),
                  subtitle: Text('${c.instructor} | ${c.timeDisplay}'),
                  onTap: () {
                    _controller.text = '${c.code} ${c.section} - ${c.title}';
                    setState(() => _showSuggestions = false);
                    widget.onSelected?.call(c);
                  },
                );
              },
            ),
          ),
      ],
    );
  }
}
