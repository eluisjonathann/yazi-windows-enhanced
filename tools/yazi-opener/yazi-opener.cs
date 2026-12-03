using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

class YaziOpener {
    [DllImport("user32.dll")]
    static extern bool SetForegroundWindow(IntPtr hWnd);

    [DllImport("user32.dll")]
    static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

    [DllImport("user32.dll")]
    static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);

    [DllImport("user32.dll", SetLastError = true)]
    static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

    [DllImport("user32.dll")]
    static extern bool BringWindowToTop(IntPtr hWnd);

    [DllImport("user32.dll")]
    static extern IntPtr GetForegroundWindow();

    [DllImport("kernel32.dll")]
    static extern uint GetCurrentThreadId();

    [DllImport("user32.dll")]
    static extern bool AttachThreadInput(uint idAttach, uint idAttachTo, bool fAttach);

    [DllImport("user32.dll", CharSet = CharSet.Auto, SetLastError = true)]
    static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);

    [DllImport("user32.dll", CharSet = CharSet.Auto, SetLastError = true)]
    static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);

    [DllImport("user32.dll", SetLastError = true)]
    static extern IntPtr FindWindow(string lpClassName, string lpWindowName);

    delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

    [DllImport("user32.dll")]
    static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);

    [DllImport("user32.dll")]
    static extern bool IsWindowVisible(IntPtr hWnd);

    const int SW_MAXIMIZE = 3;

    [STAThread]
    static void Main(string[] args) {
        if (args.Length < 1 || string.IsNullOrWhiteSpace(args[0])) return;

        string targetPath = CleanUriToPath(args[0]);
        if (string.IsNullOrWhiteSpace(targetPath)) return;

        string yaziExe = FindYaziExe();
        string yaExe = FindYaExe();

        IntPtr visibleTerminal = FindVisibleTerminalWindow();
        Process[] yaziProcs = Process.GetProcessesByName("yazi");

        if (visibleTerminal != IntPtr.Zero && yaziProcs.Length > 0) {
            if (File.Exists(yaExe)) {
                bool emitted = false;
                // 0. Intentar ID real registrado por init.lua en %TEMP%\yazi_current_instance.id
                string savedId = ReadCurrentInstanceId();
                if (!string.IsNullOrEmpty(savedId)) {
                    emitted = TryEmitTab(yaExe, savedId, targetPath);
                }
                // 1. Fallback a emit-to 0, emit-to 1 y emit directo
                if (!emitted && !TryEmitTab(yaExe, "0", targetPath)) {
                    if (!TryEmitTab(yaExe, "1", targetPath)) {
                        TryEmitTab(yaExe, null, targetPath);
                    }
                }
            }

            // Jamás abrir una pestaña nueva en la terminal si Yazi ya está visible y corriendo.
            // Siempre traer la ventana existente al frente.
            ForceForeground(visibleTerminal);
        } else {
            try {
                foreach (Process p in Process.GetProcessesByName("yazi")) {
                    try { p.Kill(); } catch { }
                }
                foreach (Process p in Process.GetProcessesByName("ya")) {
                    try { p.Kill(); } catch { }
                }
            } catch { }

            try {
                string wtArgs = string.Format("--title \"Yazi\" -d \"{0}\" \"{1}\" --client-id 1 \"{0}\"", targetPath, yaziExe);
                ProcessStartInfo psi = new ProcessStartInfo("wt.exe", wtArgs) {
                    UseShellExecute = true
                };
                Process.Start(psi);
            } catch {
                try {
                    ProcessStartInfo psi = new ProcessStartInfo(yaziExe, string.Format("--client-id 1 \"{0}\"", targetPath)) {
                        UseShellExecute = true
                    };
                    Process.Start(psi);
                } catch { }
            }

            Thread.Sleep(300);
            BringTerminalToFront();
        }
    }

    static string ReadCurrentInstanceId() {
        try {
            string idFile = Path.Combine(Path.GetTempPath(), "yazi_current_instance.id");
            if (File.Exists(idFile)) {
                string raw = File.ReadAllText(idFile, Encoding.UTF8).Trim();
                if (!string.IsNullOrEmpty(raw)) return raw;
            }
        } catch { }
        return null;
    }

    static bool TryEmitTab(string yaExe, string receiver, string targetPath) {
        try {
            string args = string.IsNullOrEmpty(receiver)
                ? string.Format("emit tab_create \"{0}\"", targetPath)
                : string.Format("emit-to {0} tab_create \"{1}\"", receiver, targetPath);

            ProcessStartInfo yaPsi = new ProcessStartInfo(yaExe, args) {
                UseShellExecute = false,
                CreateNoWindow = true,
                WindowStyle = ProcessWindowStyle.Hidden
            };
            using (Process p = Process.Start(yaPsi)) {
                if (p != null) {
                    bool finished = p.WaitForExit(1000);
                    if (finished && p.ExitCode == 0) {
                        return true;
                    }
                    try { if (!finished) p.Kill(); } catch { }
                }
            }
        } catch { }
        return false;
    }

    static IntPtr FindVisibleTerminalWindow() {
        IntPtr targetHwnd = IntPtr.Zero;
        EnumWindows((hWnd, lParam) => {
            if (!IsWindowVisible(hWnd)) return true;

            StringBuilder title = new StringBuilder(128);
            GetWindowText(hWnd, title, title.Capacity);
            if (title.ToString().IndexOf("Yazi", StringComparison.OrdinalIgnoreCase) >= 0) {
                targetHwnd = hWnd;
                return false;
            }

            StringBuilder cls = new StringBuilder(64);
            GetClassName(hWnd, cls, cls.Capacity);
            if (cls.ToString() == "CASCADIA_HOSTING_WINDOW_CLASS") {
                targetHwnd = hWnd;
                return false;
            }

            return true;
        }, IntPtr.Zero);
        return targetHwnd;
    }

    static string CleanUriToPath(string raw) {
        string s = raw.Trim('"', '\'', ' ', '\t', '\r', '\n');

        if (s.StartsWith("yazi:///", StringComparison.OrdinalIgnoreCase)) {
            s = s.Substring(8);
        } else if (s.StartsWith("yazi://", StringComparison.OrdinalIgnoreCase)) {
            s = s.Substring(7);
        } else if (s.StartsWith("yazi:", StringComparison.OrdinalIgnoreCase)) {
            s = s.Substring(5);
        } else if (s.StartsWith("file:///", StringComparison.OrdinalIgnoreCase)) {
            s = s.Substring(8);
        } else if (s.StartsWith("file://", StringComparison.OrdinalIgnoreCase)) {
            s = s.Substring(7);
        }

        if (s.StartsWith("open?path=", StringComparison.OrdinalIgnoreCase)) {
            s = s.Substring(10);
        }

        try {
            s = Uri.UnescapeDataString(s);
        } catch { }

        s = s.Replace('/', '\\');

        while (s.Length >= 3 && s[0] == '\\' && s[2] == ':') {
            s = s.Substring(1);
        }

        s = s.Trim('"', '\'', '(', ')');

        if (s.Length > 3 && s.EndsWith("\\")) {
            s = s.TrimEnd('\\');
        }

        try {
            if (Path.IsPathRooted(s)) {
                return Path.GetFullPath(s);
            }
        } catch { }

        return s;
    }

    static string FindYaziExe() {
        string localApp = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        string winGetLink = Path.Combine(localApp, @"Microsoft\WinGet\Links\yazi.exe");
        if (File.Exists(winGetLink)) return winGetLink;

        return "yazi.exe";
    }

    static string FindYaExe() {
        string localApp = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        string winGetLink = Path.Combine(localApp, @"Microsoft\WinGet\Links\ya.exe");
        if (File.Exists(winGetLink)) return winGetLink;

        return "ya.exe";
    }

    static void ForceForeground(IntPtr hWnd) {
        if (hWnd == IntPtr.Zero) return;

        keybd_event(0, 0, 0, UIntPtr.Zero);

        IntPtr fgWnd = GetForegroundWindow();
        uint unusedPid;
        uint fgThread = GetWindowThreadProcessId(fgWnd, out unusedPid);
        uint curThread = GetCurrentThreadId();

        if (fgThread != curThread && fgThread != 0) {
            AttachThreadInput(curThread, fgThread, true);
        }

        ShowWindow(hWnd, SW_MAXIMIZE);
        BringWindowToTop(hWnd);
        SetForegroundWindow(hWnd);

        if (fgThread != curThread && fgThread != 0) {
            AttachThreadInput(curThread, fgThread, false);
        }
    }

    static void BringTerminalToFront() {
        try {
            IntPtr wtHwnd = FindVisibleTerminalWindow();
            if (wtHwnd != IntPtr.Zero) {
                ForceForeground(wtHwnd);
            }
        } catch { }
    }
}
