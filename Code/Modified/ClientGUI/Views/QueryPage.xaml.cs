using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.Storage;
using Windows.Storage.Pickers;
using Windows.Storage.Streams;
using ClientGUI.Models;
using ClientGUI.Services;
using Windows.UI;

namespace ClientGUI.Views
{
    public class CourseDisplayItem
    {
        public Course Course { get; set; } = new();
        public bool CanAdd { get; set; } = true;
        public string AddButtonText { get; set; } = "Add to Timetable";
        public string ButtonStyle { get; set; } = "Green"; // Green, Grey, Yellow, Red
        public string JumpToCode { get; set; } = ""; // Code to jump to on click
        public bool IsBlocked { get; set; } = false;
    }

    public sealed partial class QueryPage : Page
    {
        private MainWindow? _mainWindow;
        private ObservableCollection<CourseDisplayItem> _results = new();
        private List<Course> _suggestions = new();
        private List<Course> _allCoursesCache = new();
        private bool _cacheLoaded = false;

        // Timetable: static to survive page navigation
        private static readonly ObservableCollection<Course> _selectedCourses = new();
        public static ObservableCollection<Course> SelectedCourses => _selectedCourses;

        private static Color C(byte a, byte r, byte g, byte b) => Color.FromArgb(a, r, g, b);

        private static readonly SolidColorBrush[] CourseBrushes = new SolidColorBrush[]
        {
            new(C(180, 66, 133, 244)),
            new(C(180, 234, 67, 53)),
            new(C(180, 251, 188, 4)),
            new(C(180, 52, 168, 83)),
            new(C(180, 171, 71, 188)),
            new(C(180, 255, 112, 67)),
            new(C(180, 0, 172, 193)),
            new(C(180, 124, 179, 66)),
        };
        private static readonly SolidColorBrush CourseTextBrush = new(C(255, 30, 30, 30));

        public QueryPage()
        {
            this.InitializeComponent();
            ResultsList.ItemsSource = _results;
            foreach (var child in SearchType.Children)
            {
                if (child is RadioButton rb)
                    rb.Checked += SearchType_Checked;
            }
            CompUseStartTime.Checked += (s, e) => CompStartTime.IsEnabled = true;
            CompUseStartTime.Unchecked += (s, e) => CompStartTime.IsEnabled = false;
            CompUseEndTime.Checked += (s, e) => CompEndTime.IsEnabled = true;
            CompUseEndTime.Unchecked += (s, e) => CompEndTime.IsEnabled = false;
            _selectedCourses.CollectionChanged += (s, e) => RefreshButtonStates();
        }

        protected override void OnNavigatedTo(Microsoft.UI.Xaml.Navigation.NavigationEventArgs e)
        {
            base.OnNavigatedTo(e);
            _mainWindow = e.Parameter as MainWindow;
            if (_mainWindow != null)
            {
                UserText.Text = _mainWindow.Network.CurrentUser;
                RoleText.Text = _mainWindow.Network.CurrentRole;
                _mainWindow.Network.OnDataChanged -= OnServerDataChanged;
                _mainWindow.Network.OnDataChanged += OnServerDataChanged;
                _mainWindow.Network.OnBlockChanged -= OnBlockChanged;
                _mainWindow.Network.OnBlockChanged += OnBlockChanged;
            }
            _ = PreloadCacheAndLoadFiltersAsync();
        }

        private async System.Threading.Tasks.Task PreloadCacheAndLoadFiltersAsync()
        {
            await PreloadCacheAsync();
            LoadComprehensiveFilters();
        }

        private async System.Threading.Tasks.Task PreloadCacheAsync()
        {
            if (_mainWindow == null || _cacheLoaded) return;
            try
            {
                var resp = await _mainWindow.Network.QueryAllAsync();
                if (resp.Status == ResponseStatus.Success)
                {
                    _allCoursesCache = resp.Courses.ToList();
                    _cacheLoaded = true;
                }
            }
            catch { }
        }

        private async void OnServerDataChanged()
        {
            if (_mainWindow == null) return;
            _mainWindow.Cache.Clear();
            _cacheLoaded = false;
            _mainWindow.DispatcherQueue.TryEnqueue(async () =>
            {
                await PreloadCacheAsync();
                await DoSearchAsync();
                ShowStatus("Data updated by server", InfoBarSeverity.Informational);
            });
        }

        private void OnBlockChanged()
        {
            _mainWindow?.DispatcherQueue.TryEnqueue(async () =>
            {
                // Re-query to get fresh results with server-side filtering
                await DoSearchAsync();
                ShowStatus("Block list updated", InfoBarSeverity.Informational);
            });
        }

        private RadioButton? GetSelectedSearchType()
        {
            foreach (var child in SearchType.Children)
            {
                if (child is RadioButton rb && rb.IsChecked == true)
                    return rb;
            }
            return null;
        }

        private void SearchType_Checked(object sender, RoutedEventArgs e)
        {
            var rb = sender as RadioButton;
            if (rb == null) return;
            string tag = rb.Tag?.ToString() ?? "Comprehensive";
            bool isTimeSlot = tag == "TimeSlot";
            bool isAll = tag == "All";
            bool isTimetable = tag == "Timetable";
            bool isComprehensive = tag == "Comprehensive";

            SearchPanel.Visibility = isTimetable ? Visibility.Collapsed : Visibility.Visible;
            ComprehensivePanel.Visibility = isComprehensive ? Visibility.Visible : Visibility.Collapsed;
            SearchRow.Visibility = (isAll || isTimetable || isComprehensive) ? Visibility.Collapsed : Visibility.Visible;
            SearchBoxPanel.Visibility = isTimeSlot ? Visibility.Collapsed : Visibility.Visible;
            TimeSlotPanel.Visibility = isTimeSlot ? Visibility.Visible : Visibility.Collapsed;

            ResultsView.Visibility = isTimetable ? Visibility.Collapsed : Visibility.Visible;
            TimetableView.Visibility = isTimetable ? Visibility.Visible : Visibility.Collapsed;
            SortPanel.Visibility = isTimetable ? Visibility.Collapsed : Visibility.Visible;

            TitleText.Text = isTimetable ? "My Timetable" : "Search Courses";

            SearchBox.PlaceholderText = tag switch
            {
                "Course" => "Type course code to search (e.g. COMP)...",
                "Instructor" => "Type instructor name to search...",
                _ => "Search..."
            };

            if (isComprehensive) LoadComprehensiveFilters();
            if (isAll) _ = DoSearchAsync();
            if (isTimetable) RenderTimetable();
        }

        // ─── Search & Auto-suggest ───

        private async void SearchBox_TextChanged(AutoSuggestBox sender, AutoSuggestBoxTextChangedEventArgs args)
        {
            if (args.Reason != AutoSuggestionBoxTextChangeReason.UserInput) return;

            string text = sender.Text.Trim();
            if (text.Length < 2)
            {
                sender.ItemsSource = null;
                return;
            }

            await PreloadCacheAsync();
            if (_cacheLoaded)
            {
                _suggestions = _allCoursesCache.Where(c =>
                    c.Code.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0 ||
                    c.Title.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0 ||
                    c.Instructor.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0 ||
                    c.Classroom.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0
                ).ToList();
            }
            else
            {
                string searchType = GetSelectedSearchType()?.Tag?.ToString() ?? "Course";
                _suggestions.Clear();
                if (searchType == "Course")
                {
                    var resp = await _mainWindow!.Network.QueryByCourseAsync(text);
                    if (resp.Status == ResponseStatus.Success)
                        _suggestions = resp.Courses.ToList();
                }
                else if (searchType == "Instructor")
                {
                    var resp = await _mainWindow!.Network.QueryByInstructorAsync(text);
                    if (resp.Status == ResponseStatus.Success)
                        _suggestions = resp.Courses.ToList();
                }
            }

            sender.ItemsSource = _suggestions
                .Select(c => $"{c.Code} {c.Section} - {c.Title} ({c.Instructor})").ToList();
        }

        private void SearchBox_SuggestionChosen(AutoSuggestBox sender, AutoSuggestBoxSuggestionChosenEventArgs args)
        {
            if (args.SelectedItem is string item)
            {
                var match = _suggestions.FirstOrDefault(c =>
                    item.StartsWith(c.Code + " " + c.Section));
                if (match != null)
                {
                    _results.Clear();
                    _results.Add(WrapCourse(match));
                    ShowStatus($"Selected: {match.Code} ({match.Section}) - {match.Title}",
                        InfoBarSeverity.Success);
                }
                sender.Text = match?.Code ?? "";
            }
        }

        private async void Search_Click(object sender, RoutedEventArgs e)
        {
            await DoSearchAsync();
        }

        private void SearchField_KeyDown(object sender, KeyRoutedEventArgs e)
        {
            if (e.Key == Windows.System.VirtualKey.Enter)
            {
                Search_Click(sender, e);
                e.Handled = true;
            }
        }

