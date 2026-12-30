using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using Microsoft.Win32;

internal sealed class DetectedTool
{
    public string Dir;
    public Version Version;
    public bool OnPath;
}

internal sealed class ToolChoice
{
    public string Source; // "system", "private" or "missing"
    public string Dir;
    public bool OnPath;
}

// Finds Git and Clink that are already installed on the machine.
// The installer runs the launcher in detection mode, so both share these rules.
internal static class ToolDetection
{
    // git switch was added in 2.23.
    public static readonly Version MinGit = new Version(2, 23, 0);
    // git.getbranch(dir, true) was added in 1.9.4 and fixed in 1.9.5.
    public static readonly Version MinClink = new Version(1, 9, 5);

    private const string UninstallKey = @"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall";

    // Replaces every search location. Used by the automated tests.
    private const string TestSearchVar = "WEZTERM_PLUS_TEST_SEARCH_DIRS";

    public static DetectedTool FindGit(string appDir)
    {
        foreach (Candidate c in GitCandidates())
        {
            DetectedTool tool = CheckGit(c.Dir, appDir);
            if (tool != null)
            {
                tool.OnPath = c.OnPath && SamePath(tool.Dir, c.Dir);
                return tool;
            }
        }
        return null;
    }

    public static DetectedTool FindClink(string appDir)
    {
        foreach (Candidate c in ClinkCandidates())
        {
            DetectedTool tool = CheckClink(c.Dir, appDir);
            if (tool != null)
            {
                tool.OnPath = c.OnPath;
                return tool;
            }
        }
        return null;
    }

    public static DetectedTool CheckGit(string dir, string appDir)
    {
        dir = Normalize(dir);
        if (dir == null || IsOwnedByPlus(dir, appDir))
        {
            return null;
        }
        string exe = Path.Combine(dir, "git.exe");
        if (!File.Exists(exe))
        {
            return null;
        }
        if (dir.IndexOf("cygwin", StringComparison.OrdinalIgnoreCase) >= 0 ||
            File.Exists(Path.Combine(dir, "cygwin1.dll")))
        {
            return null;
        }

        string shimTarget = ResolveShim(dir, "git", "cmd");
        if (shimTarget != null)
        {
            return SamePath(shimTarget, dir) ? null : CheckGit(shimTarget, appDir);
        }

        Version version = GitVersion(exe);
        if (version == null || version < MinGit)
        {
            return null;
        }
        return new DetectedTool { Dir = dir, Version = version };
    }

    public static DetectedTool CheckClink(string dir, string appDir)
    {
        dir = Normalize(dir);
        if (dir == null || IsOwnedByPlus(dir, appDir))
        {
            return null;
        }
        string shimTarget = ResolveShim(dir, "clink", "");
        if (shimTarget != null && !File.Exists(Path.Combine(dir, "clink_dll_x64.dll")))
        {
            return SamePath(shimTarget, dir) ? null : CheckClink(shimTarget, appDir);
        }
        string exe = Path.Combine(dir, "clink_x64.exe");
        string dll = Path.Combine(dir, "clink_dll_x64.dll");
        if (!File.Exists(exe) || !File.Exists(dll))
        {
            return null;
        }
        Version version = FileVersion(dll) ?? FileVersion(exe);
        if (version == null || version < MinClink)
        {
            return null;
        }
        return new DetectedTool { Dir = dir, Version = version };
    }

    // recorded is the installer's decision ("system", "private" or null).
    // privateDir is the copy WezTerm Plus downloaded for itself, or null.
    public static ToolChoice Choose(string privateDir, string recorded, bool forcePrivate, Func<DetectedTool> find)
    {
        bool preferPrivate = forcePrivate || string.Equals(recorded, "private", StringComparison.OrdinalIgnoreCase);
        if (preferPrivate && privateDir != null)
        {
            return new ToolChoice { Source = "private", Dir = privateDir };
        }
        if (forcePrivate)
        {
            return new ToolChoice { Source = "missing", Dir = "" };
        }
        DetectedTool system = find();
        if (system != null)
        {
            return new ToolChoice { Source = "system", Dir = system.Dir, OnPath = system.OnPath };
        }
        if (privateDir != null)
        {
            return new ToolChoice { Source = "private", Dir = privateDir };
        }
        return new ToolChoice { Source = "missing", Dir = "" };
    }

