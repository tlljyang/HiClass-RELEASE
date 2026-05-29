import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/app_config.dart';
import '../models/course.dart';
import '../models/protocol.dart';
import '../providers/network_provider.dart';
import '../screens/query_screen.dart' show SortField, SortOrder, sortCourses, extractBuilding;
import '../theme/colors.dart';
import '../widgets/status_toast.dart';

class AdminScreen extends ConsumerStatefulWidget {
  const AdminScreen({super.key});

  @override
  ConsumerState<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends ConsumerState<AdminScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final _addCodeController = TextEditingController();
  final _addTitleController = TextEditingController();
  final _addSectionController = TextEditingController();
  final _addInstructorController = TextEditingController();
  TimeOfDay _addStartTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _addEndTime = const TimeOfDay(hour: 9, minute: 30);
  final _addClassroomController = TextEditingController();
  String _addDay = 'Mon';

  final _updateCodeController = TextEditingController();
  final _updateSectionController = TextEditingController();
  Course? _selectedUpdateCourse;
  final _updateTitleController = TextEditingController();
  final _updateNewSectionController = TextEditingController();
  final _updateInstructorController = TextEditingController();
  TimeOfDay _updateStartTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _updateEndTime = const TimeOfDay(hour: 9, minute: 30);
  final _updateClassroomController = TextEditingController();
  String _updateDay = 'Mon';

  final _deleteCodeController = TextEditingController();
  final _deleteSectionController = TextEditingController();
  Course? _selectedDeleteCourse;

  final _profileNewUsernameController = TextEditingController();
  final _profileNewPasswordController = TextEditingController();
  final _profileConfirmPasswordController = TextEditingController();

