using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Windows.Forms;

internal sealed class ToolPackage
{
    public string Kind;
    public string Name;
    public string Version;
    public string FileName;
    public string Url;
    public string Sha256;
    public long Size;
}

internal delegate void ToolProgress(string status, int percent);

// Downloads, verifies, and unpacks the pinned Git and Clink packages.
// ToolPins is generated from dependencies.lock.json at build time.
internal static class ToolInstaller
{
    private const string Stamp = ".wtp-sha256";
    // Optional base URL serving the same file names. The pinned SHA256 still applies.
    private const string MirrorVar = "WEZTERM_PLUS_DOWNLOAD_MIRROR";

    public static ToolPackage Get(string kind)
    {
        if (kind == "git") return ToolPins.Git;
        if (kind == "clink") return ToolPins.Clink;
        throw new ArgumentException("unknown tool: " + kind);
    }

    public static string ExeRelPath(string kind)
    {
        return kind == "git" ? @"cmd\git.exe" : "clink_x64.exe";
    }

    public static string ResolveUrl(ToolPackage pkg)
    {
        string mirror = Environment.GetEnvironmentVariable(MirrorVar);
        if (string.IsNullOrEmpty(mirror))
        {
            return pkg.Url;
        }
        Uri uri = new Uri(mirror.TrimEnd('/') + "/" + pkg.FileName);
        bool loopback = uri.Scheme == "http" && uri.Host == "127.0.0.1";
        if (uri.Scheme != "https" && !loopback)
        {
            throw new InvalidOperationException(MirrorVar + " must be an HTTPS URL.");
        }
        return uri.AbsoluteUri;
    }

    public static bool IsPresent(string root, string kind)
    {
        return File.Exists(Path.Combine(root, kind, ExeRelPath(kind)));
    }

    public static bool IsCurrent(string root, string kind)
    {
        string stamp = Path.Combine(root, kind, Stamp);
        return IsPresent(root, kind) && File.Exists(stamp) &&
            string.Equals(File.ReadAllText(stamp).Trim(), Get(kind).Sha256, StringComparison.OrdinalIgnoreCase);
    }

    public static void DownloadAndInstall(string kind, string root, ToolProgress progress)
    {
        ToolPackage pkg = Get(kind);
        Directory.CreateDirectory(root);
        string archive = Path.Combine(root, pkg.FileName);
        try
        {
            Download(pkg, archive, progress);
            Install(kind, archive, root, progress);
        }
        finally
        {
            TryDelete(archive);
        }
    }

    private static void Download(ToolPackage pkg, string dest, ToolProgress progress)
    {
        ServicePointManager.SecurityProtocol |= (SecurityProtocolType)3072; // TLS 1.2
        var req = (HttpWebRequest)WebRequest.Create(ResolveUrl(pkg));
        req.UserAgent = "WezTermPlus";
        req.Timeout = 30000;
        req.ReadWriteTimeout = 60000;
        using (var resp = (HttpWebResponse)req.GetResponse())
        using (Stream input = resp.GetResponseStream())
        using (var output = new FileStream(dest, FileMode.Create, FileAccess.Write))
        {
            long total = resp.ContentLength > 0 ? resp.ContentLength : pkg.Size;
            long done = 0;
            int last = -1;
            byte[] buf = new byte[81920];
            int n;
            while ((n = input.Read(buf, 0, buf.Length)) > 0)
            {
                output.Write(buf, 0, n);
                done += n;
                int pct = total > 0 ? (int)Math.Min(100, done * 100 / total) : 0;
                if (pct != last)
                {
                    last = pct;
                    progress("正在下载 " + pkg.Name + " " + pkg.Version + "  " + (done / 1048576) + " / " + (total / 1048576) + " MB", pct);
                }
            }
        }
    }

    public static void Install(string kind, string archive, string root, ToolProgress progress)
    {
        ToolPackage pkg = Get(kind);
        progress("正在校验 " + pkg.Name, -1);
        string actual = Sha256(archive);
        if (!string.Equals(actual, pkg.Sha256, StringComparison.OrdinalIgnoreCase))
        {
            throw new InvalidDataException(pkg.Name + " 校验失败（SHA256 不匹配）: " + actual);
        }

        progress("正在解压 " + pkg.Name, -1);
        root = Path.GetFullPath(root);
        string dest = Path.Combine(root, kind);
        string work = Path.Combine(root, kind + ".partial");
        DeleteDir(work);
        Directory.CreateDirectory(work);
        try
        {
            string content = work;
            if (kind == "git")
            {
                ExtractSfx(archive, work);
            }
            else
            {
                ZipFile.ExtractToDirectory(archive, work);
                if (!File.Exists(Path.Combine(work, ExeRelPath(kind))))
                {
                    string[] found = Directory.GetFiles(work, ExeRelPath(kind), SearchOption.AllDirectories);
                    if (found.Length == 1)
                    {
                        content = Path.GetDirectoryName(found[0]);
                    }
                }
            }
            if (!File.Exists(Path.Combine(content, ExeRelPath(kind))))
            {
                throw new InvalidDataException(pkg.Name + " 解压后缺少 " + ExeRelPath(kind));
            }
            File.WriteAllText(Path.Combine(content, Stamp), pkg.Sha256);
            DeleteDir(dest);
            MoveDir(content, dest);
        }
        finally
        {
            try { DeleteDir(work); } catch (Exception) { }
        }
    }