    public static void WriteReport(string file, string appDir)
    {
        var sb = new StringBuilder("[tools]\r\n");
        AppendTool(sb, "git", FindGit(appDir));
        AppendTool(sb, "clink", FindClink(appDir));
        foreach (string kind in new[] { "git", "clink" })
        {
            sb.Append(kind).Append("_url=").Append(ToolInstaller.ResolveUrl(ToolInstaller.Get(kind))).Append("\r\n");
            bool current = appDir != null && ToolInstaller.IsCurrent(appDir, kind);
            sb.Append(kind).Append("_current=").Append(current ? "1" : "0").Append("\r\n");
        }
        WriteIni(file, sb.ToString());
    }

    public static void WriteCheck(string kind, string dir, string file)
    {
        var sb = new StringBuilder("[tools]\r\n");
        AppendTool(sb, kind, kind == "git" ? CheckGit(dir, null) : CheckClink(dir, null));
        WriteIni(file, sb.ToString());
    }

    public static void WriteIni(string file, string content)
    {
        // Inno Setup reads INI files through the Win32 API, which expects UTF-16LE.
        File.WriteAllText(file, content, Encoding.Unicode);
    }

    public static string ReadIni(string file, string key)
    {
        try
        {
            if (!File.Exists(file))
            {
                return null;
            }
            foreach (string raw in File.ReadAllLines(file))
            {
                int eq = raw.IndexOf('=');
                if (eq > 0 && string.Equals(raw.Substring(0, eq).Trim(), key, StringComparison.OrdinalIgnoreCase))
                {
                    return raw.Substring(eq + 1).Trim();
                }
            }
        }
        catch (IOException)
        {
        }
        catch (UnauthorizedAccessException)
        {
        }
        return null;
    }

    private static void AppendTool(StringBuilder sb, string kind, DetectedTool tool)
    {
        sb.Append(kind).Append('=').Append(tool == null ? "private" : "system").Append("\r\n");
        sb.Append(kind).Append("_dir=").Append(tool == null ? "" : tool.Dir).Append("\r\n");
        sb.Append(kind).Append("_version=").Append(tool == null ? "" : tool.Version.ToString()).Append("\r\n");
    }

    private sealed class Candidate
    {
        public string Dir;
        public bool OnPath;
    }

    private static void Add(List<Candidate> list, string dir, bool onPath)
    {
        string n = Normalize(dir);
        if (n != null)
        {
            list.Add(new Candidate { Dir = n, OnPath = onPath });
        }
    }

    private static void AddUnder(List<Candidate> list, string root, string sub)
    {
        string n = Normalize(root);
        if (n != null)
        {
            Add(list, sub.Length == 0 ? n : Path.Combine(n, sub), false);
        }
    }

    private static List<Candidate> TestCandidates()
    {
        string dirs = Environment.GetEnvironmentVariable(TestSearchVar);
        if (string.IsNullOrEmpty(dirs))
        {
            return null;
        }
        var list = new List<Candidate>();
        foreach (string d in dirs.Split(';'))
        {
            Add(list, d, false);
        }
        return list;
    }

    private static IEnumerable<string> PathDirs()
    {
        foreach (string d in (Environment.GetEnvironmentVariable("PATH") ?? "").Split(';'))
        {
            yield return d;
        }
    }

