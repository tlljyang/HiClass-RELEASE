using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Linq;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using ClientGUI.Models;

namespace ClientGUI.Views
{
    public sealed partial class AdminPage : Page
    {
        private MainWindow? _mainWindow;
        private ObservableCollection<Course> _allCourses = new();
        private List<Course> _allCoursesList = new();
        private Course? _selectedUpdateCourse;
        private Course? _selectedDeleteCourse;
        private bool _suppressTextChanged;

        public AdminPage()
        {
            this.InitializeComponent();
        }

        protected override void OnNavigatedTo(Microsoft.UI.Xaml.Navigation.NavigationEventArgs e)
        {
            base.OnNavigatedTo(e);
            _mainWindow = e.Parameter as MainWindow;
            if (_mainWindow != null)
            {
                AdminText.Text = _mainWindow.Network.CurrentUser;
                _mainWindow.Network.OnDataChanged -= OnServerDataChanged;
                _mainWindow.Network.OnDataChanged += OnServerDataChanged;
                ProfileUsernameLabel.Text = $"Current username: {_mainWindow.Network.CurrentUser}";
            }
            _ = LoadAllCoursesAsync();
        }

        private void OnServerDataChanged()
        {
            if (_mainWindow == null) return;
            _mainWindow.Cache.Clear();
            _mainWindow.DispatcherQueue.TryEnqueue(async () =>
            {
                ViewAllSearchBox.Text = "";
                await LoadAllCoursesAsync();
            });
        }

        private void Pivot_Changed(object sender, SelectionChangedEventArgs e)
        {
        }

        private async void RefreshAll_Click(object sender, RoutedEventArgs e)
        {
            _mainWindow?.Cache.Clear();
            await LoadAllCoursesAsync();
        }

        private async System.Threading.Tasks.Task LoadAllCoursesAsync()
        {
            if (_mainWindow == null) return;
            var response = await _mainWindow.Network.QueryAllAsync();
            _allCourses.Clear();
            _allCoursesList.Clear();
            if (response.Status == ResponseStatus.Success)
            {
                foreach (var c in response.Courses)
                {
                    _allCourses.Add(c);
                    _allCoursesList.Add(c);
                }
            }
            ViewAllCount.Text = $"Total: {_allCourses.Count} courses";
            ViewAllList.ItemsSource = _allCourses;
        }

        // === Fuzzy search helper ===

        private List<Course> FuzzySearch(string text)
        {
            return _allCoursesList.Where(c =>
                c.Code.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0 ||
                c.Title.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0 ||
                c.Instructor.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0 ||
                c.Classroom.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0
            ).ToList();
        }

        private Course? FindCourseFromSuggestion(string item)
        {
            var dashIdx = item.IndexOf(" - ");
            if (dashIdx > 0)
            {
                var codeSection = item.Substring(0, dashIdx);
                var spaceIdx = codeSection.IndexOf(' ');
                if (spaceIdx > 0)
                {
                    string code = codeSection.Substring(0, spaceIdx);
                    string section = codeSection.Substring(spaceIdx + 1);
                    return _allCoursesList.FirstOrDefault(c =>
                        c.Code == code && c.Section == section);
                }
            }
            return null;
        }

        // === View All Search ===

        private void ViewAllSearchBox_TextChanged(AutoSuggestBox sender, AutoSuggestBoxTextChangedEventArgs args)
        {
            if (args.Reason != AutoSuggestionBoxTextChangeReason.UserInput) return;
            var text = sender.Text.Trim();
            if (text.Length < 2)
            {
                sender.ItemsSource = null;
                ViewAllList.ItemsSource = _allCourses;
                ViewAllCount.Text = $"Total: {_allCourses.Count} courses";
                return;
            }
            var matches = FuzzySearch(text);
            sender.ItemsSource = matches.Select(c =>
                $"{c.Code} {c.Section} - {c.Title} ({c.Instructor})").ToList();
            ViewAllList.ItemsSource = matches;
            ViewAllCount.Text = $"Showing: {matches.Count} course(s)";
        }

