using System;
using System.Collections.Generic;
using ClientGUI.Models;

namespace ClientGUI.Services
{
    public class CacheService
    {
        private readonly Dictionary<string, (List<Course> Data, DateTime Expiry)> _cache = new();
        private readonly TimeSpan _defaultTtl = TimeSpan.FromMinutes(5);

        public void Put(string key, List<Course> data, TimeSpan? ttl = null)
        {
            _cache[key] = (data, DateTime.Now + (ttl ?? _defaultTtl));
        }

        public List<Course>? Get(string key)
        {
            if (_cache.TryGetValue(key, out var entry))
            {
                if (DateTime.Now < entry.Expiry)
                    return entry.Data;
                _cache.Remove(key);
            }
            return null;
        }

        public void Invalidate(string key)
        {
            _cache.Remove(key);
        }

        public void Clear()
        {
            _cache.Clear();
        }
    }
}