        private async System.Threading.Tasks.Task DoSearchAsync()
        {
            if (_mainWindow == null) return;

            SearchBtn.IsEnabled = false;
            string searchType = GetSelectedSearchType()?.Tag?.ToString() ?? "All";
            string query = SearchBox.Text.Trim();
            string day = DayCombo.SelectedItem?.ToString() ?? "Mon";
            string time = TimeBox.Text.Trim();

            string cacheKey = $"{searchType}:{query}:{day}:{time}";
            var cached = _mainWindow.Cache.Get(cacheKey);
            if (cached != null)
            {
                _results.Clear();
                foreach (var c in cached) _results.Add(WrapCourse(c));
                ShowStatus($"Loaded from cache ({cached.Count} results)", InfoBarSeverity.Success);
                SearchBtn.IsEnabled = true;
                return;
            }

            ServerResponse response;
            switch (searchType)
            {
                case "Course":
                    response = await _mainWindow.Network.QueryByCourseAsync(query);
                    break;
                case "Instructor":
                    response = await _mainWindow.Network.QueryByInstructorAsync(query);
                    break;
                case "TimeSlot":
                    response = await _mainWindow.Network.QueryByTimeSlotAsync(day, time);
                    break;
                case "Comprehensive":
                    response = await _mainWindow.Network.QueryAllAsync();
                    if (response.Status == ResponseStatus.Success)
                    {
                        var results = response.Courses.ToList();

                        var instructor = CompInstructorBox.Text.Trim();
                        if (!string.IsNullOrEmpty(instructor))
                            results = results.Where(c => c.Instructor.Equals(instructor, StringComparison.OrdinalIgnoreCase)).ToList();

                        var code = CompCodeBox.Text.Trim();
                        if (!string.IsNullOrEmpty(code))
                            results = results.Where(c => c.Code.Equals(code, StringComparison.OrdinalIgnoreCase)).ToList();

                        var classroom = CompClassroomBox.Text.Trim();
                        if (!string.IsNullOrEmpty(classroom))
                            results = results.Where(c => c.Classroom.Equals(classroom, StringComparison.OrdinalIgnoreCase)).ToList();

                        var compDay = CompDayCombo.SelectedItem?.ToString();
                        if (!string.IsNullOrEmpty(compDay) && compDay != "Any")
                            results = results.Where(c => c.Day.Equals(compDay, StringComparison.OrdinalIgnoreCase)).ToList();

                        var compStart = CompStartTime.Time;
                        if (CompUseStartTime.IsChecked == true)
                        {
                            var startMinutes = compStart.Hours * 60 + compStart.Minutes;
                            results = results.Where(c =>
                            {
                                if (TimeSpan.TryParse(c.StartTime, out var cs))
                                    return cs.TotalMinutes >= startMinutes;
                                return true;
                            }).ToList();
                        }

                        var compEnd = CompEndTime.Time;
                        if (CompUseEndTime.IsChecked == true)
                        {
                            var endMinutes = compEnd.Hours * 60 + compEnd.Minutes;
                            results = results.Where(c =>
                            {
                                if (TimeSpan.TryParse(c.EndTime, out var ce))
                                    return ce.TotalMinutes <= endMinutes;
                                return true;
                            }).ToList();
                        }

                        SetResults(results.Select(WrapCourse).ToList());
                        ApplySort();
                        ShowStatus($"Found {results.Count} course(s)", InfoBarSeverity.Success);
                        SearchBtn.IsEnabled = true;
                        return;
                    }
                    break;
                default:
                    response = await _mainWindow.Network.QueryAllAsync();
                    break;
            }

            if (response.Status == ResponseStatus.Success && response.Courses.Any())
            {
                var results = response.Courses.ToList();

                SetResults(results.Select(WrapCourse).ToList());
                _mainWindow.Cache.Put(cacheKey, results);
                ApplySort();
                ShowStatus($"Found {results.Count} course(s)", InfoBarSeverity.Success);
            }
            else if (response.Status == ResponseStatus.Success)
            {
                _results.Clear();
                ShowStatus("No courses found.", InfoBarSeverity.Warning);
            }
            else
            {
                _results.Clear();
                ShowStatus(response.Message, InfoBarSeverity.Error);
            }

            SearchBtn.IsEnabled = true;
        }

        private void SetResults(List<CourseDisplayItem> items)
        {
            ResultsList.ItemsSource = null;
            _results.Clear();
            foreach (var c in items) _results.Add(c);
            ResultsList.ItemsSource = _results;
        }

        private void SortField_Changed(object sender, SelectionChangedEventArgs e)
        {
            ApplySort();
        }

        private static int TimeToMinutes(string t)
        {
            if (!TimeSpan.TryParse(t, out var ts)) return 0;
            return (int)ts.TotalMinutes;
        }

        private void ApplySort()
        {
            if (_results.Count == 0) return;

            string field = (SortFieldCombo.SelectedItem as string) ?? "Course Code";
            bool desc = (SortOrderCombo.SelectedItem as string) == "Descending";

            var sorted = field switch
            {
                "Instructor" => desc
                    ? _results.OrderByDescending(r => r.Course.Instructor, StringComparer.OrdinalIgnoreCase).ToList()
                    : _results.OrderBy(r => r.Course.Instructor, StringComparer.OrdinalIgnoreCase).ToList(),
                "Building" => desc
                    ? _results.OrderByDescending(r => ExtractBuilding(r.Course.Classroom), StringComparer.OrdinalIgnoreCase).ToList()
                    : _results.OrderBy(r => ExtractBuilding(r.Course.Classroom), StringComparer.OrdinalIgnoreCase).ToList(),
                "Start Time" => desc
                    ? _results.OrderByDescending(r => TimeToMinutes(r.Course.StartTime)).ToList()
                    : _results.OrderBy(r => TimeToMinutes(r.Course.StartTime)).ToList(),
                "End Time" => desc
                    ? _results.OrderByDescending(r => TimeToMinutes(r.Course.EndTime)).ToList()
                    : _results.OrderBy(r => TimeToMinutes(r.Course.EndTime)).ToList(),
                _ => desc
                    ? _results.OrderByDescending(r => r.Course.Code, StringComparer.OrdinalIgnoreCase).ToList()
                    : _results.OrderBy(r => r.Course.Code, StringComparer.OrdinalIgnoreCase).ToList(),
            };

            ResultsList.ItemsSource = null;
            _results.Clear();
            foreach (var c in sorted) _results.Add(c);
            ResultsList.ItemsSource = _results;
        }

        internal static string ExtractBuilding(string classroom)
        {
            if (string.IsNullOrEmpty(classroom) || classroom.Length < 2) return classroom;
            return classroom[1].ToString();
        }

        private void LoadComprehensiveFilters()
        {
        }

        private async System.Threading.Tasks.Task PreloadAndLoadFiltersAsync()
        {
            await PreloadCacheAsync();
        }

        private void CompFilter_TextChanged(AutoSuggestBox sender, AutoSuggestBoxTextChangedEventArgs args)
        {
            if (args.Reason != AutoSuggestionBoxTextChangeReason.UserInput) return;

            string text = sender.Text.Trim();
            if (text.Length < 2)
            {
                sender.ItemsSource = null;
                return;
            }

            if (!_cacheLoaded) return;

            var q = text.ToLowerInvariant();
            if (sender == CompInstructorBox)
            {
                sender.ItemsSource = _allCoursesCache
                    .Select(c => c.Instructor).Distinct()
                    .Where(i => i.ToLowerInvariant().Contains(q))
                    .OrderBy(i => i).Take(10).ToList();
            }
            else if (sender == CompCodeBox)
            {
                sender.ItemsSource = _allCoursesCache
                    .Select(c => c.Code).Distinct()
                    .Where(c => c.ToLowerInvariant().Contains(q))
                    .OrderBy(c => c).Take(10).ToList();
            }
            else if (sender == CompClassroomBox)
            {
                sender.ItemsSource = _allCoursesCache
                    .Select(c => c.Classroom).Distinct()
                    .Where(c => c.ToLowerInvariant().Contains(q))
                    .OrderBy(c => c).Take(10).ToList();
            }
        }

        private void CompInstructor_Chosen(AutoSuggestBox sender, AutoSuggestBoxSuggestionChosenEventArgs args)
        {
            if (args.SelectedItem is string s) sender.Text = s;
        }

        private void CompCode_Chosen(AutoSuggestBox sender, AutoSuggestBoxSuggestionChosenEventArgs args)
        {
            if (args.SelectedItem is string s) sender.Text = s;
        }

        private void CompClassroom_Chosen(AutoSuggestBox sender, AutoSuggestBoxSuggestionChosenEventArgs args)
        {
            if (args.SelectedItem is string s) sender.Text = s;
        }

        // ─── Timetable logic ───