        private void ViewAllSearchBox_SuggestionChosen(AutoSuggestBox sender,
            AutoSuggestBoxSuggestionChosenEventArgs args)
        {
            if (args.SelectedItem is string item)
            {
                var match = FindCourseFromSuggestion(item);
                if (match != null)
                {
                    sender.Text = $"{match.Code} {match.Section}";
                    var filtered = _allCoursesList
                        .Where(c => c.Code == match.Code && c.Section == match.Section).ToList();
                    ViewAllList.ItemsSource = filtered;
                    ViewAllCount.Text = "Showing: 1 course";
                }
            }
        }

        // === Add Course ===

        private async void AddCourse_Click(object sender, RoutedEventArgs e)
        {
            if (_mainWindow == null) return;

            var course = new Course
            {
                Code = AddCodeBox.Text?.Trim() ?? "",
                Title = AddTitleBox.Text?.Trim() ?? "",
                Section = AddSectionBox.Text?.Trim() ?? "",
                Instructor = AddInstructorBox.Text?.Trim() ?? "",
                Day = AddDayCombo.SelectedItem?.ToString() ?? "Mon",
                StartTime = AddStartTimeBox.Text?.Trim() ?? "",
                EndTime = AddEndTimeBox.Text?.Trim() ?? "",
                Classroom = AddClassroomBox.Text?.Trim() ?? ""
            };

            if (string.IsNullOrEmpty(course.Code))
            {
                ShowStatus("Course code is required.", InfoBarSeverity.Warning);
                return;
            }

            var resp = await _mainWindow.Network.AddCourseAsync(course);
            ShowStatus(resp.Status == ResponseStatus.Success
                ? "Course added successfully!"
                : $"Failed: {resp.Message}",
                resp.Status == ResponseStatus.Success
                    ? InfoBarSeverity.Success : InfoBarSeverity.Error);
            _mainWindow.Cache.Clear();

            if (resp.Status == ResponseStatus.Success)
            {
                AddCodeBox.Text = "";
                AddTitleBox.Text = "";
                AddSectionBox.Text = "";
                AddInstructorBox.Text = "";
                AddStartTimeBox.Text = "";
                AddEndTimeBox.Text = "";
                AddClassroomBox.Text = "";
                AddDayCombo.SelectedIndex = 0;
                await LoadAllCoursesAsync();
            }
        }

        // === Update Course ===

        private void UpdateCodeBox_TextChanged(AutoSuggestBox sender, AutoSuggestBoxTextChangedEventArgs args)
        {
            if (_suppressTextChanged) return;
            if (args.Reason != AutoSuggestionBoxTextChangeReason.UserInput) return;
            var text = sender.Text.Trim();
            if (_selectedUpdateCourse != null &&
                text.Equals(_selectedUpdateCourse.Code, StringComparison.OrdinalIgnoreCase))
            {
                return;
            }
            if (text.Length < 2)
            {
                sender.ItemsSource = null;
                _selectedUpdateCourse = null;
                UpdateFieldsPanel.Visibility = Visibility.Collapsed;
                return;
            }
            _selectedUpdateCourse = null;
            UpdateFieldsPanel.Visibility = Visibility.Collapsed;
            var matches = FuzzySearch(text);
            sender.ItemsSource = matches.Select(c =>
                $"{c.Code} {c.Section} - {c.Title} ({c.Instructor})").ToList();
        }

        private void UpdateCodeBox_SuggestionChosen(AutoSuggestBox sender,
            AutoSuggestBoxSuggestionChosenEventArgs args)
        {
            if (args.SelectedItem is string item)
            {
                var match = FindCourseFromSuggestion(item);
                if (match != null)
                {
                    _selectedUpdateCourse = match;
                    _suppressTextChanged = true;
                    sender.Text = match.Code;
                    DispatcherQueue.TryEnqueue(() => { _suppressTextChanged = false; });
                    UpdateSectionBox.Text = match.Section;
                    ShowUpdateSelection(match);
                }
            }
        }

