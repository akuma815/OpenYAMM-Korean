using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;

internal static class ReviewLauncher
{
    private const int RawTargetPath = 0x1;
    private const int RemoveDefinition = 0x2;
    private const int ExactMatchOnRemove = 0x4;
    private const int NoBroadcast = 0x8;

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool DefineDosDevice(int flags, string device, string target);

    [STAThread]
    private static int Main()
    {
        string drive = null;
        string deviceTarget = null;
        try
        {
            var profile = new DirectoryInfo(AppDomain.CurrentDomain.BaseDirectory);
            string root = profile.Parent.FullName;
            string subst = Path.Combine(Environment.SystemDirectory, "subst.exe");
            for (char letter = 'Z'; letter >= 'D'; letter--)
            {
                string candidate = letter + ":";
                if (Array.Exists(Environment.GetLogicalDrives(), item => item.StartsWith(candidate, StringComparison.OrdinalIgnoreCase)))
                    continue;
                using (Process map = Process.Start(new ProcessStartInfo(subst, candidate + " \"" + root + "\"")
                {
                    UseShellExecute = false,
                    CreateNoWindow = true
                }))
                {
                    map.WaitForExit();
                    if (map.ExitCode != 0)
                        continue;
                }
                drive = candidate;
                deviceTarget = @"\??\" + root;
                break;
            }
            if (drive == null)
                throw new IOException("OpenYAMM의 한글 경로를 우회할 임시 드라이브를 만들 수 없습니다. 영문 경로에 설치한 OpenYAMM을 선택하세요.");

            string app = drive + @"\app\3.10";
            string userData = drive + @"\" + profile.Name;
            using (Process game = Process.Start(new ProcessStartInfo(
                Path.Combine(app, "openyamm.exe"), "--asset-root \"" + app + "\" --user-data \"" + userData + "\"")
            {
                UseShellExecute = false,
                WorkingDirectory = userData
            }))
            {
                game.WaitForExit();
                return game.ExitCode;
            }
        }
        catch (Exception ex)
        {
            MessageBox.Show(ex.Message, "OpenYAMM 한국어 검토판", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
        finally
        {
            if (drive != null)
                DefineDosDevice(RawTargetPath | RemoveDefinition | ExactMatchOnRemove | NoBroadcast, drive, deviceTarget);
        }
    }
}