    private static List<Candidate> GitCandidates()
    {
        List<Candidate> test = TestCandidates();
        if (test != null)
        {
            return test;
        }
        var list = new List<Candidate>();
        foreach (string d in PathDirs())
        {
            Add(list, d, true);
        }
        foreach (string root in RegValues(@"SOFTWARE\GitForWindows", "InstallPath"))
        {
            AddUnder(list, root, "cmd");
        }
        foreach (string root in RegValues(UninstallKey + @"\Git_is1", "InstallLocation"))
        {
            AddUnder(list, root, "cmd");
        }
        foreach (string pf in ProgramFilesDirs())
        {
            AddUnder(list, pf, @"Git\cmd");
        }
        AddUnder(list, Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Programs\Git\cmd");
        foreach (string scoop in ScoopRoots())
        {
            AddUnder(list, scoop, @"apps\git\current\cmd");
        }
        AddUnder(list, Environment.GetEnvironmentVariable("CMDER_ROOT"), @"vendor\git-for-windows\cmd");
        return list;
    }

    private static List<Candidate> ClinkCandidates()
    {
        List<Candidate> test = TestCandidates();
        if (test != null)
        {
            return test;
        }
        var list = new List<Candidate>();
        foreach (string root in RegValues(UninstallKey + @"\clink_chrisant996", "InstallLocation"))
        {
            AddUnder(list, root, "");
        }
        foreach (string autorun in RegValues(@"Software\Microsoft\Command Processor", "AutoRun"))
        {
            Match m = Regex.Match(autorun, @"([A-Za-z]:\\[^""&|]*?)\\clink(?:_x64)?\.(?:bat|exe)", RegexOptions.IgnoreCase);
            if (m.Success)
            {
                Add(list, m.Groups[1].Value, false);
            }
        }
        foreach (string d in PathDirs())
        {
            Add(list, d, true);
        }
        foreach (string pf in ProgramFilesDirs())
        {
            AddUnder(list, pf, "clink");
        }
        AddUnder(list, Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Programs\clink");
        foreach (string scoop in ScoopRoots())
        {
            AddUnder(list, scoop, @"apps\clink\current");
        }
        AddUnder(list, Environment.GetEnvironmentVariable("CMDER_ROOT"), @"vendor\clink");
        return list;
    }

    private static IEnumerable<string> ProgramFilesDirs()
    {
        yield return Environment.GetEnvironmentVariable("ProgramW6432");
        yield return Environment.GetEnvironmentVariable("ProgramFiles");
        yield return Environment.GetEnvironmentVariable("ProgramFiles(x86)");
    }

    private static IEnumerable<string> ScoopRoots()
    {
        yield return Environment.GetEnvironmentVariable("SCOOP");
        yield return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "scoop");
        yield return Environment.GetEnvironmentVariable("SCOOP_GLOBAL");
        yield return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "scoop");
    }

    private static List<string> RegValues(string key, string name)
    {
        var values = new List<string>();
        foreach (RegistryHive hive in new[] { RegistryHive.CurrentUser, RegistryHive.LocalMachine })
        {
            foreach (RegistryView view in new[] { RegistryView.Registry64, RegistryView.Registry32 })
            {
                try
                {
                    using (RegistryKey baseKey = RegistryKey.OpenBaseKey(hive, view))
                    using (RegistryKey k = baseKey.OpenSubKey(key))
                    {
                        string v = k == null ? null : k.GetValue(name) as string;
                        if (!string.IsNullOrEmpty(v) && !values.Contains(v))
                        {
                            values.Add(v);
                        }
                    }
                }
                catch (Exception)
                {
                }
            }
        }
        return values;
    }

    // Package-manager shim directories hold stub executables; map them to the real install.
    private static string ResolveShim(string dir, string app, string sub)
    {
        string leaf = Path.GetFileName(dir);
        string parent = Path.GetDirectoryName(dir);
        if (parent == null)
        {
            return null;
        }
        string root = null;
        if (string.Equals(leaf, "shims", StringComparison.OrdinalIgnoreCase))
        {
            root = Path.Combine(parent, "apps", app, "current");
        }
        else if (string.Equals(leaf, "bin", StringComparison.OrdinalIgnoreCase) &&
                 string.Equals(Path.GetFileName(parent), "chocolatey", StringComparison.OrdinalIgnoreCase))
        {
            if (app != "git")
            {
                return null;
            }
            root = Path.Combine(parent, @"lib\git.install\tools");
            if (!Directory.Exists(root))
            {
                root = Path.Combine(Environment.GetEnvironmentVariable("ProgramW6432") ?? @"C:\Program Files", "Git");
            }
        }
        if (root == null)
        {
            return null;
        }
        return sub.Length == 0 ? root : Path.Combine(root, sub);
    }

