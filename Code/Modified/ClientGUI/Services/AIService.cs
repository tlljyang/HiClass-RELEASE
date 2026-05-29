using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;

namespace ClientGUI.Services
{
    public class AiConfig
    {
        public string ApiUrl { get; set; } = "";
        public string ApiKey { get; set; } = "";
        public string Model { get; set; } = "";
        public string SearXngUrl { get; set; } = "";
        public int MaxResults { get; set; } = 10;
    }

    public static class AiService
    {
        private static readonly HttpClient _http = new() { Timeout = TimeSpan.FromSeconds(120) };
        private static AiConfig? _config;
        private static AiConfig? _palConfig;
        private static readonly string ConfigPath = Path.Combine(
            AppContext.BaseDirectory, "ai_config.yaml");

        public static AiConfig Config => _config ??= LoadConfig("ai");

        public static AiConfig PalConfig => _palConfig ??= LoadConfig("pal");

        private static AiConfig LoadConfig(string section)
        {
            var cfg = new AiConfig();
            if (!File.Exists(ConfigPath)) return cfg;

            var map = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            string currentSection = "";
            foreach (var raw in File.ReadAllLines(ConfigPath))
            {
                var line = raw.TrimEnd();
                if (string.IsNullOrWhiteSpace(line) || line.TrimStart().StartsWith("#")) continue;
                var trimmed = line.TrimStart();

                if (!line.StartsWith(" ") && !line.StartsWith("\t") && trimmed.EndsWith(":"))
                {
                    currentSection = trimmed.TrimEnd(':');
                    continue;
                }

                int colon = trimmed.IndexOf(':');
                if (colon > 0)
                {
                    var key = currentSection + "." + trimmed.Substring(0, colon).Trim();
                    var val = trimmed.Substring(colon + 1).Trim().Trim('"');
                    map[key] = val;
                }
            }

            var prefix = section + ".";
            if (map.TryGetValue(prefix + "api_url", out var apiUrl)) cfg.ApiUrl = apiUrl;
            if (map.TryGetValue(prefix + "api_key", out var apiKey)) cfg.ApiKey = apiKey;
            if (map.TryGetValue(prefix + "model", out var modelName)) cfg.Model = modelName;

            if (section == "ai")
            {
                if (map.TryGetValue("searxng.url", out var sUrl)) cfg.SearXngUrl = sUrl;
                if (map.TryGetValue("searxng.max_results", out var mr) && int.TryParse(mr, out var n)) cfg.MaxResults = n;
            }

            return cfg;
        }

        public static async Task<string> SearchSearXngAsync(string query)
        {
            if (string.IsNullOrEmpty(Config.SearXngUrl)) return "";
            try
            {
                var url = $"{Config.SearXngUrl}?q={Uri.EscapeDataString(query)}&format=json";
                using var resp = await _http.GetAsync(url);
                resp.EnsureSuccessStatusCode();
                var json = await resp.Content.ReadAsStringAsync();
                using var doc = JsonDocument.Parse(json);

                var sb = new StringBuilder();
                int count = 0;
                foreach (var item in doc.RootElement.GetProperty("results").EnumerateArray())
                {
                    if (count >= Config.MaxResults) break;
                    var title = item.TryGetProperty("title", out var t) ? t.GetString() : "";
                    var content = item.TryGetProperty("content", out var c) ? c.GetString() : "";
                    sb.AppendLine($"[{count + 1}] {title}");
                    sb.AppendLine(content);
                    sb.AppendLine();
                    count++;
                }
                return sb.ToString();
            }
            catch
            {
                return "";
            }
        }