        private CourseDisplayItem WrapCourse(Course c)
        {
            bool isBlocked = _mainWindow?.Network.BlockedCourses.Contains(c.Code + "|" + c.Section) == true;
            if (isBlocked)
            {
                return new CourseDisplayItem
                {
                    Course = c, CanAdd = false, AddButtonText = "Blocked",
                    ButtonStyle = "Grey", IsBlocked = true
                };
            }

            bool codeSelected = _selectedCourses.Any(sc => sc.Code == c.Code);
            bool timeClash = !codeSelected && HasTimeConflict(c);

            // Check must: prerequisite not yet selected (any comma-separated code missing)
            bool missingPrereq = !codeSelected && !timeClash &&
                !string.IsNullOrEmpty(c.Must) &&
                c.Must.Split(',').Any(m => !string.IsNullOrWhiteSpace(m) &&
                    !_selectedCourses.Any(sc => sc.Code == m.Trim()));

            // Check mustnot: forbidden course already selected (any comma-separated code present)
            bool forbiddenSelected = !codeSelected && !timeClash &&
                !string.IsNullOrEmpty(c.MustNot) &&
                c.MustNot.Split(',').Any(m => !string.IsNullOrWhiteSpace(m) &&
                    _selectedCourses.Any(sc => sc.Code == m.Trim()));

            string style = "Green";
            string text = "Add to Timetable";
            bool canAdd = true;
            string jumpTo = "";

            if (codeSelected)
            {
                style = "Grey"; text = "Selected"; canAdd = false;
            }
            else if (timeClash)
            {
                style = "Grey"; text = "Time Clash"; canAdd = false;
            }
            else if (forbiddenSelected)
            {
                style = "Red"; text = "Course Clash"; canAdd = false;
                jumpTo = c.MustNot;
            }
            else if (missingPrereq)
            {
                style = "Yellow"; text = "Course Requirement"; canAdd = false;
                jumpTo = c.Must;
            }

            return new CourseDisplayItem
            {
                Course = c,
                CanAdd = canAdd,
                AddButtonText = text,
                ButtonStyle = style,
                JumpToCode = jumpTo
            };
        }

        private void RefreshButtonStates()
        {
            var saved = _results.Select(r => r.Course).ToList();
            SetResults(saved.Select(WrapCourse).ToList());
        }

        private bool HasTimeConflict(Course c)
        {
            if (string.IsNullOrEmpty(c.StartTime) || string.IsNullOrEmpty(c.EndTime)) return false;
            return _selectedCourses.Any(sc =>
                sc.Day.Equals(c.Day, StringComparison.OrdinalIgnoreCase) &&
                TimeOverlaps(sc.StartTime, sc.EndTime, c.StartTime, c.EndTime));
        }

        private static bool TimeOverlaps(string s1, string e1, string s2, string e2)
        {
            if (!TimeSpan.TryParse(s1, out var start1) || !TimeSpan.TryParse(e1, out var end1) ||
                !TimeSpan.TryParse(s2, out var start2) || !TimeSpan.TryParse(e2, out var end2)) return false;
            return start1 < end2 && start2 < end1;
        }

        private async void AddToTimetable_Click(object sender, RoutedEventArgs e)
        {
            if (sender is Button btn && btn.Tag is CourseDisplayItem item)
            {
                // Jump to course on yellow/red buttons
                if (!string.IsNullOrEmpty(item.JumpToCode))
                {
                    foreach (var child in SearchType.Children)
                    {
                        if (child is RadioButton rb && rb.Tag?.ToString() == "Course")
                        {
                            rb.IsChecked = true;
                            break;
                        }
                    }

                    var codes = item.JumpToCode.Split(',');
                    SearchBox.Text = item.JumpToCode;

                    _results.Clear();
                    var allResults = new List<Course>();
                    foreach (var raw in codes)
                    {
                        var code = raw.Trim();
                        if (string.IsNullOrEmpty(code)) continue;
                        var resp = await _mainWindow!.Network.QueryByCourseAsync(code);
                        if (resp.Status == ResponseStatus.Success)
                            allResults.AddRange(resp.Courses);
                    }

                    if (allResults.Any())
                    {
                        // Deduplicate by code+section
                        var unique = allResults.GroupBy(c => c.Code + c.Section).Select(g => g.First()).ToList();
                        foreach (var c in unique) _results.Add(WrapCourse(c));
                        ShowStatus($"Found {unique.Count} course(s)", InfoBarSeverity.Success);
                    }
                    else
                    {
                        ShowStatus("No courses found.", InfoBarSeverity.Warning);
                    }
                    return;
                }
                if (!item.CanAdd) return;
                _selectedCourses.Add(item.Course);
                ShowStatus($"Added {item.Course.Code} ({item.Course.Section}) to timetable", InfoBarSeverity.Success);
            }
        }

        private void ClearTimetable_Click(object sender, RoutedEventArgs e)
        {
            _selectedCourses.Clear();
            RenderTimetable();
            ShowStatus("Timetable cleared", InfoBarSeverity.Informational);
        }

        private void ReturnToClasses_Click(object sender, RoutedEventArgs e)
        {
            foreach (var child in SearchType.Children)
            {
                if (child is RadioButton rb && rb.Tag?.ToString() == "Course")
                {
                    rb.IsChecked = true;
                    break;
                }
            }
        }

        // ─── Timetable rendering ───

        private static readonly string[] Days = { "Mon", "Tue", "Wed", "Thu", "Fri" };
        private const int StartHour = 8;
        private const int EndHour = 22;
        private const int TotalHours = EndHour - StartHour;

        private void RenderTimetable()
        {
            var grid = TimetableGrid;
            grid.Children.Clear();
            grid.RowDefinitions.Clear();
            grid.ColumnDefinitions.Clear();

            // Column 0: time labels, Columns 1-5: Mon-Fri
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(56) });
            for (int i = 0; i < 5; i++)
                grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