  List<Course> _allCourses = [];
  bool _isLoading = false;
  final _viewAllSearchController = TextEditingController();
  String _viewAllFilter = '';
  SortField _adminSortField = SortField.code;
  SortOrder _adminSortOrder = SortOrder.ascending;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshAll());
  }

  @override
  void dispose() {
    _tabController.dispose();
    _addCodeController.dispose();
    _addTitleController.dispose();
    _addSectionController.dispose();
    _addInstructorController.dispose();
    _addClassroomController.dispose();
    _updateCodeController.dispose();
    _updateSectionController.dispose();
    _updateTitleController.dispose();
    _updateNewSectionController.dispose();
    _updateInstructorController.dispose();
    _updateClassroomController.dispose();
    _deleteCodeController.dispose();
    _deleteSectionController.dispose();
    _profileNewUsernameController.dispose();
    _profileNewPasswordController.dispose();
    _profileConfirmPasswordController.dispose();
    _viewAllSearchController.dispose();
    super.dispose();
  }

  String _formatTime(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  TimeOfDay _parseTime(String s) {
    final parts = s.split(':');
    if (parts.length == 2) {
      return TimeOfDay(hour: int.tryParse(parts[0]) ?? 0, minute: int.tryParse(parts[1]) ?? 0);
    }
    return const TimeOfDay(hour: 8, minute: 0);
  }

  Future<void> _pickTime(BuildContext context, TimeOfDay current, ValueChanged<TimeOfDay> onPicked) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: current,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            timePickerTheme: TimePickerThemeData(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              dayPeriodShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) onPicked(picked);
  }

  Future<void> _refreshAll() async {
    setState(() => _isLoading = true);
    final network = ref.read(networkServiceProvider);
    final resp = await network.queryAll();
    if (mounted) {
      setState(() {
        _allCourses = resp.status == ResponseStatus.success ? resp.courses : [];
        _isLoading = false;
      });
    }
  }

  List<Course> _fuzzySearch(String query) {
    final q = query.toLowerCase();
    return _allCourses.where((c) {
      return c.code.toLowerCase().contains(q) ||
          c.title.toLowerCase().contains(q) ||
          c.instructor.toLowerCase().contains(q) ||
          c.classroom.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _addCourse() async {
    final code = _addCodeController.text.trim();
    final title = _addTitleController.text.trim();
    if (code.isEmpty || title.isEmpty) {
      StatusToast.show(context, 'Code and title are required', isError: true);
      return;
    }
    final course = Course(
      code: code,
      title: title,
      section: _addSectionController.text.trim(),
      instructor: _addInstructorController.text.trim(),
      day: _addDay,
      startTime: _formatTime(_addStartTime),
      endTime: _formatTime(_addEndTime),
      classroom: _addClassroomController.text.trim(),
    );
    final resp = await ref.read(networkServiceProvider).addCourse(course);
    if (mounted) {
      StatusToast.show(context, resp.message, isError: resp.status != ResponseStatus.success);
      if (resp.status == ResponseStatus.success) {
        for (final c in [_addCodeController, _addTitleController, _addSectionController, _addInstructorController, _addClassroomController]) {
          c.clear();
        }
        _refreshAll();
      }
    }
  }

  void _onUpdateCodeSelected(Course course) {
    setState(() {
      _selectedUpdateCourse = course;
      _updateCodeController.text = course.code;
      _updateSectionController.text = course.section;
      _updateTitleController.text = course.title;
      _updateNewSectionController.text = '';
      _updateInstructorController.text = course.instructor;
      _updateDay = course.day;
      _updateStartTime = _parseTime(course.startTime);
      _updateEndTime = _parseTime(course.endTime);
      _updateClassroomController.text = course.classroom;
    });
  }

  Future<void> _updateCourse() async {
    final orig = _selectedUpdateCourse;
    if (orig == null) {
      StatusToast.show(context, 'Please select a course first', isError: true);
      return;
    }
    final updated = Course(
      code: orig.code,
      title: _updateTitleController.text.trim(),
      section: _updateNewSectionController.text.trim().isEmpty ? orig.section : _updateNewSectionController.text.trim(),
      instructor: _updateInstructorController.text.trim(),
      day: _updateDay,
      startTime: _formatTime(_updateStartTime),
      endTime: _formatTime(_updateEndTime),
      classroom: _updateClassroomController.text.trim(),
    );
    final resp = await ref.read(networkServiceProvider).updateCourse(orig.code, orig.section, updated);
    if (mounted) {
      StatusToast.show(context, resp.message, isError: resp.status != ResponseStatus.success);
      if (resp.status == ResponseStatus.success) {
        setState(() => _selectedUpdateCourse = null);
        _updateCodeController.clear();
        _updateSectionController.clear();
        _refreshAll();
      }
    }
  }

  void _onDeleteCodeSelected(Course course) {
    setState(() {
      _selectedDeleteCourse = course;
      _deleteCodeController.text = course.code;
      _deleteSectionController.text = course.section;
    });
  }

  Future<void> _deleteCourse() async {
    final sel = _selectedDeleteCourse;
    if (sel == null) {
      StatusToast.show(context, 'Please select a course first', isError: true);
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: const Text('Confirm Delete'),
        content: Text('Delete course ${sel.code} section ${sel.section}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true) return;

    final resp = await ref.read(networkServiceProvider).deleteCourse(sel.code, sel.section);
    if (mounted) {
      StatusToast.show(context, resp.message, isError: resp.status != ResponseStatus.success);
      if (resp.status == ResponseStatus.success) {
        setState(() => _selectedDeleteCourse = null);
        _deleteCodeController.clear();
        _deleteSectionController.clear();
        _refreshAll();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final username = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('HiClass', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold, color: AppColors.darkerText)),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.btnRed,
                borderRadius: BorderRadius.circular(5),
              ),
              child: const Text('Admin', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
        actions: [
          IconButton(onPressed: _refreshAll, icon: const Icon(Icons.refresh), tooltip: 'Refresh'),
          IconButton(
            onPressed: () {
              ref.read(connectionProvider.notifier).disconnect();
              context.go('/login');
            },
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'View All', icon: Icon(Icons.list)),
            Tab(text: 'Add', icon: Icon(Icons.add)),
            Tab(text: 'Update', icon: Icon(Icons.edit)),
            Tab(text: 'Delete', icon: Icon(Icons.delete)),
            Tab(text: 'Profile', icon: Icon(Icons.person)),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildViewAllTab(theme),
                _buildAddTab(theme),
                _buildUpdateTab(theme),
                _buildDeleteTab(theme),
                _buildProfileTab(theme),
              ],
            ),
    );
  }

  Widget _buildViewAllTab(ThemeData theme) {
    final q = _viewAllFilter.toLowerCase();
    var filtered = q.isEmpty
        ? _allCourses
        : _allCourses.where((c) {
            return c.code.toLowerCase().contains(q) ||
                c.title.toLowerCase().contains(q) ||
                c.instructor.toLowerCase().contains(q) ||
                c.classroom.toLowerCase().contains(q);
          }).toList();

    filtered = sortCourses(filtered, _adminSortField, _adminSortOrder);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _viewAllSearchController,
            decoration: InputDecoration(
              hintText: 'Search by code, title, instructor, classroom...',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              suffixIcon: _viewAllFilter.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _viewAllSearchController.clear();
                        setState(() => _viewAllFilter = '');
                      },
                    )
                  : null,
            ),
            onChanged: (v) => setState(() => _viewAllFilter = v),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  q.isEmpty ? '${_allCourses.length} course(s)' : '${filtered.length} of ${_allCourses.length}',
                  style: TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w600, fontSize: 12),
                ),
              ),
              const Spacer(),
              Text('Sort:', style: theme.textTheme.bodySmall?.copyWith(color: AppColors.lightText)),
              const SizedBox(width: 4),
              SizedBox(
                width: 100,
                child: DropdownButtonFormField<SortField>(
                  value: _adminSortField,
                  isDense: true,
                  decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 4)),
                  items: const [
                    DropdownMenuItem(value: SortField.code, child: Text('Code', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: SortField.instructor, child: Text('Instructor', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: SortField.building, child: Text('Building', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: SortField.startTime, child: Text('Start', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: SortField.endTime, child: Text('End', style: TextStyle(fontSize: 12))),
                  ],
                  onChanged: (v) { if (v != null) setState(() => _adminSortField = v); },
                ),
              ),
              const SizedBox(width: 4),
              SizedBox(
                width: 90,
                child: DropdownButtonFormField<SortOrder>(
                  value: _adminSortOrder,
                  isDense: true,
                  decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 4)),
                  items: const [
                    DropdownMenuItem(value: SortOrder.ascending, child: Text('Asc', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: SortOrder.descending, child: Text('Desc', style: TextStyle(fontSize: 12))),
                  ],
                  onChanged: (v) { if (v != null) setState(() => _adminSortOrder = v); },
                ),
              ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.search_off, size: 64, color: AppColors.lightText.withValues(alpha: 0.5)),
                      const SizedBox(height: 16),
                      Text('No matching courses', style: theme.textTheme.titleMedium?.copyWith(color: AppColors.lightText)),
                    ],
                  ),
                )
              : ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final c = filtered[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(c.code, style: TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w700, fontSize: 13)),
                                ),
                                const SizedBox(width: 8),
                                Text('Section ${c.section}', style: theme.textTheme.bodySmall),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(c.title, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                            const SizedBox(height: 2),
                            Text('${c.instructor} | ${c.timeDisplay} | ${c.classroom}', style: theme.textTheme.bodySmall?.copyWith(color: AppColors.lightText)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _timePickerField(BuildContext context, String label, TimeOfDay time, ValueChanged<TimeOfDay> onChanged) {
    return Expanded(
      child: InkWell(
        onTap: () => _pickTime(context, time, onChanged),
        borderRadius: BorderRadius.circular(5),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: const Icon(Icons.access_time, size: 18),
          ),
          child: Text(_formatTime(time), style: Theme.of(context).textTheme.bodyLarge),
        ),
      ),
    );
  }

  Widget _buildAddTab(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Icon(Icons.add_circle_outline, color: AppColors.primary, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Text('Add New Course', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(flex: 2, child: TextField(controller: _addCodeController, decoration: const InputDecoration(labelText: 'Course Code *'))),
                  const SizedBox(width: 12),
                  Expanded(flex: 2, child: TextField(controller: _addSectionController, decoration: const InputDecoration(labelText: 'Section'))),
                ],
              ),
              const SizedBox(height: 12),
              TextField(controller: _addTitleController, decoration: const InputDecoration(labelText: 'Course Title *')),
              const SizedBox(height: 12),
              TextField(controller: _addInstructorController, decoration: const InputDecoration(labelText: 'Instructor')),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _addDay,
                      decoration: const InputDecoration(labelText: 'Day', prefixIcon: Icon(Icons.calendar_today, size: 18)),
                      items: AppConfig.days.map((d) => DropdownMenuItem(value: d, child: Text(d))).toList(),
                      onChanged: (v) => setState(() => _addDay = v ?? 'Mon'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  _timePickerField(context, 'Start', _addStartTime, (t) => setState(() => _addStartTime = t)),
                  const SizedBox(width: 12),
                  _timePickerField(context, 'End', _addEndTime, (t) => setState(() => _addEndTime = t)),
                ],
              ),
              const SizedBox(height: 12),
              TextField(controller: _addClassroomController, decoration: const InputDecoration(labelText: 'Classroom')),
              const SizedBox(height: 20),
              SizedBox(
                height: 48,
                child: FilledButton.icon(
                  onPressed: _addCourse,
                  icon: const Icon(Icons.add),
                  label: const Text('Add Course'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUpdateTab(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Icon(Icons.edit_outlined, color: AppColors.primary, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Text('Update Course', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                ],
              ),
              const SizedBox(height: 20),
              Autocomplete<Course>(
                initialValue: TextEditingValue(text: _updateCodeController.text),
                fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                  return TextField(
                    controller: controller,
                    focusNode: focusNode,
                    decoration: const InputDecoration(
                      labelText: 'Search course code or title...',
                      prefixIcon: Icon(Icons.search),
                    ),
                  );
                },
                optionsBuilder: (textEditingValue) {
                  if (textEditingValue.text.isEmpty) return const Iterable<Course>.empty();
                  return _fuzzySearch(textEditingValue.text).take(10);
                },
                displayStringForOption: (c) => '${c.code} ${c.section} - ${c.title} (${c.instructor})',
                onSelected: _onUpdateCodeSelected,
              ),
              if (_selectedUpdateCourse != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle, size: 16, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${_selectedUpdateCourse!.code} (${_selectedUpdateCourse!.section}) - ${_selectedUpdateCourse!.title}',
                          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextField(controller: _updateTitleController, decoration: const InputDecoration(labelText: 'New Title')),
                const SizedBox(height: 12),
                TextField(controller: _updateNewSectionController, decoration: const InputDecoration(labelText: 'New Section (leave empty to keep)')),
                const SizedBox(height: 12),
                TextField(controller: _updateInstructorController, decoration: const InputDecoration(labelText: 'New Instructor')),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _updateDay,
                        decoration: const InputDecoration(labelText: 'Day', prefixIcon: Icon(Icons.calendar_today, size: 18)),
                        items: AppConfig.days.map((d) => DropdownMenuItem(value: d, child: Text(d))).toList(),
                        onChanged: (v) => setState(() => _updateDay = v ?? 'Mon'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    _timePickerField(context, 'Start', _updateStartTime, (t) => setState(() => _updateStartTime = t)),
                    const SizedBox(width: 12),
                    _timePickerField(context, 'End', _updateEndTime, (t) => setState(() => _updateEndTime = t)),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(controller: _updateClassroomController, decoration: const InputDecoration(labelText: 'New Classroom')),
                const SizedBox(height: 20),
                SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: _updateCourse,
                    icon: const Icon(Icons.save),
                    label: const Text('Update Course'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDeleteTab(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.btnRed.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: const Icon(Icons.delete_outline, color: AppColors.btnRed, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Text('Delete Course', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                ],
              ),
              const SizedBox(height: 20),
              Autocomplete<Course>(
                initialValue: TextEditingValue(text: _deleteCodeController.text),
                fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                  return TextField(
                    controller: controller,
                    focusNode: focusNode,
                    decoration: const InputDecoration(
                      labelText: 'Search course code or title...',
                      prefixIcon: Icon(Icons.search),
                    ),
                  );
                },
                optionsBuilder: (textEditingValue) {
                  if (textEditingValue.text.isEmpty) return const Iterable<Course>.empty();
                  return _fuzzySearch(textEditingValue.text).take(10);
                },
                displayStringForOption: (c) => '${c.code} ${c.section} - ${c.title} (${c.instructor})',
                onSelected: _onDeleteCodeSelected,
              ),
              if (_selectedDeleteCourse != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.btnRed.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.warning_amber, size: 16, color: AppColors.btnRed),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${_selectedDeleteCourse!.code} (${_selectedDeleteCourse!.section}) - ${_selectedDeleteCourse!.title}',
                          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],
              SizedBox(
                height: 48,
                child: FilledButton.icon(
                  onPressed: _selectedDeleteCourse == null ? null : _deleteCourse,
                  icon: const Icon(Icons.delete),
                  label: const Text('Delete Course'),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.btnRed),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileTab(ThemeData theme) {
    final username = ref.watch(currentUserProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Icon(Icons.person_outline, color: AppColors.primary, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Text('Update My Profile', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Row(
                  children: [
                    Icon(Icons.person, size: 16, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Text('Current username: $username', style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _profileNewUsernameController,
                decoration: const InputDecoration(
                  labelText: 'New Username',
                  hintText: '(leave empty to keep current)',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _profileNewPasswordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'New Password',
                  hintText: '(leave empty to keep current)',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _profileConfirmPasswordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirm New Password',
                  hintText: '(re-enter new password)',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 48,
                child: FilledButton.icon(
                  onPressed: _updateProfile,
                  icon: const Icon(Icons.save),
                  label: const Text('Update Profile'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _updateProfile() async {
    final newUsername = _profileNewUsernameController.text.trim();
    final newPassword = _profileNewPasswordController.text;
    final confirmPassword = _profileConfirmPasswordController.text;

    if (newUsername.isEmpty && newPassword.isEmpty) {
      StatusToast.show(context, 'Enter a new username or password to update', isError: true);
      return;
    }

    if (newPassword.isNotEmpty && newPassword != confirmPassword) {
      StatusToast.show(context, 'Passwords do not match', isError: true);
      return;
    }

    final resp = await ref.read(networkServiceProvider).updateProfile(newUsername, newPassword);
    if (mounted) {
      StatusToast.show(context, resp.message.isEmpty ? (resp.status == ResponseStatus.success ? 'Profile updated' : 'Failed') : resp.message, isError: resp.status != ResponseStatus.success);
      if (resp.status == ResponseStatus.success) {
        ref.read(currentUserProvider.notifier).state = ref.read(networkServiceProvider).currentUser;
        _profileNewUsernameController.clear();
        _profileNewPasswordController.clear();
        _profileConfirmPasswordController.clear();
      }
    }
  }
}
