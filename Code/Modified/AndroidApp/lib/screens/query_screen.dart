import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screenshot/screenshot.dart';

import '../config/app_config.dart';
import '../models/course.dart';
import '../models/course_display_item.dart';
import '../models/protocol.dart';
import '../providers/course_provider.dart';
import '../providers/network_provider.dart';
import '../services/network_service.dart';
import '../providers/timetable_provider.dart';
import '../theme/colors.dart';
import '../widgets/ai_dialog.dart';
import '../widgets/course_card.dart';
import '../widgets/search_bar.dart';
import '../widgets/status_toast.dart';
import '../widgets/timetable_grid.dart';

enum SearchMode { comprehensive, course, instructor, timeSlot, viewAll, timetable }

enum SortField { code, instructor, building, startTime, endTime }

enum SortOrder { ascending, descending }

String extractBuilding(String classroom) {
  if (classroom.isEmpty || classroom.length < 2) return classroom;
  return classroom[1];
}

int _timeToMinutes(String t) {
  final parts = t.split(':');
  if (parts.length != 2) return 0;
  return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
}

List<Course> sortCourses(List<Course> courses, SortField field, SortOrder order) {
  final sorted = List<Course>.from(courses);
  sorted.sort((a, b) {
    int cmp;
    switch (field) {
      case SortField.instructor:
        cmp = a.instructor.toLowerCase().compareTo(b.instructor.toLowerCase());
      case SortField.building:
        cmp = extractBuilding(a.classroom).toLowerCase().compareTo(extractBuilding(b.classroom).toLowerCase());
      case SortField.startTime:
        cmp = _timeToMinutes(a.startTime).compareTo(_timeToMinutes(b.startTime));
      case SortField.endTime:
        cmp = _timeToMinutes(a.endTime).compareTo(_timeToMinutes(b.endTime));
      case SortField.code:
        cmp = a.code.toLowerCase().compareTo(b.code.toLowerCase());
    }
    return order == SortOrder.descending ? -cmp : cmp;
  });
  return sorted;
}

class QueryScreen extends ConsumerStatefulWidget {
  const QueryScreen({super.key});

  @override
  ConsumerState<QueryScreen> createState() => _QueryScreenState();
}

class _QueryScreenState extends ConsumerState<QueryScreen> {
  SearchMode _searchMode = SearchMode.comprehensive;
  List<Course> _results = [];
  List<CourseDisplayItem> _displayItems = [];
  final Map<SearchMode, List<Course>> _resultCache = {};
  String _selectedDay = 'Mon';
  TimeOfDay _selectedTime = const TimeOfDay(hour: 10, minute: 0);
  bool _isLoading = false;
  final ScreenshotController _screenshotController = ScreenshotController();

  SortField _sortField = SortField.code;
  SortOrder _sortOrder = SortOrder.ascending;

  String? _compInstructor;
  String? _compCode;
  String? _compClassroom;
  String? _compDay;
  final _compInstructorController = TextEditingController();
  final _compCodeController = TextEditingController();
  final _compClassroomController = TextEditingController();
  final _compInstructorFocus = FocusNode();
  final _compCodeFocus = FocusNode();
  final _compClassroomFocus = FocusNode();
  TimeOfDay _compStartTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _compEndTime = const TimeOfDay(hour: 22, minute: 0);
  bool _compUseStartTime = false;
  bool _compUseEndTime = false;

