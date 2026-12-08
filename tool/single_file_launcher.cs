// 爪爪 · 桌面宠物 单文件启动器
// 由 csc.exe(.NET Framework 4.x) 编译，payload.zip 以 .NET 原生 Deflate 压缩
// 嵌入为清单资源（/resource:payload.zip,payload.zip）。
// 运行时解压到 %LOCALAPPDATA%\zhuazhua\app（固定目录，resolvedExecutable 稳定，
// 开机自启/保存并重启指向的路径长期有效），随后启动真正的宠物 exe。
// 重新编译命令见 tool/build_single_exe.sh。
using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;

static class Launcher
{
    // 构建标识：变更后首次运行会重新解压覆盖（stamp 不匹配即重解压）
    const string BuildId = "1.1.0+2-20261208";
    const string AppExe = "zoo_desktop_pet.exe";

    [STAThread]
    static void Main()
    {
        try
        {
            string root = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "zhuazhua", "app");
            string exe = Path.Combine(root, AppExe);
            string stamp = Path.Combine(root, "build_stamp.txt");

            // 串行化并发启动：两个启动器同时首次运行时避免写同一目录
            using (Mutex mtx = new Mutex(false, "zhuazhua_single_launcher"))
            {
                mtx.WaitOne();
                try
                {
                    if (!IsExtracted(exe, stamp))
                    {
                        Extract(root, stamp);
                    }
                }
                finally
                {
                    mtx.ReleaseMutex();
                }
            }

            // 双开防护由宠物本体的命名互斥体负责（第二个实例会自行退出）
            Process.Start(new ProcessStartInfo(exe)
            {
                WorkingDirectory = root,
                UseShellExecute = true
            });
        }
        catch (Exception ex)
        {
            MessageBox.Show("启动失败: " + ex.Message, "爪爪",
                MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
    }

    static bool IsExtracted(string exe, string stamp)
    {
        if (!File.Exists(exe) || !File.Exists(stamp)) return false;
        try
        {
            return File.ReadAllText(stamp).Trim() == BuildId;
        }
        catch
        {
            return false;
        }
    }

    static void Extract(string root, string stamp)
    {
        Directory.CreateDirectory(root);
        string fullRoot = Path.GetFullPath(root);
        using (Stream res = Assembly.GetExecutingAssembly()
               .GetManifestResourceStream("payload.zip"))
        {
            if (res == null) throw new Exception("找不到内嵌资源 payload.zip");
            using (ZipArchive zip = new ZipArchive(res, ZipArchiveMode.Read))
            {
                foreach (ZipArchiveEntry entry in zip.Entries)
                {
                    string name = entry.FullName.Replace('/', '\\');
                    if (name.EndsWith("\\"))
                    {
                        Directory.CreateDirectory(
                            Path.GetFullPath(Path.Combine(root, name)));
                        continue;
                    }
                    string dest = Path.GetFullPath(Path.Combine(root, name));
                    // 路径穿越防护：解压目标必须落在 root 之内
                    if (!dest.StartsWith(fullRoot + Path.DirectorySeparatorChar,
                            StringComparison.OrdinalIgnoreCase))
                    {
                        continue;
                    }
                    string dir = Path.GetDirectoryName(dest);
                    if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
                    try
                    {
                        entry.ExtractToFile(dest, true);
                    }
                    catch (IOException)
                    {
                        // 文件被运行中的旧实例占用：保留现有文件继续
                    }
                    catch (UnauthorizedAccessException)
                    {
                    }
                }
            }
        }
        File.WriteAllText(stamp, BuildId);
    }
}