        private void UpdateSectionBox_TextChanged(AutoSuggestBox sender, AutoSuggestBoxTextChangedEventArgs args)
        {
            if (args.Reason != AutoSuggestionBoxTextChangeReason.UserInput) return;
            var text = sender.Text.Trim();
            if (string.IsNullOrEmpty(UpdateCodeBox.Text?.Trim())) return;
            if (text.Length < 1) { sender.ItemsSource = null; return; }
            string code = UpdateCodeBox.Text.Trim();
            var matches = _allCoursesList.Where(c =>
                c.Code.Equals(code, StringComparison.OrdinalIgnoreCase) &&
                c.Section.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0).ToList();
            sender.ItemsSource = matches.Select(c => c.Section).Distinct().ToList();
        }

        private void UpdateSectionBox_SuggestionChosen(AutoSuggestBox sender,
            AutoSuggestBoxSuggestionChosenEventArgs args)
        {
            if (args.SelectedItem is string sec)
            {
                sender.Text = sec;
                string code = UpdateCodeBox.Text?.Trim() ?? "";
                var match = _allCoursesList.FirstOrDefault(c =>
                    c.Code.Equals(code, StringComparison.OrdinalIgnoreCase) &&
                    c.Section == sec);
                if (match != null)
                {
                    _selectedUpdateCourse = match;
                    ShowUpdateSelection(match);
                }
            }
        }

        private void ShowUpdateSelection(Course match)
        {
            UpdateFieldsPanel.Visibility = Visibility.Visible;
            UpdateTitleBox.Text = match.Title;
            UpdateNewSectionBox.Text = "";
            UpdateInstructorBox.Text = match.Instructor;
            for (int i = 0; i < UpdateDayCombo.Items.Count; i++)
            {
                if (UpdateDayCombo.Items[i] is string s && s == match.Day)
                {
                    UpdateDayCombo.SelectedIndex = i;
                    break;
                }
            }
            UpdateStartTimeBox.Text = match.StartTime;
            UpdateEndTimeBox.Text = match.EndTime;
            UpdateClassroomBox.Text = match.Classroom;
            ShowStatus($"Selected: {match.Code} ({match.Section}) - {match.Title}",
                InfoBarSeverity.Success);
        }

        private async void UpdateCourse_Click(object sender, RoutedEventArgs e)
        {
            if (_mainWindow == null) return;
            if (_selectedUpdateCourse == null)
            {
                ShowStatus("Please select a course from the dropdown first.",
                    InfoBarSeverity.Warning);
                return;
            }

            string code = _selectedUpdateCourse.Code;
            string section = _selectedUpdateCourse.Section;

            var course = new Course
            {
                Title = UpdateTitleBox.Text?.Trim() ?? "",
                Section = UpdateNewSectionBox.Text?.Trim() ?? "",
                Instructor = UpdateInstructorBox.Text?.Trim() ?? "",
                Day = UpdateDayCombo.SelectedItem?.ToString() ?? "Mon",
                StartTime = UpdateStartTimeBox.Text?.Trim() ?? "",
                EndTime = UpdateEndTimeBox.Text?.Trim() ?? "",
                Classroom = UpdateClassroomBox.Text?.Trim() ?? ""
            };

            var resp = await _mainWindow.Network.UpdateCourseAsync(code, section, course);
            ShowStatus(resp.Status == ResponseStatus.Success
                ? "Course updated!"
                : $"Failed: {resp.Message}",
                resp.Status == ResponseStatus.Success
                    ? InfoBarSeverity.Success : InfoBarSeverity.Error);
            _mainWindow.Cache.Clear();
            await LoadAllCoursesAsync();

            if (resp.Status == ResponseStatus.Success)
            {
                _selectedUpdateCourse = null;
                UpdateFieldsPanel.Visibility = Visibility.Collapsed;
                UpdateCodeBox.Text = "";
                UpdateSectionBox.Text = "";
            }
        }

        // === Delete Course ===