            // Row 0: header, Rows 1..TotalHours: hour rows
            grid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(32) });
            for (int i = 0; i < TotalHours; i++)
                grid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(48) });

            // Header: empty top-left + day names
            for (int d = 0; d < 5; d++)
            {
                var tb = new TextBlock
                {
                    Text = Days[d],
                    FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
                    HorizontalAlignment = HorizontalAlignment.Center,
                    VerticalAlignment = VerticalAlignment.Center
                };
                Grid.SetColumn(tb, d + 1);
                Grid.SetRow(tb, 0);
                grid.Children.Add(tb);
            }

            // Time labels + grid lines
            var gridLineBrush = new SolidColorBrush(C(40, 0, 0, 0));
            for (int h = 0; h < TotalHours; h++)
            {
                int row = h + 1;
                var label = new TextBlock
                {
                    Text = $"{StartHour + h}:00",
                    FontSize = 11,
                    Foreground = new SolidColorBrush(Microsoft.UI.Colors.Gray),
                    HorizontalAlignment = HorizontalAlignment.Right,
                    VerticalAlignment = VerticalAlignment.Top,
                    Margin = new Thickness(0, 0, 6, 0)
                };
                Grid.SetColumn(label, 0);
                Grid.SetRow(label, row);
                grid.Children.Add(label);

                // Horizontal grid lines
                for (int d = 0; d < 5; d++)
                {
                    var line = new Border
                    {
                        BorderBrush = gridLineBrush,
                        BorderThickness = new Thickness(0, 1, 0, 0)
                    };
                    Grid.SetColumn(line, d + 1);
                    Grid.SetRow(line, row);
                    grid.Children.Add(line);
                }
            }

            // Course blocks
            for (int i = 0; i < _selectedCourses.Count; i++)
            {
                var c = _selectedCourses[i];
                int colIdx = Array.FindIndex(Days, d => d.Equals(c.Day, StringComparison.OrdinalIgnoreCase));
                if (colIdx < 0) continue;

                if (!TimeSpan.TryParse(c.StartTime, out var start) || !TimeSpan.TryParse(c.EndTime, out var end))
                    continue;

                int startRow = (int)(start.TotalHours - StartHour);
                int endRow = (int)(end.TotalHours - StartHour) + (end.Minutes > 0 ? 1 : 0);
                if (startRow < 0) startRow = 0;
                if (endRow > TotalHours) endRow = TotalHours;
                int span = endRow - startRow;
                if (span <= 0) continue;

                var brush = CourseBrushes[i % CourseBrushes.Length];
                var block = new Border
                {
                    Background = brush,
                    CornerRadius = new CornerRadius(4),
                    Padding = new Thickness(4, 2, 4, 2),
                    Margin = new Thickness(2, 1, 2, 1),
                    Child = new StackPanel
                    {
                        Children =
                        {
                            new TextBlock { Text = $"{c.Code} ({c.Section})", FontSize = 11, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, Foreground = CourseTextBrush },
                            new TextBlock { Text = c.Classroom, FontSize = 10, Foreground = CourseTextBrush }
                        }
                    }
                };

                Grid.SetColumn(block, colIdx + 1);
                Grid.SetRow(block, startRow + 1);
                Grid.SetRowSpan(block, span);
                grid.Children.Add(block);
            }
        }

        private async void ExportTimetable_Click(object sender, RoutedEventArgs e)
        {
            try
            {
                var renderTarget = new RenderTargetBitmap();
                await renderTarget.RenderAsync(TimetableBorder);

                var picker = new FileSavePicker();
                picker.SuggestedStartLocation = PickerLocationId.PicturesLibrary;
                picker.SuggestedFileName = "MyTimetable";
                picker.FileTypeChoices.Add("PNG Image", new List<string> { ".png" });

                var hwnd = WinRT.Interop.WindowNative.GetWindowHandle(App.MainWindow);
                WinRT.Interop.InitializeWithWindow.Initialize(picker, hwnd);

                var file = await picker.PickSaveFileAsync();
                if (file == null) return;

                using var stream = await file.OpenAsync(FileAccessMode.ReadWrite);
                var encoder = await Windows.Graphics.Imaging.BitmapEncoder.CreateAsync(
                    Windows.Graphics.Imaging.BitmapEncoder.PngEncoderId, stream);

                var pixels = await renderTarget.GetPixelsAsync();
                var data = new byte[pixels.Length];
                using (var reader = DataReader.FromBuffer(pixels))
                    reader.ReadBytes(data);

                encoder.SetPixelData(
                    Windows.Graphics.Imaging.BitmapPixelFormat.Bgra8,
                    Windows.Graphics.Imaging.BitmapAlphaMode.Premultiplied,
                    (uint)renderTarget.PixelWidth, (uint)renderTarget.PixelHeight,
                    96.0, 96.0, data);
                await encoder.FlushAsync();
                ShowStatus($"Exported to {file.Path}", InfoBarSeverity.Success);
            }
            catch (Exception ex)
            {
                ShowStatus($"Export failed: {ex.Message}", InfoBarSeverity.Error);
            }
        }

        private async void ExportPdf_Click(object sender, RoutedEventArgs e)
        {
            try
            {
                var renderTarget = new RenderTargetBitmap();
                await renderTarget.RenderAsync(TimetableBorder);

                var picker = new FileSavePicker();
                picker.SuggestedStartLocation = PickerLocationId.DocumentsLibrary;
                picker.SuggestedFileName = "MyTimetable";
                picker.FileTypeChoices.Add("PDF Document", new List<string> { ".pdf" });

                var hwnd = WinRT.Interop.WindowNative.GetWindowHandle(App.MainWindow);
                WinRT.Interop.InitializeWithWindow.Initialize(picker, hwnd);

                var file = await picker.PickSaveFileAsync();
                if (file == null) return;

                var pixels = await renderTarget.GetPixelsAsync();
                var bgraData = new byte[pixels.Length];
                using (var reader = DataReader.FromBuffer(pixels))
                    reader.ReadBytes(bgraData);

                uint width = (uint)renderTarget.PixelWidth;
                uint height = (uint)renderTarget.PixelHeight;

                var rgbData = BgraToRgb(bgraData, width, height);
                var pdfBytes = BuildPdf(rgbData, width, height);
                await FileIO.WriteBytesAsync(file, pdfBytes);

                ShowStatus($"Exported to {file.Path}", InfoBarSeverity.Success);
            }
            catch (Exception ex)
            {
                ShowStatus($"Export failed: {ex.Message}", InfoBarSeverity.Error);
            }
        }

        private static byte[] BgraToRgb(byte[] bgra, uint width, uint height)
        {
            var rgb = new byte[width * height * 3];
            for (int i = 0; i < width * height; i++)
            {
                rgb[i * 3 + 0] = bgra[i * 4 + 2];
                rgb[i * 3 + 1] = bgra[i * 4 + 1];
                rgb[i * 3 + 2] = bgra[i * 4 + 0];
            }
            return rgb;
        }

        private static byte[] BuildPdf(byte[] rgbData, uint width, uint height)
        {
            double pageWidth = width * 72.0 / 96.0;
            double pageHeight = height * 72.0 / 96.0;

            byte[] compressedImage;
            using (var rawMs = new MemoryStream(rgbData))
            using (var compMs = new MemoryStream())
            {
                using (var ds = new DeflateStream(compMs, CompressionLevel.Optimal, leaveOpen: true))
                    rawMs.CopyTo(ds);
                compMs.Position = 0;
                compressedImage = compMs.ToArray();
            }

            using var ms = new MemoryStream();
            var offsets = new List<long>();

            void Write(string s)
            {
                var buf = Encoding.ASCII.GetBytes(s);
                ms.Write(buf, 0, buf.Length);
            }

            Write("%PDF-1.4\n");

            offsets.Add(ms.Position);
            Write("1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n");

            offsets.Add(ms.Position);
            Write("2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n");

            offsets.Add(ms.Position);
            Write($"3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {pageWidth:F2} {pageHeight:F2}] /Contents 4 0 R /Resources << /XObject << /Img1 5 0 R >> >> >>\nendobj\n");

            var contentStr = $"q {pageWidth:F2} 0 0 {pageHeight:F2} 0 0 cm /Img1 Do Q\n";
            var contentBytes = Encoding.ASCII.GetBytes(contentStr);

            offsets.Add(ms.Position);
            Write($"4 0 obj\n<< /Length {contentBytes.Length} >>\nstream\n");
            ms.Write(contentBytes, 0, contentBytes.Length);
            Write("\nendstream\nendobj\n");

            offsets.Add(ms.Position);
            Write($"5 0 obj\n<< /Type /XObject /Subtype /Image /Width {width} /Height {height} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode /Length {compressedImage.Length} >>\nstream\n");
            ms.Write(compressedImage, 0, compressedImage.Length);
            Write("\nendstream\nendobj\n");

            long xrefOffset = ms.Position;
            Write($"xref\n0 {offsets.Count + 1}\n");
            Write("0000000000 65535 f \n");
            foreach (var off in offsets)
                Write($"{off:D10} 00000 n \n");

            Write($"trailer\n<< /Size {offsets.Count + 1} /Root 1 0 R >>\nstartxref\n{xrefOffset}\n%%EOF\n");

            return ms.ToArray();
        }

        // ─── Utility ───

        private void AddBtn_DataContextChanged(FrameworkElement sender, DataContextChangedEventArgs args)
        {
            var btn = sender as Button;
            if (btn == null) return;
            // Defer to next frame so Tag binding is updated before we read it
            DispatcherQueue.TryEnqueue(() =>
            {
                if (btn.Tag is CourseDisplayItem item)
                {
                    switch (item.ButtonStyle)
                    {
                        case "Green":
                            btn.Background = new SolidColorBrush(C(180, 52, 168, 83));
                            btn.Foreground = new SolidColorBrush(C(255, 255, 255, 255));
                            btn.IsEnabled = true;
                            break;
                        case "Yellow":
                            btn.Background = new SolidColorBrush(C(200, 251, 188, 4));
                            btn.Foreground = new SolidColorBrush(C(255, 0, 0, 0));
                            btn.IsEnabled = true;
                            break;
                        case "Red":
                            btn.Background = new SolidColorBrush(C(200, 234, 67, 53));
                            btn.Foreground = new SolidColorBrush(C(255, 255, 255, 255));
                            btn.IsEnabled = true;
                            break;
                        default: // Grey (Selected / Time Clash)
                            btn.Background = new SolidColorBrush(C(200, 200, 200, 200));
                            btn.Foreground = new SolidColorBrush(C(255, 128, 128, 128));
                            btn.IsEnabled = false;
                            break;
                    }
                }
            });
        }

        private void Logout_Click(object sender, RoutedEventArgs e)
        {
            _selectedCourses.Clear();
            _mainWindow?.Network.Disconnect();
            _mainWindow?.NavigateToLogin();
        }

        private async void ChangePassword_Click(object sender, RoutedEventArgs e)
        {
            if (_mainWindow == null) return;

            var newPasswordBox = new PasswordBox { Header = "New Password", PlaceholderText = "Enter new password" };
            var confirmBox = new PasswordBox { Header = "Confirm Password", PlaceholderText = "Re-enter new password" };
            var stack = new StackPanel { Spacing = 12 };
            stack.Children.Add(newPasswordBox);
            stack.Children.Add(confirmBox);

            var dialog = new ContentDialog
            {
                Title = "Change Password",
                Content = stack,
                PrimaryButtonText = "Update",
                CloseButtonText = "Cancel",
                XamlRoot = this.XamlRoot
            };

            var result = await dialog.ShowAsync();
            if (result == ContentDialogResult.Primary)
            {
                string newPw = newPasswordBox.Password;
                string confirmPw = confirmBox.Password;

                if (string.IsNullOrEmpty(newPw))
                {
                    ShowStatus("Password cannot be empty.", InfoBarSeverity.Warning);
                    return;
                }
                if (newPw != confirmPw)
                {
                    ShowStatus("Passwords do not match.", InfoBarSeverity.Warning);
                    return;
                }

                var resp = await _mainWindow.Network.UpdateProfileAsync(null, newPw);
                ShowStatus(resp.Status == ResponseStatus.Success
                    ? "Password updated!"
                    : $"Failed: {resp.Message}",
                    resp.Status == ResponseStatus.Success
                        ? InfoBarSeverity.Success : InfoBarSeverity.Error);
            }
        }

        private async void Block_Click(object sender, RoutedEventArgs e)
        {
            if (sender is Button btn && btn.Tag is CourseDisplayItem item && !item.IsBlocked)
            {
                var resp = await _mainWindow!.Network.BlockCourseAsync(item.Course.Code, item.Course.Section);
                if (resp.Status == ResponseStatus.Success)
                {
                    ShowStatus($"Blocked {item.Course.Code} ({item.Course.Section})", InfoBarSeverity.Informational);
                    RefreshButtonStates();
                }
            }
        }

        private void BlockBtn_DataContextChanged(FrameworkElement sender, DataContextChangedEventArgs args)
        {
            var btn = sender as Button;
            if (btn == null) return;
            DispatcherQueue.TryEnqueue(() =>
            {
                if (btn.Tag is CourseDisplayItem item)
                {
                    if (item.IsBlocked)
                    {
                        btn.Background = new SolidColorBrush(C(200, 200, 200, 200));
                        btn.Foreground = new SolidColorBrush(C(255, 128, 128, 128));
                        btn.Content = "Blocked";
                        btn.IsEnabled = false;
                    }
                    else
                    {
                        btn.Background = new SolidColorBrush(C(220, 234, 67, 53));
                        btn.Foreground = new SolidColorBrush(C(255, 255, 255, 255));
                        btn.Content = "Block";
                        btn.IsEnabled = true;
                    }
                }
            });
        }

        private async void Unblock_Click(object sender, RoutedEventArgs e)
        {
            var blocked = _mainWindow?.Network.BlockedCourses;
            if (blocked == null || blocked.Count == 0)
            {
                ShowStatus("No blocked courses", InfoBarSeverity.Informational);
                return;
            }

            var panel = new StackPanel { Spacing = 8 };
            var checkboxes = new List<(CheckBox cb, string key)>();

            foreach (var key in blocked.ToList())
            {
                var parts = key.Split('|');
                var cb = new CheckBox { Content = $"{parts[0]} ({(parts.Length > 1 ? parts[1] : "")})", IsChecked = true };
                checkboxes.Add((cb, key));
                panel.Children.Add(cb);
            }

            var dialog = new ContentDialog
            {
                Title = "Blocked Courses",
                Content = new ScrollViewer { Content = panel, MaxHeight = 400 },
                PrimaryButtonText = "Unblock Selected",
                CloseButtonText = "Cancel",
                XamlRoot = this.XamlRoot
            };

            var result = await dialog.ShowAsync();
            if (result == ContentDialogResult.Primary)
            {
                foreach (var (cb, key) in checkboxes)
                {
                    if (cb.IsChecked == true)
                    {
                        var parts = key.Split('|');
                        await _mainWindow!.Network.UnblockCourseAsync(parts[0], parts.Length > 1 ? parts[1] : "");
                    }
                }
                ShowStatus("Courses unblocked", InfoBarSeverity.Success);
                RefreshButtonStates();
            }
        }

        // ─── ASK AI ───

        private async void AskAi_Click(object sender, RoutedEventArgs e)
        {
            string? choice = await ShowTypeChoiceDialog();
            if (choice == null) return;

            if (choice == "pal")
            {
                await ShowCoursePalDialog();
                return;
            }

            bool isTeacher = choice == "teacher";

            string? selectedName = await ShowNameSelectionDialog(isTeacher);
            if (string.IsNullOrEmpty(selectedName)) return;

            await ShowAiResultDialog(isTeacher, selectedName);
        }

        private async Task<string?> ShowTypeChoiceDialog()
        {
            var tcs = new TaskCompletionSource<string?>();

            var teacherBtn = new Button
            {
                Content = "ASK Teacher",
                Style = (Style)App.Current.Resources["AccentButtonStyle"],
                HorizontalAlignment = HorizontalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, 8, 0, 4)
            };

            var courseBtn = new Button
            {
                Content = "ASK Course",
                Style = (Style)App.Current.Resources["AccentButtonStyle"],
                HorizontalAlignment = HorizontalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, 4, 0, 4)
            };

            var palBtn = new Button
            {
                Content = "AI Course Pal",
                HorizontalAlignment = HorizontalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, 4, 0, 8),
                CornerRadius = new CornerRadius(6),
                Padding = new Thickness(16, 8, 16, 8)
            };
            palBtn.Background = new LinearGradientBrush
            {
                StartPoint = new Windows.Foundation.Point(0, 0),
                EndPoint = new Windows.Foundation.Point(1, 1),
                GradientStops = new GradientStopCollection
                {
                    new GradientStop { Color = Color.FromArgb(255, 0, 200, 150), Offset = 0.0 },
                    new GradientStop { Color = Color.FromArgb(255, 0, 150, 200), Offset = 1.0 }
                }
            };
            palBtn.Foreground = new SolidColorBrush(Microsoft.UI.Colors.White);

            teacherBtn.Click += (s, e) => { tcs.TrySetResult("teacher"); };
            courseBtn.Click += (s, e) => { tcs.TrySetResult("course"); };
            palBtn.Click += (s, e) => { tcs.TrySetResult("pal"); };

            var dialog = new ContentDialog
            {
                Title = "ASK AI",
                Content = new StackPanel { Children = { teacherBtn, courseBtn, palBtn } },
                CloseButtonText = "Cancel",
                XamlRoot = this.XamlRoot
            };

            dialog.CloseButtonClick += (s, e) => tcs.TrySetResult(null);

            _ = dialog.ShowAsync();
            var result = await tcs.Task;
            dialog.Hide();
            return result;
        }

        private async Task<string?> ShowNameSelectionDialog(bool isTeacher)
        {
            var tcs = new TaskCompletionSource<string?>();

            var suggestBox = new AutoSuggestBox
            {
                PlaceholderText = isTeacher ? "Type instructor name..." : "Type course code or name...",
                Width = 400,
                HorizontalAlignment = HorizontalAlignment.Stretch
            };

            var askBtn = new Button
            {
                Content = "Ask AI",
                Style = (Style)App.Current.Resources["AccentButtonStyle"],
                HorizontalAlignment = HorizontalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, 12, 0, 0),
                IsEnabled = false
            };

            string selected = "";

            suggestBox.TextChanged += (s, args) =>
            {
                if (args.Reason != AutoSuggestionBoxTextChangeReason.UserInput) return;
                string text = suggestBox.Text.Trim();
                if (text.Length < 2) { suggestBox.ItemsSource = null; return; }

                _ = PreloadCacheAsync();
                if (_cacheLoaded)
                {
                    if (isTeacher)
                    {
                        var names = _allCoursesCache
                            .Where(c => c.Instructor.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0)
                            .Select(c => c.Instructor)
                            .Distinct()
                            .ToList();
                        suggestBox.ItemsSource = names;
                    }
                    else
                    {
                        var codes = _allCoursesCache
                            .Where(c =>
                                c.Code.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0 ||
                                c.Title.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0)
                            .Select(c => $"{c.Code} - {c.Title}")
                            .Distinct()
                            .ToList();
                        suggestBox.ItemsSource = codes;
                    }
                }
            };

            suggestBox.SuggestionChosen += (s, args) =>
            {
                if (args.SelectedItem is string item)
                {
                    selected = isTeacher ? item : item.Split(" - ")[0].Trim();
                    suggestBox.Text = selected;
                    askBtn.IsEnabled = true;
                }
            };

            askBtn.Click += (s, e) =>
            {
                if (!string.IsNullOrEmpty(selected)) tcs.TrySetResult(selected);
            };

            var dialog = new ContentDialog
            {
                Title = isTeacher ? "Select Teacher" : "Select Course",
                Content = new StackPanel { Children = { suggestBox, askBtn } },
                CloseButtonText = "Cancel",
                XamlRoot = this.XamlRoot
            };

            dialog.CloseButtonClick += (s, e) => tcs.TrySetResult(null);

            _ = dialog.ShowAsync();
            var result = await tcs.Task;
            dialog.Hide();
            return result;
        }

        private async Task ShowAiResultDialog(bool isTeacher, string name)
        {
            var resultBox = new TextBox
            {
                IsReadOnly = true,
                PlaceholderText = "AI Thinking...",
                TextWrapping = TextWrapping.Wrap,
                AcceptsReturn = true,
                MinHeight = 300,
                MaxHeight = 400,
                Width = 480
            };
            ScrollViewer.SetVerticalScrollBarVisibility(resultBox, ScrollBarVisibility.Auto);

            var dialog = new ContentDialog
            {
                Title = isTeacher ? $"About {name}" : $"About Course {name}",
                Content = resultBox,
                CloseButtonText = "Close",
                XamlRoot = this.XamlRoot
            };

            _ = dialog.ShowAsync();

            try
            {
                if (isTeacher)
                {
                    var courses = _cacheLoaded
                        ? _allCoursesCache.Where(c => c.Instructor.Equals(name, StringComparison.OrdinalIgnoreCase)).ToList()
                        : new List<Course>();
                    var courseCtx = courses.Count > 0
                        ? string.Join(", ", courses.Select(c => $"{c.Code} {c.Title} ({c.Section})"))
                        : "";
                    var answer = await AiService.AskAboutTeacherAsync(name, courseCtx);
                    resultBox.Text = answer;
                }
                else
                {
                    var course = _cacheLoaded
                        ? _allCoursesCache.FirstOrDefault(c => c.Code.Equals(name, StringComparison.OrdinalIgnoreCase))
                        : null;
                    var title = course?.Title ?? name;
                    var answer = await AiService.AskAboutCourseAsync(name, title);
                    resultBox.Text = answer;
                }
            }
            catch (Exception ex)
            {
                resultBox.Text = $"AI request failed: {ex.Message}";
            }
        }

        private async Task ShowCoursePalDialog()
        {
            if (_mainWindow == null) return;

            var conversationHistory = new List<(string role, string text)>();

            var outputBox = new TextBox
            {
                IsReadOnly = true,
                TextWrapping = TextWrapping.Wrap,
                AcceptsReturn = true,
                MinHeight = 300,
                MaxHeight = 450,
                Width = 560,
                FontFamily = new FontFamily("Cascadia Code, Consolas, Courier New"),
                FontSize = 13,
                Background = new SolidColorBrush(Color.FromArgb(255, 30, 30, 30)),
                Foreground = new SolidColorBrush(Color.FromArgb(255, 0, 230, 118)),
                Padding = new Thickness(12),
                CornerRadius = new CornerRadius(6),
                Text = "AI Course Pal v1.0\n" +
                       "========================\n"
            };
            ScrollViewer.SetVerticalScrollBarVisibility(outputBox, ScrollBarVisibility.Auto);

            var inputBox = new TextBox
            {
                PlaceholderText = "Type your course request here...",
                FontFamily = new FontFamily("Cascadia Code, Consolas, Courier New"),
                FontSize = 13,
                Width = 330,
                Background = new SolidColorBrush(Color.FromArgb(255, 40, 40, 40)),
                Foreground = new SolidColorBrush(Microsoft.UI.Colors.White),
                Padding = new Thickness(8),
                CornerRadius = new CornerRadius(4)
            };

            var submitBtn = new Button
            {
                Content = "Submit",
                CornerRadius = new CornerRadius(4),
                Padding = new Thickness(16, 6, 16, 6),
                Background = new SolidColorBrush(Color.FromArgb(255, 0, 150, 136)),
                Foreground = new SolidColorBrush(Microsoft.UI.Colors.White)
            };

            var inputPanel = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                Spacing = 8,
                Margin = new Thickness(0, 8, 0, 12)
            };
            inputPanel.Children.Add(inputBox);
            inputPanel.Children.Add(submitBtn);

            var confirmTcs = new TaskCompletionSource<bool?>();
            var confirmText = new TextBlock
            {
                TextWrapping = TextWrapping.Wrap,
                MaxWidth = 600,
                Foreground = new SolidColorBrush(Color.FromArgb(255, 0, 230, 118)),
                FontFamily = new FontFamily("Cascadia Code, Consolas, Courier New"),
                FontSize = 13,
                Margin = new Thickness(0, 0, 0, 4)
            };
            var yesBtn = new Button
            {
                Content = "Yes",
                CornerRadius = new CornerRadius(4),
                Padding = new Thickness(16, 4, 16, 4),
                Margin = new Thickness(0, 0, 8, 0),
                Background = new SolidColorBrush(Color.FromArgb(255, 0, 150, 136)),
                Foreground = new SolidColorBrush(Microsoft.UI.Colors.White)
            };
            var noBtn = new Button
            {
                Content = "No",
                CornerRadius = new CornerRadius(4),
                Padding = new Thickness(16, 4, 16, 4),
                Background = new SolidColorBrush(Color.FromArgb(255, 80, 80, 80)),
                Foreground = new SolidColorBrush(Microsoft.UI.Colors.White)
            };
            var confirmPanel = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                Spacing = 0,
                Margin = new Thickness(0, 4, 0, 8),
                Visibility = Visibility.Collapsed
            };
            confirmPanel.Children.Add(confirmText);
            confirmPanel.Children.Add(yesBtn);
            confirmPanel.Children.Add(noBtn);

            yesBtn.Click += (s, e) =>
            {
                confirmPanel.Visibility = Visibility.Collapsed;
                confirmTcs.TrySetResult(true);
            };
            noBtn.Click += (s, e) =>
            {
                confirmPanel.Visibility = Visibility.Collapsed;
                confirmTcs.TrySetResult(false);
            };

            Func<string, Task<bool?>> showConfirm = async (string message) =>
            {
                confirmText.Text = message;
                confirmPanel.Visibility = Visibility.Visible;
                var result = await confirmTcs.Task;
                confirmTcs = new TaskCompletionSource<bool?>();
                return result;
            };

            var mainPanel = new StackPanel { Spacing = 0, Padding = new Thickness(0, 0, 0, 4) };
            mainPanel.Children.Add(outputBox);
            mainPanel.Children.Add(confirmPanel);
            mainPanel.Children.Add(inputPanel);

            var dialog = new ContentDialog
            {
                Title = "AI Course Pal",
                CloseButtonText = "Close",
                Content = mainPanel,
                XamlRoot = this.XamlRoot
            };

            bool processing = false;

            inputBox.KeyDown += (s, e) =>
            {
                if (e.Key == Windows.System.VirtualKey.Enter && !processing)
                {
                    e.Handled = true;
                    var text = inputBox.Text.Trim();
                    if (string.IsNullOrWhiteSpace(text)) return;
                    processing = true;
                    inputBox.IsEnabled = false;
                    submitBtn.IsEnabled = false;
                    inputBox.Text = "";
                    var _ = ProcessCoursePalRequest(text, outputBox, conversationHistory, showConfirm, () =>
                    {
                        processing = false;
                        inputBox.IsEnabled = true;
                        submitBtn.IsEnabled = true;
                        inputBox.Focus(FocusState.Programmatic);
                    });
                }
            };

            submitBtn.Click += (s, e) =>
            {
                if (processing) return;
                var text = inputBox.Text.Trim();
                if (string.IsNullOrWhiteSpace(text)) return;
                processing = true;
                inputBox.IsEnabled = false;
                submitBtn.IsEnabled = false;
                inputBox.Text = "";
                var _ = ProcessCoursePalRequest(text, outputBox, conversationHistory, showConfirm, () =>
                {
                    processing = false;
                    inputBox.IsEnabled = true;
                    submitBtn.IsEnabled = true;
                    inputBox.Focus(FocusState.Programmatic);
                });
            };

            _ = dialog.ShowAsync();
        }

        private async Task ProcessCoursePalRequest(string userInput, TextBox outputBox, List<(string role, string text)> conversationHistory, Func<string, Task<bool?>> showConfirm, Action onComplete)
        {
            if (string.IsNullOrWhiteSpace(userInput))
            {
                AppendOutput(outputBox, "\n[ERROR] Empty input. Please try again.\n");
                onComplete();
                return;
            }

            AppendOutput(outputBox, $"\n> {userInput}\n\nProcessing...\n");

            try
            {
                await PreloadCacheAsync();

                var systemPrompt = BuildCoursePalSystemPrompt();
                var userMessage = BuildCoursePalUserMessage(userInput);

                conversationHistory.Add(("user", userMessage));

                var aiResponse = await AiService.AskCoursePalAsync(systemPrompt, conversationHistory);

                conversationHistory.Add(("assistant", aiResponse));

                var (results, queriedCourses) = await ExecuteCoursePalActions(aiResponse, outputBox, showConfirm);

                if (queriedCourses.Count > 0)
                {
                    AppendOutput(outputBox, $"\nFound {queriedCourses.Count} course(s), deciding which to operate on...\n");

                    var followUp = BuildFollowUpMessage(queriedCourses, userInput);
                    conversationHistory.Add(("user", followUp));

                    var followUpResponse = await AiService.AskCoursePalAsync(systemPrompt, conversationHistory);
                    conversationHistory.Add(("assistant", followUpResponse));

                    var (followUpResults, _) = await ExecuteCoursePalActions(followUpResponse, outputBox, showConfirm);
                    results += followUpResults;
                }

                AppendOutput(outputBox, $"\n--- Results ---\n{results}\n");
            }
            catch (Exception ex)
            {
                AppendOutput(outputBox, $"\n[ERROR] {ex.Message}\n");
            }

            onComplete();
        }

        private string BuildCoursePalSystemPrompt()
        {
            var md = AiService.LoadForLlmMarkdown();

            var timetableInfo = new StringBuilder();
            timetableInfo.AppendLine("\n\n## Current User Context\n");
            timetableInfo.AppendLine("### Current Timetable:");
            if (_selectedCourses.Count == 0)
            {
                timetableInfo.AppendLine("(empty - no courses selected)");
            }
            else
            {
                timetableInfo.AppendLine("```json");
                timetableInfo.AppendLine(JsonSerializer.Serialize(
                    _selectedCourses.Select(c => new
                    {
                        code = c.Code,
                        section = c.Section,
                        title = c.Title,
                        instructor = c.Instructor,
                        day = c.Day,
                        start_time = c.StartTime,
                        end_time = c.EndTime,
                        classroom = c.Classroom,
                        must = c.Must,
                        mustnot = c.MustNot
                    }).ToList(), new JsonSerializerOptions { WriteIndented = true }));
                timetableInfo.AppendLine("```");
            }

            timetableInfo.AppendLine("\n### Blocked Courses:");
            if (_mainWindow?.Network.BlockedCourses.Count > 0)
            {
                timetableInfo.AppendLine("```json");
                timetableInfo.AppendLine(JsonSerializer.Serialize(
                    _mainWindow.Network.BlockedCourses.ToList(), new JsonSerializerOptions { WriteIndented = true }));
                timetableInfo.AppendLine("```");
            }
            else
            {
                timetableInfo.AppendLine("(none)");
            }

            timetableInfo.AppendLine("\n\nIMPORTANT: You MUST respond with ONLY a valid JSON object containing an `actions` array. Do not include any other text outside the JSON.");

            return md + timetableInfo.ToString();
        }

        private string BuildCoursePalUserMessage(string userInput)
        {
            var msg = new StringBuilder();
            msg.AppendLine($"User request: {userInput}");
            msg.AppendLine();
            msg.AppendLine("Respond with a JSON object containing the actions to take. Example format:");
            msg.AppendLine(@"{""actions"":[{""type"":""query"",""method"":""query_by_course"",""code"":""COMP""}]}");
            return msg.ToString();
        }

        private string BuildFollowUpMessage(List<Course> queriedCourses, string originalRequest)
        {
            var msg = new StringBuilder();
            msg.AppendLine($"The query returned the following courses. Based on the user's original request: \"{originalRequest}\", decide which courses to add/remove/block/clear. Respond with actions.");
            msg.AppendLine();
            msg.AppendLine("Queried courses:");
            msg.AppendLine("```json");
            msg.AppendLine(JsonSerializer.Serialize(
                queriedCourses.Select(c => new
                {
                    code = c.Code,
                    section = c.Section,
                    title = c.Title,
                    instructor = c.Instructor,
                    day = c.Day,
                    start_time = c.StartTime,
                    end_time = c.EndTime,
                    classroom = c.Classroom,
                    must = c.Must,
                    mustnot = c.MustNot
                }).ToList(), new JsonSerializerOptions { WriteIndented = true }));
            msg.AppendLine("```");
            msg.AppendLine();
            msg.AppendLine("IMPORTANT: Now respond with add_to_timetable, remove_from_timetable, clear_timetable, block, or unblock actions based on the user's request. Do NOT query again.");
            return msg.ToString();
        }

        private async Task<(string results, List<Course> queriedCourses)> ExecuteCoursePalActions(string aiResponse, TextBox outputBox, Func<string, Task<bool?>> showConfirm)
        {
            var sb = new StringBuilder();
            var allQueriedCourses = new List<Course>();

            string jsonStr = aiResponse.Trim();
            int jsonStart = jsonStr.IndexOf('{');
            int jsonEnd = jsonStr.LastIndexOf('}');
            if (jsonStart < 0 || jsonEnd < 0 || jsonEnd <= jsonStart)
            {
                sb.AppendLine("[ERROR] AI did not return valid JSON. Raw response:");
                sb.AppendLine(aiResponse);
                return (sb.ToString(), allQueriedCourses);
            }
            jsonStr = jsonStr.Substring(jsonStart, jsonEnd - jsonStart + 1);

            JsonElement root;
            try
            {
                root = JsonDocument.Parse(jsonStr).RootElement;
            }
            catch (JsonException ex)
            {
                sb.AppendLine($"[ERROR] Failed to parse AI JSON: {ex.Message}");
                sb.AppendLine($"Raw: {aiResponse}");
                return (sb.ToString(), allQueriedCourses);
            }

            if (!root.TryGetProperty("actions", out var actionsArr) || actionsArr.ValueKind != JsonValueKind.Array)
            {
                sb.AppendLine("[ERROR] No 'actions' array found in AI response.");
                return (sb.ToString(), allQueriedCourses);
            }

            foreach (var action in actionsArr.EnumerateArray())
            {
                var type = action.TryGetProperty("type", out var t) ? t.GetString() : "";
                if (string.IsNullOrEmpty(type)) continue;

                switch (type)
                {
                    case "query":
                        var queryResult = await ExecuteQueryAction(action, sb);
                        allQueriedCourses.AddRange(queryResult);
                        break;
                    case "add_to_timetable":
                        await ExecuteAddAction(action, sb, outputBox, showConfirm);
                        break;
                    case "remove_from_timetable":
                        ExecuteRemoveAction(action, sb);
                        break;
                    case "clear_timetable":
                        ExecuteClearAction(sb);
                        break;
                    case "block":
                        await ExecuteBlockAction(action, sb);
                        break;
                    case "unblock":
                        await ExecuteUnblockAction(action, sb);
                        break;
                    default:
                        sb.AppendLine($"[WARN] Unknown action type: {type}");
                        break;
                }
            }

            return (sb.ToString(), allQueriedCourses);
        }

        private async Task<List<Course>> ExecuteQueryAction(JsonElement action, StringBuilder sb)
        {
            var results = new List<Course>();
            var method = action.TryGetProperty("method", out var m) ? m.GetString() : "";

            try
            {
                ServerResponse resp;
                switch (method)
                {
                    case "query_all":
                        resp = await _mainWindow!.Network.QueryAllAsync();
                        break;
                    case "query_by_course":
                        var code = action.TryGetProperty("code", out var c) ? c.GetString() : "";
                        resp = await _mainWindow!.Network.QueryByCourseAsync(code ?? "");
                        sb.AppendLine($"[QUERY] By course code: {code}");
                        break;
                    case "query_by_instructor":
                        var instructor = action.TryGetProperty("instructor", out var i) ? i.GetString() : "";
                        resp = await _mainWindow!.Network.QueryByInstructorAsync(instructor ?? "");
                        sb.AppendLine($"[QUERY] By instructor: {instructor}");
                        break;
                    case "query_by_timeslot":
                        var day = action.TryGetProperty("day", out var d) ? d.GetString() : "";
                        var time = action.TryGetProperty("time", out var tm) ? tm.GetString() : "";
                        resp = await _mainWindow!.Network.QueryByTimeSlotAsync(day ?? "", time ?? "");
                        sb.AppendLine($"[QUERY] By timeslot: {day} {time}");
                        break;
                    default:
                        sb.AppendLine($"[WARN] Unknown query method: {method}");
                        return results;
                }

                if (resp.Status == ResponseStatus.Success)
                {
                    results = resp.Courses.ToList();
                    sb.AppendLine($"  -> Found {results.Count} course(s)");
                }
                else
                {
                    sb.AppendLine($"  -> Query failed: {resp.Message}");
                }
            }
            catch (Exception ex)
            {
                sb.AppendLine($"  -> Query error: {ex.Message}");
            }

            return results;
        }

        private async Task ExecuteAddAction(JsonElement action, StringBuilder sb, TextBox outputBox, Func<string, Task<bool?>> showConfirm)
        {
            var code = action.TryGetProperty("code", out var c) ? c.GetString() : "";
            var section = action.TryGetProperty("section", out var s) ? s.GetString() : "";

            sb.AppendLine($"[ADD] {code} ({section})");

            if (string.IsNullOrEmpty(code) || string.IsNullOrEmpty(section))
            {
                sb.AppendLine("  -> FAILED: Missing code or section");
                return;
            }

            bool alreadySelected = _selectedCourses.Any(sc => sc.Code == code);
            if (alreadySelected)
            {
                sb.AppendLine("  -> SKIPPED: Course already in timetable");
                return;
            }

            Course? targetCourse = null;
            if (_cacheLoaded)
            {
                targetCourse = _allCoursesCache.FirstOrDefault(c =>
                    c.Code.Equals(code, StringComparison.OrdinalIgnoreCase) &&
                    c.Section.Equals(section, StringComparison.OrdinalIgnoreCase));
            }
            if (targetCourse == null)
            {
                var resp = await _mainWindow!.Network.QueryByCourseAsync(code);
                if (resp.Status == ResponseStatus.Success)
                {
                    targetCourse = resp.Courses.FirstOrDefault(c =>
                        c.Section.Equals(section, StringComparison.OrdinalIgnoreCase));
                }
            }

            if (targetCourse == null)
            {
                sb.AppendLine("  -> FAILED: Course not found");
                return;
            }

            bool timeClash = HasTimeConflict(targetCourse);
            if (timeClash)
            {
                sb.AppendLine("  -> FAILED: Time conflict with existing course");
                return;
            }

            bool forbiddenSelected = !string.IsNullOrEmpty(targetCourse.MustNot) &&
                targetCourse.MustNot.Split(',').Any(m => !string.IsNullOrWhiteSpace(m) &&
                    _selectedCourses.Any(sc => sc.Code == m.Trim()));
            if (forbiddenSelected)
            {
                sb.AppendLine($"  -> FAILED: Course clash with ({targetCourse.MustNot})");
                return;
            }

            bool missingPrereq = !string.IsNullOrEmpty(targetCourse.Must) &&
                targetCourse.Must.Split(',').Any(m => !string.IsNullOrWhiteSpace(m) &&
                    !_selectedCourses.Any(sc => sc.Code == m.Trim()));

            if (missingPrereq)
            {
                var missingCodes = targetCourse.Must.Split(',')
                    .Where(m => !string.IsNullOrWhiteSpace(m) &&
                        !_selectedCourses.Any(sc => sc.Code == m.Trim()))
                    .Select(m => m.Trim())
                    .ToList();

                sb.AppendLine($"  -> Course requires prerequisites: {string.Join(", ", missingCodes)}");

                AppendOutput(outputBox, sb.ToString());
                sb.Clear();

                bool? userChoice = await showConfirm(
                    $"Requires prerequisites: {string.Join(", ", missingCodes)}. Auto-add?");

                if (userChoice != true)
                {
                    sb.AppendLine("  -> SKIPPED: User declined to add prerequisites");
                    return;
                }

                foreach (var prereqCode in missingCodes)
                {
                    Course? prereqCourse = null;
                    if (_cacheLoaded)
                    {
                        prereqCourse = _allCoursesCache.FirstOrDefault(c =>
                            c.Code.Equals(prereqCode, StringComparison.OrdinalIgnoreCase));
                    }
                    if (prereqCourse == null)
                    {
                        var resp = await _mainWindow!.Network.QueryByCourseAsync(prereqCode);
                        if (resp.Status == ResponseStatus.Success)
                            prereqCourse = resp.Courses.FirstOrDefault();
                    }

                    if (prereqCourse == null)
                    {
                        sb.AppendLine($"  -> FAILED: Prerequisite {prereqCode} not found on server");
                        sb.AppendLine($"  -> Cannot add {code} ({section}) - dependency unsatisfied");
                        return;
                    }

                    if (_selectedCourses.Any(sc => sc.Code == prereqCourse.Code))
                    {
                        sb.AppendLine($"  -> Prerequisite {prereqCourse.Code} ({prereqCourse.Section}) already in timetable");
                        continue;
                    }

                    if (HasTimeConflict(prereqCourse))
                    {
                        sb.AppendLine($"  -> FAILED: Prerequisite {prereqCourse.Code} ({prereqCourse.Section}) has time conflict");
                        sb.AppendLine($"  -> Cannot add {code} ({section}) - dependency unsatisfied");
                        return;
                    }

                    bool prereqForbidden = !string.IsNullOrEmpty(prereqCourse.MustNot) &&
                        prereqCourse.MustNot.Split(',').Any(m => !string.IsNullOrWhiteSpace(m) &&
                            _selectedCourses.Any(sc => sc.Code == m.Trim()));
                    if (prereqForbidden)
                    {
                        sb.AppendLine($"  -> FAILED: Prerequisite {prereqCourse.Code} ({prereqCourse.Section}) conflicts with ({prereqCourse.MustNot})");
                        sb.AppendLine($"  -> Cannot add {code} ({section}) - dependency unsatisfied");
                        return;
                    }

                    bool prereqMissingDeps = !string.IsNullOrEmpty(prereqCourse.Must) &&
                        prereqCourse.Must.Split(',').Any(m => !string.IsNullOrWhiteSpace(m) &&
                            !_selectedCourses.Any(sc => sc.Code == m.Trim()) &&
                            m.Trim() != code);
                    if (prereqMissingDeps)
                    {
                        sb.AppendLine($"  -> FAILED: Prerequisite {prereqCourse.Code} ({prereqCourse.Section}) itself has unmet dependencies ({prereqCourse.Must})");
                        sb.AppendLine($"  -> Cannot add {code} ({section}) - dependency chain unsatisfied");
                        return;
                    }

                    _selectedCourses.Add(prereqCourse);
                    sb.AppendLine($"  -> Added prerequisite {prereqCourse.Code} ({prereqCourse.Section}) - {prereqCourse.Title}");
                }
            }

            _selectedCourses.Add(targetCourse);
            RefreshButtonStates();
            sb.AppendLine($"  -> SUCCESS: Added {targetCourse.Code} ({targetCourse.Section}) - {targetCourse.Title}");
        }

        private void ExecuteRemoveAction(JsonElement action, StringBuilder sb)
        {
            var code = action.TryGetProperty("code", out var c) ? c.GetString() : "";

            sb.AppendLine($"[REMOVE] {code}");

            if (string.IsNullOrEmpty(code))
            {
                sb.AppendLine("  -> FAILED: Missing code");
                return;
            }

            var existing = _selectedCourses.FirstOrDefault(sc =>
                sc.Code.Equals(code, StringComparison.OrdinalIgnoreCase));
            if (existing == null)
            {
                sb.AppendLine("  -> FAILED: Course not in timetable");
                return;
            }

            _selectedCourses.Remove(existing);
            RefreshButtonStates();
            sb.AppendLine($"  -> SUCCESS: Removed {existing.Code} ({existing.Section}) - {existing.Title}");
        }

        private void ExecuteClearAction(StringBuilder sb)
        {
            sb.AppendLine("[CLEAR] Clearing timetable");
            var count = _selectedCourses.Count;
            _selectedCourses.Clear();
            RefreshButtonStates();
            sb.AppendLine($"  -> SUCCESS: Cleared {count} course(s) from timetable");
        }

        private async Task ExecuteBlockAction(JsonElement action, StringBuilder sb)
        {
            var code = action.TryGetProperty("code", out var c) ? c.GetString() : "";
            var section = action.TryGetProperty("section", out var s) ? s.GetString() : "";

            sb.AppendLine($"[BLOCK] {code} ({section})");

            if (string.IsNullOrEmpty(code) || string.IsNullOrEmpty(section))
            {
                sb.AppendLine("  -> FAILED: Missing code or section");
                return;
            }

            var resp = await _mainWindow!.Network.BlockCourseAsync(code, section);
            if (resp.Status == ResponseStatus.Success)
            {
                sb.AppendLine("  -> SUCCESS: Course blocked");
                RefreshButtonStates();
            }
            else
            {
                sb.AppendLine($"  -> FAILED: {resp.Message}");
            }
        }

        private async Task ExecuteUnblockAction(JsonElement action, StringBuilder sb)
        {
            var code = action.TryGetProperty("code", out var c) ? c.GetString() : "";
            var section = action.TryGetProperty("section", out var s) ? s.GetString() : "";

            sb.AppendLine($"[UNBLOCK] {code} ({section})");

            if (string.IsNullOrEmpty(code) || string.IsNullOrEmpty(section))
            {
                sb.AppendLine("  -> FAILED: Missing code or section");
                return;
            }

            var resp = await _mainWindow!.Network.UnblockCourseAsync(code, section);
            if (resp.Status == ResponseStatus.Success)
            {
                sb.AppendLine("  -> SUCCESS: Course unblocked");
                RefreshButtonStates();
            }
            else
            {
                sb.AppendLine($"  -> FAILED: {resp.Message}");
            }
        }

        private static void AppendOutput(TextBox outputBox, string text)
        {
            outputBox.Text += text;
            outputBox.Select(outputBox.Text.Length, 0);
        }

        private void ShowStatus(string message, InfoBarSeverity severity)
        {
            StatusInfo.Message = message;
            StatusInfo.Severity = severity;
            StatusInfo.IsOpen = true;
        }
    }
}
