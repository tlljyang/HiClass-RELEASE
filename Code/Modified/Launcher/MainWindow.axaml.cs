using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using Avalonia.Controls;
using Avalonia.Interactivity;
using Avalonia.Media;
using Avalonia.Threading;

namespace OneKeyStart;

public partial class MainWindow : Window
{
    private static readonly string BaseDir = AppDomain.CurrentDomain.BaseDirectory;
    private static readonly string ProjectRoot = Path.GetFullPath(Path.Combine(BaseDir, ".."));

    private static readonly string CliServerPath = Path.Combine(BaseDir, "Server", "Server_CLI.exe");
    private static readonly string GuiServerPath = Path.Combine(BaseDir, "Server", "Server_GUI.exe");
    private static readonly string ClientGuiPath = Path.Combine(BaseDir, "ClientGUI", "Win", "x64", "ClientGUI.exe");
    private static readonly string AndroidApkPath = Path.Combine(BaseDir, "ClientGUI", "Android", "app-release.apk");
    private static readonly string DockerComposeDir = Path.Combine(ProjectRoot, "Docker");

    private readonly Dictionary<string, TrackedProc> _procs = new();

    // Track which button is bound to which process name
    private readonly Dictionary<string, Button> _btnMap = new();

    private readonly DispatcherTimer _monitor;

    public MainWindow()
    {
        InitializeComponent();

        InitButton(BtnCli, "Start CLI Server", "normal");
        InitButton(BtnGui, "Start GUI Server", "normal");
        InitButton(BtnClient, "Start ClientGUI", "normal");
        InitButton(BtnDocker, "Start Docker WebUI", "action");
        InitButton(BtnAndroid, "Install Android App", "action");

        _btnMap["CLI"] = BtnCli;
        _btnMap["GUI"] = BtnGui;
        _btnMap["Client"] = BtnClient;

        CheckBinary(BtnCli, CliServerPath);
        CheckBinary(BtnGui, GuiServerPath);
        CheckBinary(BtnClient, ClientGuiPath);

        _monitor = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1.5) };
        _monitor.Tick += MonitorProcesses;
        _monitor.Start();
    }

    private static void InitButton(Button btn, string text, string style)
    {
        btn.Content = text;
        SetStyle(btn, style);
    }

    private static void SetStyle(Button btn, string style)
    {
        btn.Classes.Remove("btn-normal");
        btn.Classes.Remove("btn-running");
        btn.Classes.Remove("btn-missing");
        btn.Classes.Remove("btn-action");
        btn.Classes.Add($"btn-{style}");
        btn.Tag = style;
    }

    private static void SetBackground(Button btn, string style)
    {
        SetStyle(btn, style);
        // Also set explicit Background so non-hover state uses correct color
        btn.Background = style switch
        {
            "running" => new SolidColorBrush(Color.FromRgb(56, 142, 60)),   // #388E3C
            "missing" => new SolidColorBrush(Color.FromRgb(198, 40, 40)),   // #C62828
            "normal"  => new SolidColorBrush(Color.FromRgb(90, 90, 90)),    // #5A5A5A
            "action"  => new SolidColorBrush(Color.FromRgb(25, 118, 210)),  // #1976D2
            _ => btn.Background,
        };
    }

    private static void CheckBinary(Button btn, string path)
    {
        if (!File.Exists(path))
            SetBackground(btn, "missing");
    }

    private async void ShowMissing(string path)
    {
        await new MsgBox("Binary Not Found",
            $"Binary not found:\n  {Path.GetFileName(path)}\n\nExpected at:\n  {path}\n\n" +
            "Please build the project first.\nSee README.md for build instructions.").ShowDialog(this);
    }

    // --- Process tracking ---

    private record TrackedProc(Process Proc, string Name);

    private void MonitorProcesses(object? sender, EventArgs e)
    {
        foreach (var kvp in _procs.ToList())
        {
            if (kvp.Value.Proc.HasExited)
            {
                _procs.Remove(kvp.Key);
                if (_btnMap.TryGetValue(kvp.Key, out var btn))
                {
                    SetBackground(btn, "normal");
                    btn.Content = ((string)btn.Content!).Replace("■ Stop ", "Start ");
                }
            }
        }
    }

    private async void ToggleProcess(string name, Button btn, string exePath)
    {
        if (btn.Tag as string == "missing")
        {
            await new MsgBox("Binary Not Found",
                $"Binary not found:\n  {Path.GetFileName(exePath)}\n\nExpected at:\n  {exePath}\n\n" +
                "Please build the project first.\nSee README.md for build instructions.").ShowDialog(this);
            return;
        }

        // Stop
        if (btn.Tag as string == "running")
        {
            if (_procs.TryGetValue(name, out var tp) && !tp.Proc.HasExited)
            {
                tp.Proc.Kill();
                tp.Proc.WaitForExit(3000);
            }
            _procs.Remove(name);
            SetBackground(btn, "normal");
            btn.Content = ((string)btn.Content!).Replace("■ Stop ", "Start ");
            return;
        }

        // Start
        if (!File.Exists(exePath))
        {
            SetBackground(btn, "missing");
            await new MsgBox("Binary Not Found",
                $"Binary not found:\n  {Path.GetFileName(exePath)}\n\nExpected at:\n  {exePath}\n\n" +
                "Please build the project first.\nSee README.md for build instructions.").ShowDialog(this);
            return;
        }

        try
        {
            var proc = Process.Start(new ProcessStartInfo
            {
                FileName = exePath,
                WorkingDirectory = Path.GetDirectoryName(exePath),
                UseShellExecute = false,
                CreateNoWindow = false,
            })!;
            _procs[name] = new TrackedProc(proc, name);
            SetBackground(btn, "running");
            btn.Content = "■ Stop " + ((string)btn.Content!).Replace("Start ", "");
        }
        catch (Exception ex)
        {
            await new MsgBox("Error", $"Failed to start {name}:\n{ex.Message}").ShowDialog(this);
        }
    }

    // --- Click handlers ---

    private void BtnCli_Click(object? sender, RoutedEventArgs e) => ToggleProcess("CLI", BtnCli, CliServerPath);
    private void BtnGui_Click(object? sender, RoutedEventArgs e) => ToggleProcess("GUI", BtnGui, GuiServerPath);

    private void BtnClient_Click(object? sender, RoutedEventArgs e)
    {
        ToggleProcess("Client", BtnClient, ClientGuiPath);
    }

    private async void BtnDocker_Click(object? sender, RoutedEventArgs e)
    {
        if (!File.Exists(Path.Combine(DockerComposeDir, "docker-compose.yml")))
        {
            await new MsgBox("Not Found",
                $"docker-compose.yml not found.\n\nExpected at:\n  {DockerComposeDir}").ShowDialog(this);
            return;
        }
        try
        {
            Process.Start(new ProcessStartInfo
            {
                FileName = "cmd.exe",
                Arguments = $"/k cd /d \"{DockerComposeDir}\" && docker compose up -d",
                UseShellExecute = true,
            });
        }
        catch (Exception ex)
        {
            await new MsgBox("Error",
                $"Failed to start Docker:\n{ex.Message}\n\nIs Docker Desktop installed?").ShowDialog(this);
        }
    }

    private async void BtnAndroid_Click(object? sender, RoutedEventArgs e)
    {
        if (!File.Exists(AndroidApkPath))
        {
            await new MsgBox("Not Found",
                $"APK not found:\n  app-release.apk\n\nExpected at:\n  {AndroidApkPath}\n\n" +
                "Please build the Android app first.").ShowDialog(this);
            return;
        }
        try
        {
            Process.Start(new ProcessStartInfo
            {
                FileName = "cmd.exe",
                Arguments = $"/k adb install -r \"{AndroidApkPath}\"",
                UseShellExecute = true,
            });
        }
        catch (Exception ex)
        {
            await new MsgBox("Error",
                $"Failed to run ADB:\n{ex.Message}\n\nIs ADB installed and device connected?").ShowDialog(this);
        }
    }

    protected override void OnClosing(WindowClosingEventArgs e)
    {
        _monitor.Stop();
        foreach (var tp in _procs.Values)
        {
            if (!tp.Proc.HasExited)
            {
                try { tp.Proc.Kill(); } catch { }
            }
        }
        base.OnClosing(e);
    }
}