        private void DeleteCodeBox_TextChanged(AutoSuggestBox sender, AutoSuggestBoxTextChangedEventArgs args)
        {
            if (_suppressTextChanged) return;
            if (args.Reason != AutoSuggestionBoxTextChangeReason.UserInput) return;
            var text = sender.Text.Trim();
            _selectedDeleteCourse = null;
            DeleteSectionBox.ItemsSource = null;
            if (text.Length < 2)
            {
                sender.ItemsSource = null;
                return;
            }
            var matches = FuzzySearch(text);
            sender.ItemsSource = matches.Select(c =>
                $"{c.Code} {c.Section} - {c.Title} ({c.Instructor})").ToList();
        }

        private void DeleteCodeBox_SuggestionChosen(AutoSuggestBox sender,
            AutoSuggestBoxSuggestionChosenEventArgs args)
        {
            if (args.SelectedItem is string item)
            {
                var match = FindCourseFromSuggestion(item);
                if (match != null)
                {
                    _suppressTextChanged = true;
                    sender.Text = match.Code;
                    DispatcherQueue.TryEnqueue(() => { _suppressTextChanged = false; });
                    var sections = _allCoursesList.Where(c =>
                        c.Code.Equals(match.Code, StringComparison.OrdinalIgnoreCase))
                        .Select(c => c.Section).Distinct().ToList();
                    DeleteSectionBox.ItemsSource = sections;
                    if (sections.Count == 1)
                    {
                        DeleteSectionBox.SelectedIndex = 0;
                    }
                    else
                    {
                        DeleteSectionBox.SelectedIndex = -1;
                        _selectedDeleteCourse = null;
                        ShowStatus($"Found {sections.Count} sections for {match.Code}, please select one.",
                            InfoBarSeverity.Informational);
                    }
                }
            }
        }

        private void DeleteSectionBox_SelectionChanged(object sender, SelectionChangedEventArgs e)
        {
            if (DeleteSectionBox.SelectedItem is string section)
            {
                string code = DeleteCodeBox.Text?.Trim() ?? "";
                var match = _allCoursesList.FirstOrDefault(c =>
                    c.Code.Equals(code, StringComparison.OrdinalIgnoreCase) &&
                    c.Section == section);
                if (match != null)
                {
                    _selectedDeleteCourse = match;
                    ShowDeleteSelection(match);
                }
            }
            else
            {
                _selectedDeleteCourse = null;
            }
        }

        private void ShowDeleteSelection(Course match)
        {
            ShowStatus($"Selected: {match.Code} ({match.Section}) - {match.Title}",
                InfoBarSeverity.Success);
        }

        private async void DeleteCourse_Click(object sender, RoutedEventArgs e)
        {
            if (_mainWindow == null) return;
            if (_selectedDeleteCourse == null)
            {
                ShowStatus("Please select a course from the dropdown first.",
                    InfoBarSeverity.Warning);
                return;
            }

            string code = _selectedDeleteCourse.Code;
            string section = _selectedDeleteCourse.Section;

            var dialog = new ContentDialog
            {
                Title = "Confirm Delete",
                Content = $"Are you sure you want to delete course {code} (Section {section})?",
                PrimaryButtonText = "Delete",
                CloseButtonText = "Cancel",
                XamlRoot = this.XamlRoot
            };

            var result = await dialog.ShowAsync();
            if (result == ContentDialogResult.Primary)
            {
                var resp = await _mainWindow.Network.DeleteCourseAsync(code, section);
                ShowStatus(resp.Status == ResponseStatus.Success
                    ? "Course deleted!"
                    : $"Failed: {resp.Message}",
                    resp.Status == ResponseStatus.Success
                        ? InfoBarSeverity.Success : InfoBarSeverity.Error);
                _mainWindow.Cache.Clear();
                await LoadAllCoursesAsync();

                if (resp.Status == ResponseStatus.Success)
                {
                    _selectedDeleteCourse = null;
                    DeleteCodeBox.Text = "";
                    DeleteSectionBox.ItemsSource = null;
                }
            }
        }

