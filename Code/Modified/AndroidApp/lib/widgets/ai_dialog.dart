import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/course.dart';
import '../providers/ai_provider.dart';
import '../providers/course_provider.dart';
import '../theme/colors.dart';

class AiDialog extends ConsumerStatefulWidget {
  const AiDialog({super.key});

  @override
  ConsumerState<AiDialog> createState() => _AiDialogState();
}

class _AiDialogState extends ConsumerState<AiDialog> {
  AiQueryType? _selectedType;
  String? _selectedIdentifier;
  String? _selectedExtra;

  @override
  Widget build(BuildContext context) {
    if (_selectedType == null) {
      return _buildTypeSelection(context);
    }
    if (_selectedIdentifier == null) {
      return _buildNameSelection(context);
    }
    return _buildResult(context);
  }

  Widget _buildTypeSelection(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: AppColors.aiGradient),
              borderRadius: BorderRadius.circular(5),
            ),
            child: const Icon(Icons.auto_awesome, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 10),
          const Text('ASK AI'),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('What would you like to know about?', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.lightText)),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => setState(() => _selectedType = AiQueryType.teacher),
                  icon: const Icon(Icons.person),
                  label: const Text('Teacher'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => setState(() => _selectedType = AiQueryType.course),
                  icon: const Icon(Icons.book),
                  label: const Text('Course'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  Widget _buildNameSelection(BuildContext context) {
    final courses = ref.read(preloadedCoursesProvider).when(
          data: (c) => c,
          loading: () => <Course>[],
          error: (_, _) => <Course>[],
        );

    final isTeacher = _selectedType == AiQueryType.teacher;
    final items = isTeacher
        ? courses.map((c) => c.instructor).where((n) => n.isNotEmpty).toSet().toList()
        : courses.map((c) => '${c.code}|${c.title}').toSet().toList();

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      title: Text(isTeacher ? 'Select Teacher' : 'Select Course'),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            final displayName = isTeacher ? item : item.split('|').join(' - ');
            return ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
              title: Text(displayName),
              onTap: () {
                if (isTeacher) {
                  _selectedIdentifier = item;
                  _selectedExtra = courses
                      .where((c) => c.instructor == item)
                      .map((c) => '${c.code} ${c.title}')
                      .join(', ');
                } else {
                  final parts = item.split('|');
                  _selectedIdentifier = parts[0];
                  _selectedExtra = parts.length > 1 ? parts[1] : '';
                }
                setState(() {});
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => setState(() => _selectedType = null),
          child: const Text('Back'),
        ),
      ],
    );
  }

  Widget _buildResult(BuildContext context) {
    final query = AiQuery(
      type: _selectedType!,
      identifier: _selectedIdentifier!,
      extra: _selectedExtra,
    );
    final responseAsync = ref.watch(aiResponseProvider(query));

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: AppColors.aiGradient),
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Icon(Icons.auto_awesome, color: Colors.white, size: 16),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text('About $_selectedIdentifier', overflow: TextOverflow.ellipsis)),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: responseAsync.when(
          loading: () => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Center(child: CircularProgressIndicator()),
              const SizedBox(height: 16),
              Text('AI is thinking...', style: TextStyle(color: AppColors.lightText)),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.darkerText.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'Query: ${query.type.name} - ${query.identifier}\n'
                  'This may take up to 60 seconds...',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.lightText,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ),
          data: (text) => SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 400),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.darkerText.withValues(alpha: 0.03),
                    border: Border.all(color: AppColors.darkerText.withValues(alpha: 0.1)),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: SelectableText(
                    text,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
          error: (e, _) => SingleChildScrollView(
            child: SelectableText(
              'Error: $e',
              style: const TextStyle(color: AppColors.btnRed),
            ),
          ),
        ),
      ),
      actions: [
        if (responseAsync.isLoading)
          TextButton(
            onPressed: () {
              ref.invalidate(aiResponseProvider(query));
            },
            child: const Text('Retry'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