/// <summary>Simple message dialog.</summary>
public class MsgBox : Window
{
    public MsgBox(string title, string message)
    {
        Title = title;
        Width = 420;
        Height = 240;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        CanResize = false;
        Background = new SolidColorBrush(Color.FromRgb(45, 45, 45));

        var panel = new DockPanel { Margin = new Avalonia.Thickness(16) };

        var okBtn = new Button
        {
            Content = "OK",
            HorizontalAlignment = Avalonia.Layout.HorizontalAlignment.Center,
            Width = 100, Height = 36,
            Background = new SolidColorBrush(Color.FromRgb(33, 150, 243)),
            Foreground = new SolidColorBrush(Colors.White),
            FontWeight = FontWeight.Bold,
            HorizontalContentAlignment = Avalonia.Layout.HorizontalAlignment.Center,
            CornerRadius = new Avalonia.CornerRadius(4),
            BorderThickness = new Avalonia.Thickness(0),
        };
        okBtn.Click += (_, _) => Close();

        DockPanel.SetDock(okBtn, Dock.Bottom);
        panel.Children.Add(new Border { Height = 16 });
        panel.Children.Add(okBtn);
        panel.Children.Add(new TextBlock
        {
            Text = message,
            Foreground = new SolidColorBrush(Colors.White),
            FontSize = 13,
            TextWrapping = Avalonia.Media.TextWrapping.Wrap,
        });

        Content = panel;
    }
}
