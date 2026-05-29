import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/course.dart';
import '../models/protocol.dart';
import '../services/cache_service.dart';
import '../services/network_service.dart';
import 'network_provider.dart';

final cacheServiceProvider = Provider((ref) => CacheService());

final preloadedCoursesProvider = StateNotifierProvider<PreloadedCoursesNotifier, AsyncValue<List<Course>>>((ref) {
  return PreloadedCoursesNotifier(ref.watch(networkServiceProvider), ref.watch(cacheServiceProvider));
});

class PreloadedCoursesNotifier extends StateNotifier<AsyncValue<List<Course>>> {
  final NetworkService _network;
  final CacheService _cache;

  PreloadedCoursesNotifier(this._network, this._cache) : super(const AsyncData([]));

  Future<void> preload() async {
    if (state is AsyncLoading) return;
    state = const AsyncLoading();
    try {
      final cached = _cache.get('all_courses');
      if (cached != null) {
        state = AsyncData(cached);
        return;
      }
      final resp = await _network.queryAll();
      if (resp.status == ResponseStatus.success) {
        _cache.put('all_courses', resp.courses);
        state = AsyncData(resp.courses);
      } else {
        state = AsyncData([]);
      }
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  void invalidate() {
    _cache.clear();
    state = const AsyncData([]);
    preload();
  }
}

final searchQueryProvider = StateProvider<String>((ref) => '');

final filteredCoursesProvider = Provider<List<Course>>((ref) {
  final coursesAsync = ref.watch(preloadedCoursesProvider);
  final query = ref.watch(searchQueryProvider);
  return coursesAsync.when(
    data: (courses) {
      if (query.isEmpty) return courses;
      final q = query.toLowerCase();
      return courses.where((c) {
        return c.code.toLowerCase().contains(q) ||
            c.title.toLowerCase().contains(q) ||
            c.instructor.toLowerCase().contains(q) ||
            c.classroom.toLowerCase().contains(q);
      }).toList();
    },
    loading: () => [],
    error: (_, _) => [],
  );
});
