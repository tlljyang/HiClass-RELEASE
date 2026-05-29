import '../models/course.dart';

class _CacheEntry {
  final List<Course> data;
  final DateTime expiry;
  _CacheEntry(this.data, this.expiry);
}

class CacheService {
  final Duration ttl;
  final Map<String, _CacheEntry> _cache = {};

  CacheService({this.ttl = const Duration(minutes: 5)});

  void put(String key, List<Course> data) {
    _cache[key] = _CacheEntry(data, DateTime.now().add(ttl));
  }

  List<Course>? get(String key) {
    final entry = _cache[key];
    if (entry == null) return null;
    if (DateTime.now().isBefore(entry.expiry)) return entry.data;
    _cache.remove(key);
    return null;
  }

  void invalidate(String key) => _cache.remove(key);
  void clear() => _cache.clear();
}