    private static void ExtractSfx(string archive, string dest)
    {
        // Official unattended switches of the PortableGit self-extractor.
        var psi = new ProcessStartInfo(archive, "-y -o\"" + dest + "\"");
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;
        psi.WorkingDirectory = Path.GetDirectoryName(Path.GetFullPath(archive));
        using (Process p = Process.Start(psi))
        {
            p.WaitForExit();
            if (p.ExitCode != 0)
            {
                throw new IOException("PortableGit 解压失败，退出码 " + p.ExitCode);
            }
        }
    }

    private static void MoveDir(string src, string dst)
    {
        // Antivirus scanners briefly hold freshly extracted files.
        for (int i = 0; ; i++)
        {
            try
            {
                Directory.Move(src, dst);
                return;
            }
            catch (Exception e)
            {
                if (i >= 20 || !(e is IOException || e is UnauthorizedAccessException))
                {
                    throw;
                }
                Thread.Sleep(500);
            }
        }
    }

    private static void DeleteDir(string dir)
    {
        if (!Directory.Exists(dir))
        {
            return;
        }
        foreach (string f in Directory.GetFiles(dir, "*", SearchOption.AllDirectories))
        {
            File.SetAttributes(f, FileAttributes.Normal);
        }
        Directory.Delete(dir, true);
    }

    private static void TryDelete(string file)
    {
        try { File.Delete(file); } catch (Exception) { }
    }

    private static string Sha256(string file)
    {
        using (var sha = SHA256.Create())
        using (var s = File.OpenRead(file))
        {
            var sb = new StringBuilder();
            foreach (byte b in sha.ComputeHash(s))
            {
                sb.Append(b.ToString("x2"));
            }
            return sb.ToString();
        }
    }

    public static bool IsWritable(string dir)
    {
        try
        {
            Directory.CreateDirectory(dir);
            string probe = Path.Combine(dir, ".wtp-" + Guid.NewGuid().ToString("N"));
            File.WriteAllText(probe, "");
            File.Delete(probe);
            return true;
        }
        catch (Exception)
        {
            return false;
        }
    }

    public static string Describe(string[] kinds)
    {
        var sb = new StringBuilder();
        foreach (string kind in kinds)
        {
            ToolPackage pkg = Get(kind);
            sb.Append("  ").Append(pkg.Name).Append(' ').Append(pkg.Version)
              .Append("（约 ").Append(Math.Max(1, pkg.Size / 1048576)).Append(" MB）\r\n");
        }
        return sb.ToString();
    }

    // Runs the downloads behind a small progress window. Returns null on success.
    public static string RunWithWindow(string[] kinds, string root)
    {
        string error = null;
        using (var form = new Form())
        {
            form.Text = "WezTerm Plus";
            form.Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
            form.FormBorderStyle = FormBorderStyle.FixedDialog;
            form.ControlBox = false;
            form.StartPosition = FormStartPosition.CenterScreen;
            form.AutoScaleMode = AutoScaleMode.Dpi;
            form.Font = SystemFonts.MessageBoxFont;
            form.ClientSize = new Size(440, 90);
            var label = new Label { Left = 16, Top = 16, Width = 408, Height = 24, Text = "正在准备下载…" };
            var bar = new ProgressBar { Left = 16, Top = 48, Width = 408, Height = 20 };
            form.Controls.Add(label);
            form.Controls.Add(bar);

            ToolProgress progress = delegate(string status, int pct)
            {
                form.BeginInvoke((MethodInvoker)delegate
                {
                    label.Text = status;
                    if (pct < 0)
                    {
                        bar.Style = ProgressBarStyle.Marquee;
                    }
                    else
                    {
                        bar.Style = ProgressBarStyle.Continuous;
                        bar.Value = pct;
                    }
                });
            };
            form.Shown += delegate
            {
                var worker = new Thread(delegate()
                {
                    try
                    {
                        foreach (string kind in kinds)
                        {
                            DownloadAndInstall(kind, root, progress);
                        }
                    }
                    catch (Exception e)
                    {
                        error = e.Message;
                    }
                    form.BeginInvoke((MethodInvoker)form.Close);
                });
                worker.IsBackground = true;
                worker.Start();
            };
            Application.EnableVisualStyles();
            form.ShowDialog();
        }
        return error;
    }
}