        public static async Task<string> AskAsync(string question, string searchContext)
        {
            var prompt = new StringBuilder();
            prompt.AppendLine($"Answer the following question concisely and helpfully.");
            if (!string.IsNullOrEmpty(searchContext))
            {
                prompt.AppendLine();
                prompt.AppendLine("Here are some web search results for reference:");
                prompt.AppendLine(searchContext);
            }
            prompt.AppendLine();
            prompt.AppendLine($"Question: {question}");

            var body = new
            {
                model = Config.Model,
                input = new[]
                {
                    new
                    {
                        role = "user",
                        content = new object[]
                        {
                            new { type = "input_text", text = prompt.ToString() }
                        }
                    }
                }
            };

            var req = new HttpRequestMessage(HttpMethod.Post, Config.ApiUrl);
            req.Headers.Authorization = new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", Config.ApiKey);
            req.Content = new StringContent(JsonSerializer.Serialize(body), Encoding.UTF8, "application/json");

            using var resp = await _http.SendAsync(req);
            var json = await resp.Content.ReadAsStringAsync();
            resp.EnsureSuccessStatusCode();

            using var doc = JsonDocument.Parse(json);
            var outputArr = doc.RootElement.GetProperty("output");
            foreach (var item in outputArr.EnumerateArray())
            {
                if (item.TryGetProperty("content", out var contentArr))
                {
                    foreach (var c in contentArr.EnumerateArray())
                    {
                        if (c.TryGetProperty("text", out var text))
                            return text.GetString() ?? "(empty response)";
                    }
                }
            }
            return "(no response from AI)";
        }

        public static async Task<string> AskAboutTeacherAsync(string teacherName, string courseContext)
        {
            var searchResults = await SearchSearXngAsync($"{teacherName} UIC BNBU professor");
            var question = $"Who is teacher {teacherName}? Please introduce this person as a university instructor.";
            if (!string.IsNullOrEmpty(courseContext))
                question += $" They teach the following courses: {courseContext}.";
            question += " If you don't have specific information about this person, give a general introduction based on the courses they teach and the search results provided.";
            return await AskAsync(question, searchResults);
        }

        public static async Task<string> AskAboutCourseAsync(string courseCode, string courseTitle)
        {
            var searchResults = await SearchSearXngAsync($"{courseTitle} UIC BNBU course syllabus");
            var question = $"What is the course \"{courseTitle}\"? Please describe the typical course content, key topics, syllabus, and learning objectives for this university course.";
            if (!string.IsNullOrEmpty(courseCode))
                question += $" The course code is {courseCode}.";
            return await AskAsync(question, searchResults);
        }

        public static async Task<string> AskCoursePalAsync(string systemPrompt, List<(string role, string text)> conversationHistory)
        {
            var inputList = new List<object>
            {
                new
                {
                    role = "system",
                    content = new object[]
                    {
                        new { type = "input_text", text = systemPrompt }
                    }
                }
            };

            foreach (var (role, text) in conversationHistory)
            {
                inputList.Add(new
                {
                    role,
                    content = new object[]
                    {
                        new { type = "input_text", text }
                    }
                });
            }

            var body = new
            {
                model = PalConfig.Model,
                input = inputList
            };

            var req = new HttpRequestMessage(HttpMethod.Post, PalConfig.ApiUrl);
            req.Headers.Authorization = new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", PalConfig.ApiKey);
            req.Content = new StringContent(JsonSerializer.Serialize(body), Encoding.UTF8, "application/json");

            using var resp = await _http.SendAsync(req);
            var json = await resp.Content.ReadAsStringAsync();
            resp.EnsureSuccessStatusCode();

            using var doc = JsonDocument.Parse(json);
            var outputArr = doc.RootElement.GetProperty("output");
            foreach (var item in outputArr.EnumerateArray())
            {
                if (item.TryGetProperty("content", out var contentArr))
                {
                    foreach (var c in contentArr.EnumerateArray())
                    {
                        if (c.TryGetProperty("text", out var text))
                            return text.GetString() ?? "(empty response)";
                    }
                }
            }
            return "(no response from AI)";
        }

        public static string LoadForLlmMarkdown()
        {
            var path = Path.Combine(AppContext.BaseDirectory, "ForLLM.md");
            if (File.Exists(path))
                return File.ReadAllText(path);
            return "";
        }
    }
}
