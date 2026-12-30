using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

internal static class Program
{
    [STAThread]
    private static int Main(string[] args)
    {
        // Headless modes used by the installer and tests must never show a dialog.
        if (args.Length > 0 && Array.IndexOf(HeadlessModes, args[0]) >= 0)
        {
            try
            {
                return RunHeadless(args);
            }
            catch (Exception ex)
            {
                Console.Error.WriteLine(ex.Message);
                return 2;
            }
        }

        try
        {
            return Run(args);
        }
        catch (Exception ex)
        {
            MessageBox.Show(ex.Message, "WezTerm Plus", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool SetConsoleCtrlHandler(IntPtr handlerRoutine, bool add);

    private static readonly string[] HeadlessModes = { "--detect-tools", "--check-tool", "--resolve-tools", "--install-tool", "--fetch-tool", "--resolve-cwd" };

    private static int RunHeadless(string[] args)
    {
        ToolProgress quiet = delegate { };
        switch (args[0])
        {
            case "--detect-tools":
                ToolDetection.WriteReport(args[1], args.Length > 2 ? args[2] : null);
                return 0;
            case "--check-tool":
                ToolDetection.WriteCheck(args[1], args[2], args[3]);
                return 0;
            case "--install-tool":
                ToolInstaller.Install(args[1], args[2], args[3], quiet);
                return 0;
            case "--resolve-cwd":
                ToolDetection.WriteIni(args[1], "[cwd]\r\ncwd=" + ResolveCwd(args) + "\r\n");
                return 0;
            case "--fetch-tool":
                ToolInstaller.DownloadAndInstall(args[1], args[2], quiet);
                return 0;
        }
        string exePath = Assembly.GetExecutingAssembly().Location;
        string appDir = Path.GetFullPath(Path.GetDirectoryName(exePath));
        string userData = UserDataDir(appDir, IsPortable(appDir, exePath, args));
        ToolChoice git = ResolveTool("git", appDir, userData, args);
        ToolChoice clink = ResolveTool("clink", appDir, userData, args);
        ToolDetection.WriteIni(args[1], "[tools]\r\n" +
            "git=" + git.Source + "\r\ngit_dir=" + git.Dir + "\r\n" +
            "clink=" + clink.Source + "\r\nclink_dir=" + clink.Dir + "\r\n");
        return 0;
    }

    private static string UserDataDir(string appDir, bool portable)
    {
        return portable
            ? Path.Combine(appDir, "data")
            : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "WezTermPlus");
    }

    private static ToolChoice ResolveTool(string kind, string appDir, string userData, string[] args)
    {
        bool forcePrivate = Environment.GetEnvironmentVariable("WEZTERM_PLUS_USE_PRIVATE") == "1" ||
            Array.IndexOf(args, "--use-private") >= 0;
        string privateDir = null;
        foreach (string root in new[] { appDir, Path.Combine(userData, "tools") })
        {
            if (ToolInstaller.IsPresent(root, kind))
            {
                privateDir = Path.GetDirectoryName(Path.Combine(root, kind, ToolInstaller.ExeRelPath(kind)));
                break;
            }
        }
        string recorded = ToolDetection.ReadIni(Path.Combine(appDir, "tools.ini"), kind);
        return ToolDetection.Choose(privateDir, recorded, forcePrivate,
            delegate { return kind == "git" ? ToolDetection.FindGit(appDir) : ToolDetection.FindClink(appDir); });
    }

    // Offers to download tools that are neither installed nor already fetched.
    // Returns false when Clink is still unavailable.
    private static bool OfferDownloads(string appDir, string userData, bool needClink, bool needGit)
    {
        string skipGit = Path.Combine(userData, "skip-git-download");
        var kinds = new System.Collections.Generic.List<string>();
        if (needClink) kinds.Add("clink");
        if (needGit && !File.Exists(skipGit)) kinds.Add("git");
        if (kinds.Count == 0)
        {
            return true;
        }
        string question = "这台电脑上没有找到可用的以下组件：\r\n\r\n" + ToolInstaller.Describe(kinds.ToArray()) +
            "\r\n是否现在下载？";
        if (!needClink)
        {
            question += "\r\n选择“否”将不带 Git 启动，之后不再询问。";
        }
        if (MessageBox.Show(question, "WezTerm Plus", MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes)
        {
            if (!needClink)
            {
                File.WriteAllText(skipGit, "Delete this file to be asked again.\r\n");
            }
            return !needClink;
        }
        string root = ToolInstaller.IsWritable(appDir) ? appDir : Path.Combine(userData, "tools");
        while (true)
        {
            kinds.RemoveAll(delegate(string k) { return ToolInstaller.IsPresent(root, k); });
            string error = ToolInstaller.RunWithWindow(kinds.ToArray(), root);
            if (error == null)
            {
                return true;
            }
            if (MessageBox.Show("下载或安装失败：\r\n" + error + "\r\n\r\n请检查网络后重试。", "WezTerm Plus",
                    MessageBoxButtons.RetryCancel, MessageBoxIcon.Error) != DialogResult.Retry)
            {
                return !needClink || ToolInstaller.IsPresent(root, "clink");
            }
        }
    }

    private static int Run(string[] args)
    {
        // Detached or redirected parents can inherit "ignore Ctrl+C". ConPTY
        // children keep that attribute, so ping/Node would ignore interrupt.
        SetConsoleCtrlHandler(IntPtr.Zero, false);

        string exePath = Assembly.GetExecutingAssembly().Location;
        string appDir = Path.GetDirectoryName(exePath);
        if (string.IsNullOrEmpty(appDir))
        {
            throw new InvalidOperationException("Unable to resolve WezTerm Plus install directory.");
        }
        appDir = Path.GetFullPath(appDir);

        bool portable = IsPortable(appDir, exePath, args);
        string userData = UserDataDir(appDir, portable);

        if (portable)
        {
            EnsureWritable(userData);
        }

        string profile = Path.Combine(userData, "profile");
        Directory.CreateDirectory(userData);
        Directory.CreateDirectory(profile);
        Directory.CreateDirectory(Path.Combine(userData, "cache"));
        Directory.CreateDirectory(Path.Combine(userData, "logs"));

        string templates = Path.Combine(appDir, "config", "windows");
        SyncTemplate(Path.Combine(templates, "clink_settings"), Path.Combine(profile, "clink_settings"), LegacySettingsHash, true);
        SyncTemplate(Path.Combine(templates, "inputrc"), Path.Combine(profile, ".inputrc"), LegacyInputrcHash, false);
        SyncTemplate(Path.Combine(templates, "fast-git.clinkprompt"), Path.Combine(profile, "fast-git.clinkprompt"), LegacyPromptHash, false);
        CopyIfMissing(Path.Combine(appDir, "config", "user-override.example.lua"), Path.Combine(userData, "wezterm.lua.example"));

        string weztermGui = Path.Combine(appDir, "wezterm", "wezterm-gui.exe");
        string configFile = Path.Combine(appDir, "config", "wezterm.lua");
        if (!File.Exists(weztermGui))
        {
            throw new FileNotFoundException("Bundled wezterm-gui.exe was not found.", weztermGui);
        }
        if (!File.Exists(configFile))
        {
            throw new FileNotFoundException("Bundled config was not found.", configFile);
        }

        ToolChoice gitChoice = ResolveTool("git", appDir, userData, args);
        ToolChoice clinkChoice = ResolveTool("clink", appDir, userData, args);
        if (gitChoice.Source == "missing" || clinkChoice.Source == "missing")
        {
            if (!OfferDownloads(appDir, userData, clinkChoice.Source == "missing", gitChoice.Source == "missing"))
            {
                return 1;
            }
            gitChoice = ResolveTool("git", appDir, userData, args);
            clinkChoice = ResolveTool("clink", appDir, userData, args);
        }

        // Clink 1.9.38 fails to load its DLL from non-ASCII install paths.
        string runtimeRoot = PickAsciiRuntimeRoot(userData, appDir);
        string clinkDir = EnsureAsciiClinkRuntime(clinkChoice.Dir, runtimeRoot);
        string clink = Path.Combine(clinkDir, "clink_x64.exe");
        if (!File.Exists(clink))
        {
            throw new FileNotFoundException("Clink was not found.", clink);
        }
        string completions = PreferAsciiPath(Path.Combine(appDir, "clink-completions"), runtimeRoot, "clink-completions");
        string prompt = Path.Combine(profile, "fast-git.clinkprompt");
        if (!File.Exists(prompt))
        {
            prompt = Path.Combine(appDir, "config", "windows", "fast-git.clinkprompt");
        }
        string safeProfile = profile;
        if (!IsAscii(profile))
        {
            string shortProfile = TryShortPath(profile);
            if (!string.IsNullOrEmpty(shortProfile) && IsAscii(shortProfile))
            {
                safeProfile = shortProfile;
            }
        }

        var psi = new ProcessStartInfo();
        psi.FileName = weztermGui;
        psi.WorkingDirectory = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;
        psi.Arguments = "--config-file " + Quote(configFile) + " start --always-new-process";
        string cwd = ResolveCwd(args);
        if (cwd != null)
        {
            psi.Arguments += " --cwd " + Quote(cwd);
        }

        string path = Environment.GetEnvironmentVariable("PATH") ?? "";
        // A system Git that is already on PATH keeps the user's own ordering.
        string gitPrefix = gitChoice.OnPath ? "" : gitChoice.Dir;
        psi.EnvironmentVariables["PATH"] = clinkDir + ";" + (gitPrefix.Length > 0 ? gitPrefix + ";" : "") + path;
        psi.EnvironmentVariables["WEZTERM_PLUS_GIT_DIR"] = gitPrefix.Length > 0 ? gitPrefix : "none";
        psi.EnvironmentVariables["WEZTERM_PLUS_GIT_SOURCE"] = gitChoice.Source;
        psi.EnvironmentVariables["WEZTERM_PLUS_CLINK_SOURCE"] = clinkChoice.Source;
        psi.EnvironmentVariables["WEZTERM_PLUS_ROOT"] = appDir;
        psi.EnvironmentVariables["WEZTERM_PLUS_USERDATA"] = userData;
        psi.EnvironmentVariables["WEZTERM_PLUS_PROFILE"] = safeProfile;
        psi.EnvironmentVariables["WEZTERM_PLUS_CLINK"] = clink;
        psi.EnvironmentVariables["WEZTERM_PLUS_CLINK_DIR"] = clinkDir;
        psi.EnvironmentVariables["CLINK_PROFILE"] = safeProfile;
        // Clink appends "clink_settings" to CLINK_SETTINGS; the value is a directory.
        psi.EnvironmentVariables["CLINK_SETTINGS"] = safeProfile;
        psi.EnvironmentVariables["CLINK_PATH"] = completions;
        psi.EnvironmentVariables["CLINK_CUSTOMPROMPT"] = prompt;
        psi.EnvironmentVariables["CLINK_NOAUTORUN"] = "1";
        if (portable)
        {
            psi.EnvironmentVariables["WEZTERM_PLUS_PORTABLE"] = "1";
        }
        if (psi.EnvironmentVariables.ContainsKey("WEZTERM_CONFIG_FILE"))
        {
            psi.EnvironmentVariables.Remove("WEZTERM_CONFIG_FILE");
        }

        Process.Start(psi);
        return 0;
    }

    // Reads the directory given by --cwd, which the Explorer context menu passes.
    private static string ResolveCwd(string[] args)
    {
        int i = Array.IndexOf(args, "--cwd");
        if (i < 0 || i + 1 >= args.Length)
        {
            return null;
        }
        // A quoted "C:\" reaches the program as C:" because \" escapes the quote.
        string dir = args[i + 1].TrimEnd('"').Trim();
        if (dir.Length == 2 && dir[1] == ':')
        {
            dir += "\\";
        }
        if (dir.Length == 0)
        {
            return null;
        }
        try
        {
            dir = Path.GetFullPath(dir);
        }
        catch (Exception)
        {
            return null;
        }
        return Directory.Exists(dir) ? dir : null;
    }

    private static bool IsPortable(string appDir, string exePath, string[] args)
    {
        if (File.Exists(Path.Combine(appDir, "portable.flag")))
        {
            return true;
        }
        string name = Path.GetFileNameWithoutExtension(exePath) ?? "";
        if (name.IndexOf("Portable", StringComparison.OrdinalIgnoreCase) >= 0)
        {
            return true;
        }
        foreach (string arg in args)
        {
            if (string.Equals(arg, "--portable", StringComparison.OrdinalIgnoreCase))
            {
                return true;
            }
        }
        return false;
    }

    private static void EnsureWritable(string dir)
    {
        try
        {
            Directory.CreateDirectory(dir);
            string probe = Path.Combine(dir, ".write-test");
            File.WriteAllText(probe, "ok", Encoding.UTF8);
            File.Delete(probe);
        }
        catch (Exception ex)
        {
            throw new InvalidOperationException(
                "便携目录不可写: " + dir + Environment.NewLine +
                "请把 WezTerm Plus 复制到可写位置后再启动。" + Environment.NewLine +
                ex.Message);
        }
    }

    private static void CopyIfMissing(string src, string dst)
    {
        if (File.Exists(dst) || !File.Exists(src))
        {
            return;
        }
        Directory.CreateDirectory(Path.GetDirectoryName(dst));
        File.Copy(src, dst, false);
    }

    // Hashes of the templates shipped before stamps were recorded.
    private const string LegacyPromptHash = "394ad9487cee2d9e08a12e4aad18ee56d49f72cb11ff37781e11d16d760faf3f";
    private const string LegacySettingsHash = "87fe2dcf26e7252398b047aba710b9418e10a66b54fc4fb6815a7384068536d1";
    private const string LegacyInputrcHash = "ab2811afac72de91a1fef0a708a46f6a56580cf6ca7afe792698493c0e96e453";

    // Copies a template, and refreshes an earlier copy unless the user edited it.
    private static void SyncTemplate(string src, string dst, string legacyHash, bool settings)
    {
        if (!File.Exists(src))
        {
            return;
        }
        string stamp = dst + ".sha256";
        string stamped = File.Exists(stamp) ? File.ReadAllText(stamp).Trim() : null;
        string wanted = TemplateHash(src, settings);
        if (File.Exists(dst))
        {
            string current = TemplateHash(dst, settings);
            if (current == wanted)
            {
                if (stamped != wanted)
                {
                    File.WriteAllText(stamp, wanted);
                }
                return;
            }
            if (current != (stamped ?? legacyHash))
            {
                return;
            }
        }
        File.Copy(src, dst, true);
        File.WriteAllText(stamp, wanted);
    }

    private static string TemplateHash(string file, bool settings)
    {
        string text = File.ReadAllText(file, Encoding.UTF8).Replace("\r\n", "\n");
        if (settings)
        {
            // `clink set` rewrites comments and ordering, so compare only the values.
            var entries = new System.Collections.Generic.List<string>();
            foreach (string raw in text.Split('\n'))
            {
                string line = raw.Trim();
                int eq = line.IndexOf('=');
                if (line.StartsWith("#") || eq < 0)
                {
                    continue;
                }
                entries.Add(line.Substring(0, eq).Trim() + "=" + line.Substring(eq + 1).Trim());
            }
            entries.Sort(StringComparer.Ordinal);
            text = string.Join("\n", entries.ToArray());
        }
        using (var sha = System.Security.Cryptography.SHA256.Create())
        {
            return BitConverter.ToString(sha.ComputeHash(Encoding.UTF8.GetBytes(text))).Replace("-", "").ToLowerInvariant();
        }
    }

    private static string Quote(string value)
    {
        if (string.IsNullOrEmpty(value))
        {
            return "\"\"";
        }
        string escaped = value.Replace("\"", "\\\"");
        // Backslashes before the closing quote must be doubled, as in "C:\\".
        int trailing = escaped.Length - escaped.TrimEnd('\\').Length;
        return "\"" + escaped + new string('\\', trailing) + "\"";
    }

    private static bool IsAscii(string value)
    {
        if (string.IsNullOrEmpty(value))
        {
            return true;
        }
        for (int i = 0; i < value.Length; i++)
        {
            if (value[i] > 127)
            {
                return false;
            }
        }
        return true;
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern int GetShortPathName(string lpszLongPath, StringBuilder lpszShortPath, int cchBuffer);

    private static string TryShortPath(string path)
    {
        if (string.IsNullOrEmpty(path) || !Directory.Exists(path) && !File.Exists(path))
        {
            return null;
        }
        StringBuilder sb = new StringBuilder(1024);
        int n = GetShortPathName(path, sb, sb.Capacity);
        if (n <= 0)
        {
            return null;
        }
        return sb.ToString();
    }

    private static string PickAsciiRuntimeRoot(string userData, string appDir)
    {
        string[] candidates = new string[]
        {
            Path.Combine(userData, "runtime"),
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "WezTermPlus", "runtime"),
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "WezTermPlus", "runtime"),
        };
        foreach (string candidate in candidates)
        {
            try
            {
                Directory.CreateDirectory(candidate);
                if (IsAscii(candidate))
                {
                    return candidate;
                }
                string shortPath = TryShortPath(candidate);
                if (!string.IsNullOrEmpty(shortPath) && IsAscii(shortPath))
                {
                    return shortPath;
                }
            }
            catch
            {
            }
        }
        string appShort = TryShortPath(appDir);
        if (!string.IsNullOrEmpty(appShort) && IsAscii(appShort))
        {
            return Path.Combine(appShort, "runtime");
        }
        throw new InvalidOperationException(
            "Clink cannot load from a non-ASCII path, and no ASCII runtime directory is available.");
    }

    private static string PreferAsciiPath(string path, string runtimeRoot, string copyName)
    {
        if (IsAscii(path))
        {
            return path;
        }
        string shortPath = TryShortPath(path);
        if (!string.IsNullOrEmpty(shortPath) && IsAscii(shortPath))
        {
            return shortPath;
        }
        string dest = Path.Combine(runtimeRoot, copyName);
        CopyDirectory(path, dest);
        return dest;
    }

    private static string EnsureAsciiClinkRuntime(string sourceClink, string runtimeRoot)
    {
        if (IsAscii(sourceClink) && File.Exists(Path.Combine(sourceClink, "clink_x64.exe")))
        {
            return sourceClink;
        }
        string dest = Path.Combine(runtimeRoot, "clink");
        string stampSrc = Path.Combine(sourceClink, "clink_dll_x64.dll");
        string stampDst = Path.Combine(dest, "clink_dll_x64.dll");
        bool needCopy = !File.Exists(Path.Combine(dest, "clink_x64.exe")) || !File.Exists(stampDst);
        if (!needCopy && File.Exists(stampSrc))
        {
            needCopy = new FileInfo(stampSrc).Length != new FileInfo(stampDst).Length
                || File.GetLastWriteTimeUtc(stampSrc) != File.GetLastWriteTimeUtc(stampDst);
        }
        if (needCopy)
        {
            CopyDirectory(sourceClink, dest);
        }
        return dest;
    }

    private static void CopyDirectory(string src, string dst)
    {
        if (!Directory.Exists(src))
        {
            throw new DirectoryNotFoundException(src);
        }
        Directory.CreateDirectory(dst);
        foreach (string file in Directory.GetFiles(src))
        {
            string target = Path.Combine(dst, Path.GetFileName(file));
            File.Copy(file, target, true);
        }
        foreach (string dir in Directory.GetDirectories(src))
        {
            CopyDirectory(dir, Path.Combine(dst, Path.GetFileName(dir)));
        }
    }
}