  @override
  void dispose() {
    _compInstructorController.dispose();
    _compCodeController.dispose();
    _compClassroomController.dispose();
    _compInstructorFocus.dispose();
    _compCodeFocus.dispose();
    _compClassroomFocus.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(preloadedCoursesProvider.notifier).preload();
    });
  }

  Future<void> _search() async {
    setState(() => _isLoading = true);
    final network = ref.read(networkServiceProvider);

    try {
      ServerResponse resp;
      switch (_searchMode) {
        case SearchMode.course:
          resp = await network.queryAll();
          final query = ref.read(searchQueryProvider).toLowerCase();
          if (query.isNotEmpty) {
            resp = ServerResponse(
              status: resp.status,
              message: resp.message,
              courses: resp.courses.where((c) => c.code.toLowerCase().contains(query)).toList(),
            );
          }
          break;
        case SearchMode.instructor:
          resp = await network.queryAll();
          final query = ref.read(searchQueryProvider).toLowerCase();
          resp = ServerResponse(
            status: resp.status,
            message: resp.message,
            courses: resp.courses.where((c) => c.instructor.toLowerCase().contains(query)).toList(),
          );
          break;
        case SearchMode.timeSlot:
          final timeStr = '${_selectedTime.hour.toString().padLeft(2, '0')}:${_selectedTime.minute.toString().padLeft(2, '0')}';
          resp = await network.queryByTimeSlot(_selectedDay, timeStr);
          break;
        case SearchMode.viewAll:
          resp = await network.queryAll();
          break;
        case SearchMode.comprehensive:
          resp = await _comprehensiveSearch(network);
          break;
        default:
          resp = const ServerResponse();
      }

      if (mounted) {
        final sorted = sortCourses(resp.courses, _sortField, _sortOrder);
        final selected = ref.read(selectedCoursesProvider);
        final items = sorted.map((c) => CourseDisplayItem.compute(c, selected)).toList();
        setState(() {
          _results = sorted;
          _displayItems = items;
          _resultCache[_searchMode] = List.of(sorted);
          _isLoading = false;
        });
        if (resp.status != ResponseStatus.success && resp.status != ResponseStatus.notFound) {
          StatusToast.show(context, resp.message, isError: true);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        StatusToast.show(context, 'Search error: $e', isError: true);
      }
    }
  }

  Future<ServerResponse> _comprehensiveSearch(NetworkService network) async {
    final resp = await network.queryAll();
    if (resp.status != ResponseStatus.success) return resp;

    var courses = resp.courses;

    if (_compInstructor != null && _compInstructor!.isNotEmpty) {
      courses = courses.where((c) => c.instructor == _compInstructor).toList();
    }
    if (_compCode != null && _compCode!.isNotEmpty) {
      courses = courses.where((c) => c.code == _compCode).toList();
    }
    if (_compClassroom != null && _compClassroom!.isNotEmpty) {
      courses = courses.where((c) => c.classroom == _compClassroom).toList();
    }
    if (_compDay != null && _compDay!.isNotEmpty) {
      courses = courses.where((c) => c.day == _compDay).toList();
    }
    if (_compUseStartTime) {
      final startMinutes = _compStartTime.hour * 60 + _compStartTime.minute;
      courses = courses.where((c) {
        final parts = c.startTime.split(':');
        if (parts.length != 2) return true;
        final h = int.tryParse(parts[0]) ?? 0;
        final m = int.tryParse(parts[1]) ?? 0;
        return h * 60 + m >= startMinutes;
      }).toList();
    }
    if (_compUseEndTime) {
      final endMinutes = _compEndTime.hour * 60 + _compEndTime.minute;
      courses = courses.where((c) {
        final parts = c.endTime.split(':');
        if (parts.length != 2) return true;
        final h = int.tryParse(parts[0]) ?? 0;
        final m = int.tryParse(parts[1]) ?? 0;
        return h * 60 + m <= endMinutes;
      }).toList();
    }

    return ServerResponse(
      status: resp.status,
      message: resp.message,
      courses: courses,
    );
  }

  void _jumpToCode(String codes) {
    final codeList = codes.split(',').map((c) => c.trim()).where((c) => c.isNotEmpty).toList();
    if (codeList.isEmpty) return;

    setState(() {
      _searchMode = SearchMode.course;
      _results = [];
      _displayItems = [];
    });
    ref.read(searchQueryProvider.notifier).state = codeList.first;
    _search();
  }

  void _refreshDisplayItems() {
    final selected = ref.read(selectedCoursesProvider);
    final network = ref.read(networkServiceProvider);
    setState(() {
      _displayItems = _results.map((c) => CourseDisplayItem.compute(c, selected, blocked: network.blockedCourses)).toList();
    });
  }

  void _showAiDialog() {
    showDialog(context: context, builder: (_) => const AiDialog());
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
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
    if (picked != null) {
      setState(() => _selectedTime = picked);
    }
  }

  Future<void> _pickCompTime(TimeOfDay current, ValueChanged<TimeOfDay> onPicked) async {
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

  String _formatTime(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  List<String> _uniqueInstructors() {
    final courses = ref.read(preloadedCoursesProvider).when(
          data: (c) => c,
          loading: () => <Course>[],
          error: (_, _) => <Course>[],
        );
    return courses.map((c) => c.instructor).where((i) => i.isNotEmpty).toSet().toList()..sort();
  }

  List<String> _uniqueCodes() {
    final courses = ref.read(preloadedCoursesProvider).when(
          data: (c) => c,
          loading: () => <Course>[],
          error: (_, _) => <Course>[],
        );
    return courses.map((c) => c.code).where((c) => c.isNotEmpty).toSet().toList()..sort();
  }

  List<String> _uniqueClassrooms() {
    final courses = ref.read(preloadedCoursesProvider).when(
          data: (c) => c,
          loading: () => <Course>[],
          error: (_, _) => <Course>[],
        );
    return courses.map((c) => c.classroom).where((c) => c.isNotEmpty).toSet().toList()..sort();
  }

  @override
  Widget build(BuildContext context) {
    final username = ref.watch(currentUserProvider);
    final role = ref.watch(currentRoleProvider);
    final selectedCourses = ref.watch(selectedCoursesProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text('HiClass', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold, color: AppColors.darkerText)),
        actions: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: AppColors.aiGradient),
              borderRadius: BorderRadius.circular(8),
            ),
            child: TextButton(
              onPressed: _showAiDialog,
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: const Text('ASK AI', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            onPressed: _showUnblockDialog,
            icon: const Icon(Icons.visibility_off),
            tooltip: 'Unblock Courses',
            color: const Color(0xFF0D47A1),
          ),
          IconButton(
            onPressed: _showChangePasswordDialog,
            icon: const Icon(Icons.key),
            tooltip: 'Change Password',
          ),
          IconButton(
            onPressed: () {
              ref.read(connectionProvider.notifier).disconnect();
              context.go('/login');
            },
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: const Color(0xFF0D47A1).withValues(alpha: 0.15),
                  child: const Icon(Icons.person, size: 18, color: Color(0xFF0D47A1)),
                ),
                const SizedBox(width: 8),
                Text('$username', style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.grey)),
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: role == 'admin' ? AppColors.btnRed : const Color(0xFF0D47A1),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(role ?? '', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<SearchMode>(
                segments: const [
                  ButtonSegment(value: SearchMode.comprehensive, label: Text('Filter'), icon: Icon(Icons.filter_list)),
                  ButtonSegment(value: SearchMode.course, label: Text('Course'), icon: Icon(Icons.book_outlined)),
                  ButtonSegment(value: SearchMode.instructor, label: Text('Teacher'), icon: Icon(Icons.person_outline)),
                  ButtonSegment(value: SearchMode.timeSlot, label: Text('Time'), icon: Icon(Icons.schedule)),
                  ButtonSegment(value: SearchMode.viewAll, label: Text('All'), icon: Icon(Icons.list)),
                  ButtonSegment(value: SearchMode.timetable, label: Text('Table'), icon: Icon(Icons.calendar_today)),
                ],
                selected: {_searchMode},
                onSelectionChanged: (modes) {
                  final newMode = modes.first;
                  final cached = _resultCache[newMode];
                  setState(() {
                    _searchMode = newMode;
                    if (cached != null && cached.isNotEmpty) {
                      _results = cached;
                      final selected = ref.read(selectedCoursesProvider);
                      _displayItems = cached.map((c) => CourseDisplayItem.compute(c, selected)).toList();
                    } else {
                      _results = [];
                      _displayItems = [];
                    }
                  });
                  if (newMode == SearchMode.viewAll && (cached == null || cached.isEmpty)) {
                    _search();
                  }
                },
              ),
            ),
          ),

          if (_searchMode != SearchMode.timetable)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: [
                  if (_searchMode == SearchMode.comprehensive) _buildComprehensiveFilters(theme),
                  if (_searchMode == SearchMode.course || _searchMode == SearchMode.instructor)
                    CourseSearchBar(
                      onSubmitted: (_) => _search(),
                    ),
                  if (_searchMode == SearchMode.timeSlot)
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: _selectedDay,
                            decoration: const InputDecoration(
                              labelText: 'Day',
                              prefixIcon: Icon(Icons.calendar_today, size: 18),
                            ),
                            items: AppConfig.days
                                .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                                .toList(),
                            onChanged: (v) => setState(() => _selectedDay = v ?? 'Mon'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: InkWell(
                            onTap: _pickTime,
                            borderRadius: BorderRadius.circular(5),
                            child: InputDecorator(
                              decoration: const InputDecoration(
                                labelText: 'Time',
                                prefixIcon: Icon(Icons.access_time, size: 18),
                                suffixIcon: Icon(Icons.edit, size: 16),
                              ),
                              child: Text(
                                '${_selectedTime.hour.toString().padLeft(2, '0')}:${_selectedTime.minute.toString().padLeft(2, '0')}',
                                style: theme.textTheme.bodyLarge,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      onPressed: _isLoading ? null : _search,
                      child: _isLoading
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(_searchMode == SearchMode.viewAll ? Icons.visibility : Icons.search, size: 18),
                                const SizedBox(width: 8),
                                Text(_searchMode == SearchMode.viewAll
                                    ? 'View All'
                                    : _searchMode == SearchMode.comprehensive
                                        ? 'Filter Courses'
                                        : 'Search'),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ),

          if (_searchMode != SearchMode.timetable && _results.isNotEmpty) _buildSortBar(theme),

          const Divider(),

          Expanded(
            child: _searchMode == SearchMode.timetable
                ? _buildTimetable(context, selectedCourses)
                : _buildResults(context),
          ),
        ],
      ),
    );
  }

  Widget _buildComprehensiveFilters(ThemeData theme) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildFuzzyFilterField(
                controller: _compInstructorController,
                focusNode: _compInstructorFocus,
                label: 'Instructor',
                icon: Icons.person_outline,
                getSuggestions: _uniqueInstructors,
                displayItem: (item) => item,
                onSelected: (item) {
                  setState(() => _compInstructor = item);
                  _compInstructorController.text = item;
                  _compInstructorFocus.unfocus();
                },
                onCleared: () {
                  setState(() => _compInstructor = null);
                  _compInstructorController.clear();
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildFuzzyFilterField(
                controller: _compCodeController,
                focusNode: _compCodeFocus,
                label: 'Course Code',
                icon: Icons.book_outlined,
                getSuggestions: _uniqueCodes,
                displayItem: (item) => item,
                onSelected: (item) {
                  setState(() => _compCode = item);
                  _compCodeController.text = item;
                  _compCodeFocus.unfocus();
                },
                onCleared: () {
                  setState(() => _compCode = null);
                  _compCodeController.clear();
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildFuzzyFilterField(
                controller: _compClassroomController,
                focusNode: _compClassroomFocus,
                label: 'Classroom',
                icon: Icons.room_outlined,
                getSuggestions: _uniqueClassrooms,
                displayItem: (item) => item,
                onSelected: (item) {
                  setState(() => _compClassroom = item);
                  _compClassroomController.text = item;
                  _compClassroomFocus.unfocus();
                },
                onCleared: () {
                  setState(() => _compClassroom = null);
                  _compClassroomController.clear();
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                value: _compDay,
                decoration: const InputDecoration(
                  labelText: 'Day',
                  prefixIcon: Icon(Icons.calendar_today, size: 18),
                ),
                items: [
                  const DropdownMenuItem<String>(value: null, child: Text('Any')),
                  ...AppConfig.days.map((d) => DropdownMenuItem(value: d, child: Text(d))),
                ],
                onChanged: (v) => setState(() => _compDay = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => _pickCompTime(_compStartTime, (t) => setState(() {
                  _compStartTime = t;
                  _compUseStartTime = true;
                })),
                borderRadius: BorderRadius.circular(5),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'Start Time',
                    prefixIcon: const Icon(Icons.access_time, size: 18),
                    suffixIcon: _compUseStartTime
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 16),
                            onPressed: () => setState(() => _compUseStartTime = false),
                          )
                        : null,
                  ),
                  child: Text(
                    _compUseStartTime ? _formatTime(_compStartTime) : 'Any',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: _compUseStartTime ? null : AppColors.lightText,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: InkWell(
                onTap: () => _pickCompTime(_compEndTime, (t) => setState(() {
                  _compEndTime = t;
                  _compUseEndTime = true;
                })),
                borderRadius: BorderRadius.circular(5),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'End Time',
                    prefixIcon: const Icon(Icons.access_time, size: 18),
                    suffixIcon: _compUseEndTime
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 16),
                            onPressed: () => setState(() => _compUseEndTime = false),
                          )
                        : null,
                  ),
                  child: Text(
                    _compUseEndTime ? _formatTime(_compEndTime) : 'Any',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: _compUseEndTime ? null : AppColors.lightText,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFuzzyFilterField({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String label,
    required IconData icon,
    required List<String> Function() getSuggestions,
    required String Function(String) displayItem,
    required void Function(String) onSelected,
    required VoidCallback onCleared,
  }) {
    final allItems = getSuggestions();
    final query = controller.text.toLowerCase();
    final filtered = query.isEmpty || query.length < 2
        ? <String>[]
        : allItems.where((item) => item.toLowerCase().contains(query)).take(8).toList();
    final showMenu = focusNode.hasFocus && filtered.isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: controller,
          focusNode: focusNode,
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: Icon(icon, size: 18),
            suffixIcon: controller.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear, size: 16),
                    onPressed: () {
                      controller.clear();
                      onCleared();
                    },
                  )
                : null,
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (showMenu)
          Container(
            constraints: const BoxConstraints(maxHeight: 200),
            width: double.infinity,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(4),
            ),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: filtered.length,
              itemBuilder: (context, index) {
                final item = filtered[index];
                return ListTile(
                  dense: true,
                  title: Text(displayItem(item)),
                  onTap: () => onSelected(item),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildSortBar(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          Text('Sort:', style: theme.textTheme.bodySmall?.copyWith(color: AppColors.lightText)),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonFormField<SortField>(
              value: _sortField,
              isDense: true,
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              items: const [
                DropdownMenuItem(value: SortField.code, child: Text('Code')),
                DropdownMenuItem(value: SortField.instructor, child: Text('Instructor')),
                DropdownMenuItem(value: SortField.building, child: Text('Building')),
                DropdownMenuItem(value: SortField.startTime, child: Text('Start Time')),
                DropdownMenuItem(value: SortField.endTime, child: Text('End Time')),
              ],
              onChanged: (v) {
                if (v != null) {
                  setState(() {
                    _sortField = v;
                    _results = sortCourses(_results, _sortField, _sortOrder);
                    final selected = ref.read(selectedCoursesProvider);
                    _displayItems = _results.map((c) => CourseDisplayItem.compute(c, selected)).toList();
                  });
                }
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonFormField<SortOrder>(
              value: _sortOrder,
              isDense: true,
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              items: const [
                DropdownMenuItem(value: SortOrder.ascending, child: Text('Ascending')),
                DropdownMenuItem(value: SortOrder.descending, child: Text('Descending')),
              ],
              onChanged: (v) {
                if (v != null) {
                  setState(() {
                    _sortOrder = v;
                    _results = sortCourses(_results, _sortField, _sortOrder);
                    final selected = ref.read(selectedCoursesProvider);
                    _displayItems = _results.map((c) => CourseDisplayItem.compute(c, selected)).toList();
                  });
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimetable(BuildContext context, List<Course> selectedCourses) {
    if (selectedCourses.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.calendar_today_outlined, size: 64, color: AppColors.lightText.withValues(alpha: 0.5)),
            const SizedBox(height: 16),
            Text('No courses selected', style: Theme.of(context).textTheme.titleMedium?.copyWith(color: AppColors.lightText)),
            const SizedBox(height: 4),
            Text('Search and add courses to build your timetable', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.lightText)),
          ],
        ),
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle, size: 16, color: AppColors.primary),
                    const SizedBox(width: 4),
                    Text('${selectedCourses.length} course(s)', style: TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _exportTimetable,
                icon: const Icon(Icons.download, size: 18),
                label: const Text('Export'),
              ),
              TextButton(
                onPressed: () => ref.read(selectedCoursesProvider.notifier).clear(),
                child: const Text('Clear'),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: SingleChildScrollView(
            child: Screenshot(
              controller: _screenshotController,
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.all(16),
                child: TimetableGrid(selectedCourses: selectedCourses),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _exportTimetable() async {
    try {
      final image = await _screenshotController.capture();
      if (image == null) {
        if (mounted) StatusToast.show(context, 'Failed to capture timetable', isError: true);
        return;
      }
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/MyTimetable.png');
      await file.writeAsBytes(image);
      if (mounted) StatusToast.show(context, 'Exported to ${file.path}');
    } catch (e) {
      if (mounted) StatusToast.show(context, 'Export failed: $e', isError: true);
    }
  }

  Widget _buildResults(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_results.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off, size: 64, color: AppColors.lightText.withValues(alpha: 0.5)),
            const SizedBox(height: 16),
            Text('No results yet', style: Theme.of(context).textTheme.titleMedium?.copyWith(color: AppColors.lightText)),
            const SizedBox(height: 4),
            Text('Use the search bar above to find courses', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.lightText)),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: _displayItems.length,
      itemBuilder: (context, index) {
        final displayItem = _displayItems[index];
        return CourseCard(
          item: displayItem,
          onAdd: () {
            ref.read(selectedCoursesProvider.notifier).addCourse(displayItem.course);
            StatusToast.show(context, 'Added ${displayItem.course.code} to timetable');
            _refreshDisplayItems();
          },
          onJump: _jumpToCode,
          onBlock: () => _blockCourse(displayItem.course),
        );
      },
    );
  }

  Future<void> _blockCourse(Course course) async {
    final network = ref.read(networkServiceProvider);
    await network.blockCourse(course.code, course.section);
    _refreshDisplayItems();
    if (mounted) {
      StatusToast.show(context, 'Blocked ${course.code} (${course.section})');
    }
  }

  Future<void> _showUnblockDialog() async {
    final network = ref.read(networkServiceProvider);
    if (network.blockedCourses.isEmpty) {
      if (mounted) StatusToast.show(context, 'No blocked courses');
      return;
    }

    final selected = <String>{...network.blockedCourses};
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Blocked Courses'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: network.blockedCourses.map((key) {
                final parts = key.split('|');
                return CheckboxListTile(
                  value: selected.contains(key),
                  title: Text('${parts[0]} (${parts.length > 1 ? parts[1] : ""})'),
                  onChanged: (v) {
                    setDialogState(() {
                      if (v == true) selected.add(key); else selected.remove(key);
                    });
                  },
                );
              }).toList(),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            TextButton(
              onPressed: () async {
                for (final key in selected) {
                  final parts = key.split('|');
                  await network.unblockCourse(parts[0], parts.length > 1 ? parts[1] : '');
                }
                if (mounted) {
                  Navigator.pop(ctx);
                  _refreshDisplayItems();
                  StatusToast.show(context, 'Courses unblocked');
                }
              },
              child: const Text('Unblock Selected'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showChangePasswordDialog() async {
    final passwordController = TextEditingController();
    final confirmController = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Change Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: passwordController,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'New Password'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: confirmController,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Confirm Password'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              final pw = passwordController.text;
              if (pw.isEmpty) {
                StatusToast.show(context, 'Password cannot be empty', isError: true);
                return;
              }
              if (pw != confirmController.text) {
                StatusToast.show(context, 'Passwords do not match', isError: true);
                return;
              }
              Navigator.pop(ctx);
              final resp = await ref.read(networkServiceProvider).updateProfile('', pw);
              if (mounted) {
                StatusToast.show(context, resp.status == ResponseStatus.success ? 'Password updated' : resp.message, isError: resp.status != ResponseStatus.success);
              }
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
    passwordController.dispose();
    confirmController.dispose();
  }
}