    private static Version GitVersion(string exe)
    {
        try
        {
            FileVersionInfo info = FileVersionInfo.GetVersionInfo(exe);
            if (info.FileMajorPart > 0 && (info.ProductName ?? "").IndexOf("Git", StringComparison.OrdinalIgnoreCase) >= 0)
            {
                return new Version(info.FileMajorPart, info.FileMinorPart, info.FileBuildPart);
            }
        }
        catch (Exception)
        {
        }
        return ProbeGitVersion(exe);
    }

    private static Version ProbeGitVersion(string exe)
    {
        try
        {
            var psi = new ProcessStartInfo(exe, "--version");
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.RedirectStandardOutput = true;
            psi.WorkingDirectory = Path.GetDirectoryName(exe);
            using (Process p = Process.Start(psi))
            {
                var output = p.StandardOutput.ReadToEndAsync();
                if (!p.WaitForExit(3000))
                {
                    try { p.Kill(); } catch (Exception) { }
                    return null;
                }
                Match m = Regex.Match(output.Result ?? "", @"git version (\d+)\.(\d+)(?:\.(\d+))?");
                if (!m.Success)
                {
                    return null;
                }
                return new Version(int.Parse(m.Groups[1].Value), int.Parse(m.Groups[2].Value),
                    m.Groups[3].Success ? int.Parse(m.Groups[3].Value) : 0);
            }
        }
        catch (Exception)
        {
            return null;
        }
    }

    private static Version FileVersion(string file)
    {
        try
        {
            FileVersionInfo info = FileVersionInfo.GetVersionInfo(file);
            if (info.FileMajorPart == 0 && info.FileMinorPart == 0 && info.FileBuildPart == 0)
            {
                return null;
            }
            return new Version(info.FileMajorPart, info.FileMinorPart, info.FileBuildPart);
        }
        catch (Exception)
        {
            return null;
        }
    }

    // Copies that belong to this or another WezTerm Plus tree are not system installs.
    private static bool IsOwnedByPlus(string dir, string appDir)
    {
        if (IsUnder(dir, appDir))
        {
            return true;
        }
        foreach (var folder in new[] { Environment.SpecialFolder.LocalApplicationData, Environment.SpecialFolder.CommonApplicationData })
        {
            if (IsUnder(dir, Path.Combine(Environment.GetFolderPath(folder), "WezTermPlus")))
            {
                return true;
            }
        }
        string cur = dir;
        for (int i = 0; i < 5 && cur != null; i++)
        {
            cur = Path.GetDirectoryName(cur);
            if (cur != null && File.Exists(Path.Combine(cur, "WezTermPlus.exe")))
            {
                return true;
            }
        }
        return false;
    }

    private static bool IsUnder(string dir, string root)
    {
        string r = Normalize(root);
        return r != null && (SamePath(dir, r) || dir.StartsWith(r + "\\", StringComparison.OrdinalIgnoreCase));
    }

    private static bool SamePath(string a, string b)
    {
        return string.Equals(a, b, StringComparison.OrdinalIgnoreCase);
    }

    // Accepts only absolute local paths, so the current directory is never searched.
    private static string Normalize(string dir)
    {
        if (string.IsNullOrEmpty(dir))
        {
            return null;
        }
        try
        {
            string d = Environment.ExpandEnvironmentVariables(dir.Trim().Trim('"').Trim());
            if (d.Length < 3 || d[1] != ':' || (d[2] != '\\' && d[2] != '/'))
            {
                return null;
            }
            if (new DriveInfo(d.Substring(0, 1)).DriveType == DriveType.Network)
            {
                return null;
            }
            return Path.GetFullPath(d).TrimEnd('\\');
        }
        catch (Exception)
        {
            return null;
        }
    }
}