        private async void UpdateProfile_Click(object sender, RoutedEventArgs e)
        {
            if (_mainWindow == null) return;

            string newUsername = ProfileNewUsernameBox.Text?.Trim() ?? "";
            string newPassword = ProfileNewPasswordBox.Password ?? "";
            string confirmPassword = ProfileConfirmPasswordBox.Password ?? "";

            if (string.IsNullOrEmpty(newUsername) && string.IsNullOrEmpty(newPassword))
            {
                ShowStatus("Enter a new username or password to update.", InfoBarSeverity.Warning);
                return;
            }

            if (!string.IsNullOrEmpty(newPassword) && newPassword != confirmPassword)
            {
                ShowStatus("Passwords do not match.", InfoBarSeverity.Warning);
                return;
            }

            var resp = await _mainWindow.Network.UpdateProfileAsync(
                string.IsNullOrEmpty(newUsername) ? null : newUsername,
                string.IsNullOrEmpty(newPassword) ? null : newPassword);

            ShowStatus(resp.Status == ResponseStatus.Success
                ? "Profile updated successfully!"
                : $"Failed: {resp.Message}",
                resp.Status == ResponseStatus.Success
                    ? InfoBarSeverity.Success : InfoBarSeverity.Error);

            if (resp.Status == ResponseStatus.Success)
            {
                AdminText.Text = _mainWindow.Network.CurrentUser;
                ProfileUsernameLabel.Text = $"Current username: {_mainWindow.Network.CurrentUser}";
                ProfileNewUsernameBox.Text = "";
                ProfileNewPasswordBox.Password = "";
                ProfileConfirmPasswordBox.Password = "";
            }
        }

        private void Logout_Click(object sender, RoutedEventArgs e)
        {
            _mainWindow?.Network.Disconnect();
            _mainWindow?.NavigateToLogin();
        }

        private void ShowStatus(string message, InfoBarSeverity severity)
        {
            StatusInfo.Message = message;
            StatusInfo.Severity = severity;
            StatusInfo.IsOpen = true;
        }

        private void AdminSort_Changed(object sender, SelectionChangedEventArgs e)
        {
            ApplyAdminSort();
        }

        private void ApplyAdminSort()
        {
            if (_allCourses.Count == 0) return;

            string field = (AdminSortFieldCombo.SelectedItem as string) ?? "Course Code";
            bool desc = (AdminSortOrderCombo.SelectedItem as string) == "Descending";

            var sorted = field switch
            {
                "Instructor" => desc
                    ? _allCourses.OrderByDescending(c => c.Instructor, StringComparer.OrdinalIgnoreCase).ToList()
                    : _allCourses.OrderBy(c => c.Instructor, StringComparer.OrdinalIgnoreCase).ToList(),
                "Building" => desc
                    ? _allCourses.OrderByDescending(c => QueryPage.ExtractBuilding(c.Classroom), StringComparer.OrdinalIgnoreCase).ToList()
                    : _allCourses.OrderBy(c => QueryPage.ExtractBuilding(c.Classroom), StringComparer.OrdinalIgnoreCase).ToList(),
                "Start Time" => desc
                    ? _allCourses.OrderByDescending(c => c.StartTime, StringComparer.OrdinalIgnoreCase).ToList()
                    : _allCourses.OrderBy(c => c.StartTime, StringComparer.OrdinalIgnoreCase).ToList(),
                "End Time" => desc
                    ? _allCourses.OrderByDescending(c => c.EndTime, StringComparer.OrdinalIgnoreCase).ToList()
                    : _allCourses.OrderBy(c => c.EndTime, StringComparer.OrdinalIgnoreCase).ToList(),
                _ => desc
                    ? _allCourses.OrderByDescending(c => c.Code, StringComparer.OrdinalIgnoreCase).ToList()
                    : _allCourses.OrderBy(c => c.Code, StringComparer.OrdinalIgnoreCase).ToList(),
            };

            _allCourses.Clear();
            foreach (var c in sorted) _allCourses.Add(c);
        }
    }
}
