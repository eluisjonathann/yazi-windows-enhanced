using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using Microsoft.VisualBasic.FileIO;

class YaziClip {
    [DllImport("user32.dll", SetLastError = true)]
    static extern bool OpenClipboard(IntPtr hWndNewOwner);

    [DllImport("user32.dll", SetLastError = true)]
    static extern bool EmptyClipboard();

    [DllImport("user32.dll", SetLastError = true)]
    static extern IntPtr SetClipboardData(uint uFormat, IntPtr hMem);

    [DllImport("user32.dll", SetLastError = true)]
    static extern IntPtr GetClipboardData(uint uFormat);

    [DllImport("user32.dll", SetLastError = true)]
    static extern bool IsClipboardFormatAvailable(uint uFormat);

    [DllImport("user32.dll", SetLastError = true)]
    static extern bool CloseClipboard();

    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern IntPtr CreateWindowEx(
        int dwExStyle, string lpClassName, string lpWindowName, int dwStyle,
        int x, int y, int nWidth, int nHeight,
        IntPtr hWndParent, IntPtr hMenu, IntPtr hInstance, IntPtr lpParam);

    [DllImport("user32.dll", SetLastError = true)]
    static extern bool DestroyWindow(IntPtr hWnd);

    static readonly IntPtr HWND_MESSAGE = new IntPtr(-3);

    static IntPtr CreateClipboardOwnerWindow() {
        return CreateWindowEx(0, "STATIC", "YaziClipOwner", 0, 0, 0, 0, 0, HWND_MESSAGE, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero);
    }

    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Auto)]
    static extern uint RegisterClipboardFormat(string lpszFormat);

    [DllImport("shell32.dll", CharSet = CharSet.Auto)]
    static extern uint DragQueryFile(IntPtr hDrop, uint iFile, [Out] StringBuilder lpszFile, uint cch);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern IntPtr GlobalAlloc(uint uFlags, UIntPtr dwBytes);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern IntPtr GlobalFree(IntPtr hMem);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern UIntPtr GlobalSize(IntPtr hMem);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern IntPtr GlobalLock(IntPtr hMem);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool GlobalUnlock(IntPtr hMem);

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool MoveFileEx(string lpExistingFileName, string lpNewFileName, uint dwFlags);

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern uint GetShortPathName(string lpszLongPath, StringBuilder lpszShortPath, uint cchBuffer);

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern uint GetFileAttributes(string lpFileName);

    const uint FILE_ATTRIBUTE_DIRECTORY = 0x00000010;
    const uint FILE_ATTRIBUTE_REPARSE_POINT = 0x00000400;
    const int FindExInfoBasic = 1;
    const int FindExSearchNameMatch = 0;
    const uint FIND_FIRST_EX_LARGE_FETCH = 0x00000002;
    static readonly IntPtr INVALID_HANDLE_VALUE = new IntPtr(-1);

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct WIN32_FIND_DATAW {
        public uint dwFileAttributes;
        public System.Runtime.InteropServices.ComTypes.FILETIME ftCreationTime;
        public System.Runtime.InteropServices.ComTypes.FILETIME ftLastAccessTime;
        public System.Runtime.InteropServices.ComTypes.FILETIME ftLastWriteTime;
        public uint nFileSizeHigh;
        public uint nFileSizeLow;
        public uint dwReserved0;
        public uint dwReserved1;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)]
        public string cFileName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 14)]
        public string cAlternateFileName;
    }

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern IntPtr FindFirstFileExW(
        string lpFileName,
        int fInfoLevelId,
        out WIN32_FIND_DATAW lpFindFileData,
        int fSearchOp,
        IntPtr lpSearchFilter,
        uint dwAdditionalFlags);

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool FindNextFileW(IntPtr hFindFile, out WIN32_FIND_DATAW lpFindFileData);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool FindClose(IntPtr hFindFile);

    const uint INVALID_FILE_ATTRIBUTES = 0xFFFFFFFF;

    const uint MOVEFILE_REPLACE_EXISTING = 0x00000001;
    const uint MOVEFILE_COPY_ALLOWED = 0x00000002;
    const uint MOVEFILE_WRITE_THROUGH = 0x00000008;

    const uint CF_TEXT = 1;
    const uint CF_UNICODETEXT = 13;
    const uint CF_HDROP = 15;
    const uint GMEM_MOVEABLE = 0x0002;
    const uint GMEM_ZEROINIT = 0x0040;
    const uint GHND = GMEM_MOVEABLE | GMEM_ZEROINIT;

    static void Log(string msg) {
        if (Environment.GetEnvironmentVariable("YAZI_CLIP_LOG") != "1") return;
        try {
            string tmp = Path.Combine(Path.GetTempPath(), "yazi_clip_exe.log");
            File.AppendAllText(tmp, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss.fff") + " " + msg + "\r\n");
        } catch { }
    }

    [STAThread]
    static int Main(string[] args) {
        try {
            Console.OutputEncoding = Encoding.UTF8;
            Console.InputEncoding = Encoding.UTF8;
        } catch { }

        if (args.Length < 1) {
            Log("Main error: args length < 1");
            return 1;
        }
        string mode = args[0].ToLowerInvariant();
        Log("Main mode: " + mode + " args: " + string.Join(" ", args));

        try {
            int result = 1;
            switch (mode) {
                case "copy-file":
                case "cut-file":
                    result = HandleCopyOrCut(mode == "cut-file", args.Length >= 2 ? args[1] : null);
                    break;

                case "paste":
                    result = HandlePaste();
                    break;

                case "get-path":
                    result = HandleGetPath();
                    break;

                case "clear":
                    result = HandleClear();
                    break;

                case "delete-file":
                    result = HandleDeleteFile(args.Length >= 2 ? args[1] : null);
                    break;

                case "move-file":
                    result = HandleMoveFile(args.Length >= 2 ? args[1] : null, args.Length >= 3 ? args[2] : null);
                    break;

                case "create-lnk":
                    result = HandleCreateLnk(args.Length >= 2 ? args[1] : null, args.Length >= 3 ? args[2] : null);
                    break;

                case "create-junction":
                    result = HandleCreateJunction(args.Length >= 2 ? args[1] : null, args.Length >= 3 ? args[2] : null);
                    break;

                case "resolve-lnk":
                    result = HandleResolveLnk(args.Length >= 2 ? args[1] : null);
                    break;

                case "short-path":
                    result = HandleShortPath(args.Length >= 2 ? args[1] : null);
                    break;

                case "open-file":
                    result = HandleOpenFile(args);
                    break;

                case "dir-stats":
                    result = HandleDirStats(args.Length >= 2 ? args[1] : null);
                    break;

                case "smart-search":
                    result = HandleSmartSearch(args);
                    break;

                case "search-preview":
                    result = HandleSearchPreview(args);
                    break;

                case "palette-list":
                    result = HandlePaletteList(args);
                    break;

                case "palette-preview":
                    result = HandlePalettePreview(args);
                    break;

                default:
                    result = 1;
                    break;
            }
            Log("Main result: " + result);
            return result;
        } catch (Exception ex) {
            Log("Main exception: " + ex.ToString());
            Console.Error.WriteLine("Main error: " + ex.ToString());
            return 1;
        }
    }

    static string CleanPath(string raw) {
        if (string.IsNullOrWhiteSpace(raw)) return string.Empty;
        string p = raw.Trim('\r', '\n', '\0', ' ', '\t', '\uFEFF', '\uFFFD');

        // Repeatedly unwrap quotes: "", '', ``, \"\", \'\'
        bool unwrapped = true;
        while (unwrapped && p.Length >= 2) {
            unwrapped = false;
            p = p.Trim(' ', '\t');
            if (p.StartsWith("\\\"") && p.EndsWith("\\\"") && p.Length >= 4) {
                p = p.Substring(2, p.Length - 4).Trim();
                unwrapped = true;
            } else if (p.StartsWith("\\'") && p.EndsWith("\\'") && p.Length >= 4) {
                p = p.Substring(2, p.Length - 4).Trim();
                unwrapped = true;
            } else if ((p.StartsWith("\"") && p.EndsWith("\"")) || (p.StartsWith("'") && p.EndsWith("'")) || (p.StartsWith("`") && p.EndsWith("`"))) {
                p = p.Substring(1, p.Length - 2).Trim();
                unwrapped = true;
            }
        }

        if (p.StartsWith("<") && p.EndsWith(">") && p.Length > 2) {
            p = p.Substring(1, p.Length - 2).Trim();
        }

        // Markdown link strictly formatted as [title](url)
        if (p.StartsWith("[")) {
            int closeBracket = p.IndexOf("](");
            if (closeBracket > 0 && p.EndsWith(")")) {
                string inner = p.Substring(closeBracket + 2, p.Length - closeBracket - 3).Trim();
                if (!string.IsNullOrEmpty(inner)) {
                    p = inner.Trim('"', '\'', '`', ' ');
                }
            }
        }

        p = p.Trim('"', '\'', '`', ' ');

        bool isUri = false;
        if (p.StartsWith("file:///", StringComparison.OrdinalIgnoreCase)) {
            p = p.Substring(8);
            isUri = true;
        } else if (p.StartsWith("file://", StringComparison.OrdinalIgnoreCase)) {
            p = p.Substring(7);
            isUri = true;
        } else if (p.StartsWith("file:", StringComparison.OrdinalIgnoreCase)) {
            p = p.Substring(5);
            isUri = true;
        }

        if (isUri) {
            try {
                p = Uri.UnescapeDataString(p);
            } catch { }
        }

        p = p.Replace('/', '\\');

        while (p.Length >= 3 && p[0] == '\\' && p[2] == ':') {
            p = p.Substring(1);
        }

        if (p.StartsWith("~\\") || p == "~" || p.StartsWith("~/")) {
            string home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
            if (string.IsNullOrEmpty(home)) {
                home = Environment.GetEnvironmentVariable("USERPROFILE") ?? "";
            }
            if (p == "~" || p == "~/") {
                p = home;
            } else {
                p = Path.Combine(home, p.Substring(2));
            }
        }

        try {
            p = Environment.ExpandEnvironmentVariables(p);
        } catch { }

        if (p.Length > 3 && p.EndsWith("\\")) {
            p = p.TrimEnd('\\');
        }

        try {
            if (Path.IsPathRooted(p)) {
                return Path.GetFullPath(p);
            }
        } catch { }

        return p;
    }

    static string ExtractPathFromText(string rawText) {
        if (string.IsNullOrWhiteSpace(rawText)) return null;

        string[] lines = rawText.Split(new char[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries);
        List<string> candidates = new List<string>();

        foreach (string line in lines) {
            string cleaned = CleanPath(line);
            if (!string.IsNullOrEmpty(cleaned)) {
                if (File.Exists(cleaned) || Directory.Exists(cleaned)) {
                    return cleaned;
                }
                candidates.Add(cleaned);
            }
        }

        foreach (string c in candidates) {
            if (c.Length >= 2 && ((char.IsLetter(c[0]) && c[1] == ':') || c.StartsWith("\\\\"))) {
                return c;
            }
        }

        return candidates.Count > 0 ? candidates[0] : null;
    }

    static int HandleGetPath() {
        string foundPath = null;

        for (int retry = 0; retry < 10; retry++) {
            if (OpenClipboard(IntPtr.Zero)) {
                try {
                    if (IsClipboardFormatAvailable(CF_HDROP)) {
                        IntPtr hDrop = GetClipboardData(CF_HDROP);
                        if (hDrop != IntPtr.Zero) {
                            uint fileCount = DragQueryFile(hDrop, 0xFFFFFFFF, null, 0);
                            for (uint i = 0; i < fileCount; i++) {
                                uint len = DragQueryFile(hDrop, i, null, 0);
                                if (len > 0) {
                                    StringBuilder sb = new StringBuilder((int)len + 1);
                                    DragQueryFile(hDrop, i, sb, len + 1);
                                    string raw = sb.ToString();
                                    string cleaned = CleanPath(raw);
                                    if (!string.IsNullOrEmpty(cleaned)) {
                                        foundPath = cleaned;
                                        break;
                                    }
                                }
                            }
                        }
                    }

                    if (string.IsNullOrEmpty(foundPath) && IsClipboardFormatAvailable(CF_UNICODETEXT)) {
                        IntPtr hText = GetClipboardData(CF_UNICODETEXT);
                        if (hText != IntPtr.Zero) {
                            IntPtr ptr = GlobalLock(hText);
                            if (ptr != IntPtr.Zero) {
                                try {
                                    string rawText = Marshal.PtrToStringUni(ptr);
                                    if (!string.IsNullOrEmpty(rawText)) {
                                        foundPath = ExtractPathFromText(rawText);
                                    }
                                } finally {
                                    GlobalUnlock(hText);
                                }
                            }
                        }
                    }

                    break;
                } finally {
                    CloseClipboard();
                }
            }
            Thread.Sleep(20);
        }

        if (!string.IsNullOrEmpty(foundPath)) {
            Console.WriteLine(foundPath);
            return 0;
        }

        return 1;
    }

    static int HandleCopyOrCut(bool isCut, string fileListPath) {
        Log("HandleCopyOrCut fileListPath: " + fileListPath);
        if (string.IsNullOrEmpty(fileListPath) || !File.Exists(fileListPath)) {
            Log("File list path invalid: " + fileListPath);
            Console.Error.WriteLine("File list path invalid: " + fileListPath);
            return 1;
        }

        List<string> validPaths = new List<string>();
        string[] lines = File.ReadAllLines(fileListPath, new UTF8Encoding(false));

        foreach (string line in lines) {
            string cleaned = CleanPath(line);
            if (cleaned.Length > 0 && (File.Exists(cleaned) || Directory.Exists(cleaned))) {
                validPaths.Add(cleaned);
            } else {
                Log("Invalid/Non-existent path: " + line + " -> " + cleaned);
            }
        }

        Log("Valid paths count: " + validPaths.Count + (validPaths.Count > 0 ? " first: " + validPaths[0] : ""));

        if (validPaths.Count == 0) {
            Log("No valid existing paths in file list");
            Console.Error.WriteLine("No valid existing paths in file list");
            return 1;
        }

        IntPtr ownerHwnd = CreateClipboardOwnerWindow();
        try {
            for (int retry = 0; retry < 15; retry++) {
                if (OpenClipboard(ownerHwnd)) {
                    Log("OpenClipboard succeeded on retry " + retry + " hwnd=" + ownerHwnd);
                    try {
                        EmptyClipboard();

                        // Build HDROP structure
                        int dropFilesSize = 20; // DROPFILES struct: 4+4+4+4+4 = 20
                        StringBuilder sb = new StringBuilder();
                        foreach (string f in validPaths) {
                            sb.Append(f).Append('\0');
                        }
                        sb.Append('\0');

                        byte[] pathBytes = Encoding.Unicode.GetBytes(sb.ToString());
                        int totalSize = dropFilesSize + pathBytes.Length;

                        IntPtr hGlobal = GlobalAlloc(GHND, (UIntPtr)totalSize);
                        if (hGlobal != IntPtr.Zero) {
                            IntPtr target = GlobalLock(hGlobal);
                            if (target != IntPtr.Zero) {
                                Marshal.WriteInt32(target, 0, dropFilesSize); // pFiles = 20
                                Marshal.WriteInt32(target, 16, 1);           // fWide = true (offset 16)
                                Marshal.Copy(pathBytes, 0, target + dropFilesSize, pathBytes.Length);
                                GlobalUnlock(hGlobal);

                                IntPtr res = SetClipboardData(CF_HDROP, hGlobal);
                                if (res == IntPtr.Zero) {
                                    int errCode = Marshal.GetLastWin32Error();
                                    Log("SetClipboardData(CF_HDROP) failed Win32=" + errCode);
                                    Console.Error.WriteLine("SetClipboardData(CF_HDROP) failed Win32=" + errCode);
                                    GlobalFree(hGlobal);
                                    return 1;
                                }
                            } else {
                                GlobalFree(hGlobal);
                                return 1;
                            }
                        }

                        // Set Preferred DropEffect: 1 = Copy, 2 = Move (Cut)
                        uint formatDropEffect = RegisterClipboardFormat("Preferred DropEffect");
                        if (formatDropEffect != 0) {
                            IntPtr hEffect = GlobalAlloc(GHND, (UIntPtr)4);
                            if (hEffect != IntPtr.Zero) {
                                IntPtr targetEffect = GlobalLock(hEffect);
                                if (targetEffect != IntPtr.Zero) {
                                    Marshal.WriteInt32(targetEffect, 0, isCut ? 2 : 1);
                                    GlobalUnlock(hEffect);
                                    IntPtr res = SetClipboardData(formatDropEffect, hEffect);
                                    if (res == IntPtr.Zero) {
                                        GlobalFree(hEffect);
                                    }
                                } else {
                                    GlobalFree(hEffect);
                                }
                            }
                        }

                        // Set FileNameW
                        uint formatFileNameW = RegisterClipboardFormat("FileNameW");
                        if (formatFileNameW != 0 && validPaths.Count > 0) {
                            byte[] fnBytes = Encoding.Unicode.GetBytes(validPaths[0] + "\0");
                            IntPtr hFn = GlobalAlloc(GHND, (UIntPtr)fnBytes.Length);
                            if (hFn != IntPtr.Zero) {
                                IntPtr targetFn = GlobalLock(hFn);
                                if (targetFn != IntPtr.Zero) {
                                    Marshal.Copy(fnBytes, 0, targetFn, fnBytes.Length);
                                    GlobalUnlock(hFn);
                                    IntPtr res = SetClipboardData(formatFileNameW, hFn);
                                    if (res == IntPtr.Zero) {
                                        GlobalFree(hFn);
                                    }
                                } else {
                                    GlobalFree(hFn);
                                }
                            }
                        }

                        return 0;
                    } finally {
                        CloseClipboard();
                    }
                }
                Thread.Sleep(25);
            }
        } finally {
            if (ownerHwnd != IntPtr.Zero) {
                DestroyWindow(ownerHwnd);
            }
        }

        Console.Error.WriteLine("OpenClipboard failed after retries");
        return 1;
    }

    static int HandlePaste() {
        List<string> outputLines = new List<string>();

        for (int retry = 0; retry < 10; retry++) {
            if (OpenClipboard(IntPtr.Zero)) {
                try {
                    if (!IsClipboardFormatAvailable(CF_HDROP)) {
                        return 0;
                    }

                    string effectMode = "COPY";
                    uint formatDropEffect = RegisterClipboardFormat("Preferred DropEffect");
                    if (formatDropEffect != 0 && IsClipboardFormatAvailable(formatDropEffect)) {
                        IntPtr hEffect = GetClipboardData(formatDropEffect);
                        if (hEffect != IntPtr.Zero) {
                            UIntPtr size = GlobalSize(hEffect);
                            if ((ulong)size >= 4) {
                                IntPtr ptr = GlobalLock(hEffect);
                                if (ptr != IntPtr.Zero) {
                                    int val = Marshal.ReadInt32(ptr);
                                    if ((val & 2) == 2 || val == 2) {
                                        effectMode = "MOVE";
                                    }
                                    GlobalUnlock(hEffect);
                                }
                            }
                        }
                    }

                    outputLines.Add("MODE:" + effectMode);

                    IntPtr hDrop = GetClipboardData(CF_HDROP);
                    if (hDrop != IntPtr.Zero) {
                        uint fileCount = DragQueryFile(hDrop, 0xFFFFFFFF, null, 0);
                        for (uint i = 0; i < fileCount; i++) {
                            uint len = DragQueryFile(hDrop, i, null, 0);
                            if (len > 0) {
                                StringBuilder sb = new StringBuilder((int)len + 1);
                                DragQueryFile(hDrop, i, sb, len + 1);
                                outputLines.Add(sb.ToString());
                            }
                        }
                    }

                    break; // Succeeded reading clipboard
                } finally {
                    CloseClipboard();
                }
            }
            Thread.Sleep(20);
        }

        // Print output AFTER CloseClipboard to prevent locking system clipboard
        foreach (string line in outputLines) {
            Console.WriteLine(line);
        }

        return outputLines.Count > 0 ? 0 : 1;
    }

    static int HandleClear() {
        IntPtr ownerHwnd = CreateClipboardOwnerWindow();
        try {
            for (int retry = 0; retry < 15; retry++) {
                if (OpenClipboard(ownerHwnd)) {
                    try {
                        EmptyClipboard();
                        return 0;
                    } finally {
                        CloseClipboard();
                    }
                }
                Thread.Sleep(25);
            }
        } finally {
            if (ownerHwnd != IntPtr.Zero) {
                DestroyWindow(ownerHwnd);
            }
        }
        return 1;
    }

    static int HandleDeleteFile(string targetPath) {
        if (string.IsNullOrEmpty(targetPath)) return 1;
        string target = CleanPath(targetPath);

        if (!File.Exists(target) && !Directory.Exists(target)) {
            return 1;
        }

        try {
            if (File.Exists(target)) {
                FileSystem.DeleteFile(target, UIOption.OnlyErrorDialogs, RecycleOption.SendToRecycleBin);
                return 0;
            } else if (Directory.Exists(target)) {
                FileSystem.DeleteDirectory(target, UIOption.OnlyErrorDialogs, RecycleOption.SendToRecycleBin);
                return 0;
            }
        } catch (Exception ex) {
            Log("DeleteFile RecycleBin error: " + ex.ToString());
            // Safe behavior: Return error 1 without permanent delete fallback
            return 1;
        }

        return 1;
    }

    static bool MoveFileExWithRetry(string src, string dest, uint flags, out int lastError) {
        int[] delays = new int[] { 80, 150, 250 };
        lastError = 0;
        for (int attempt = 0; attempt <= delays.Length; attempt++) {
            if (MoveFileEx(src, dest, flags)) {
                return true;
            }
            lastError = Marshal.GetLastWin32Error();
            if (lastError != 5 && lastError != 32 && lastError != 33) {
                return false;
            }
            if (attempt < delays.Length) {
                Thread.Sleep(delays[attempt]);
            }
        }
        return false;
    }

    static bool IsSameVolumeRoot(string src, string dest) {
        try {
            string r1 = Path.GetPathRoot(src) ?? "";
            string r2 = Path.GetPathRoot(dest) ?? "";
            return !string.IsNullOrEmpty(r1) && string.Equals(r1.TrimEnd('\\'), r2.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase);
        } catch {
            return false;
        }
    }

    static int HandleMoveFile(string srcRaw, string destRaw) {
        if (string.IsNullOrEmpty(srcRaw) || string.IsNullOrEmpty(destRaw)) return 1;
        string src = CleanPath(srcRaw);
        string dest = CleanPath(destRaw);

        if (!File.Exists(src) && !Directory.Exists(src)) {
            Log("MoveFile source does not exist: " + src);
            Console.Error.WriteLine("Origen no encontrado: " + src);
            return 1;
        }

        try {
            string destDir = Path.GetDirectoryName(dest);
            if (!string.IsNullOrEmpty(destDir) && !Directory.Exists(destDir)) {
                Directory.CreateDirectory(destDir);
            }

            bool sameVolume = IsSameVolumeRoot(src, dest);
            int lastErr = 0;

            if (File.Exists(src)) {
                uint flags = MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH | (sameVolume ? 0u : MOVEFILE_COPY_ALLOWED);
                if (MoveFileExWithRetry(src, dest, flags, out lastErr)) {
                    Log("MoveFileEx succeeded: " + src + " -> " + dest);
                    return 0;
                }
                if (!sameVolume) {
                    FileSystem.MoveFile(src, dest, true);
                    Log("FileSystem.MoveFile succeeded: " + src + " -> " + dest);
                    return 0;
                }
                Console.Error.WriteLine(string.Format("Archivo en uso o bloqueado (Win32={0})", lastErr));
                return 1;
            } else if (Directory.Exists(src)) {
                if (MoveFileExWithRetry(src, dest, MOVEFILE_WRITE_THROUGH, out lastErr)) {
                    Log("MoveFileEx dir succeeded: " + src + " -> " + dest);
                    return 0;
                }
                Console.Error.WriteLine(string.Format("Carpeta bloqueada o no movible atomicamente (Win32={0})", lastErr));
                return 1;
            }
        } catch (Exception ex) {
            Log("HandleMoveFile error: " + ex.ToString());
            Console.Error.WriteLine(ex.Message);
            return 1;
        }
        return 1;
    }

    static int HandleCreateLnk(string sourcePathOrList, string destDir) {
        if (string.IsNullOrEmpty(sourcePathOrList)) return 1;

        List<string> sources = new List<string>();
        // Only read lines if file name matches temporary list pattern
        if (File.Exists(sourcePathOrList) && (sourcePathOrList.Contains("clipboard_yazi_") || sourcePathOrList.Contains("yazi_clip_list_") || sourcePathOrList.Contains("lnk_yazi_"))) {
            string[] lines = File.ReadAllLines(sourcePathOrList, new UTF8Encoding(false));
            foreach (string l in lines) {
                string c = CleanPath(l);
                if (!string.IsNullOrEmpty(c) && (File.Exists(c) || Directory.Exists(c))) {
                    sources.Add(c);
                }
            }
        } else {
            string c = CleanPath(sourcePathOrList);
            if (!string.IsNullOrEmpty(c) && (File.Exists(c) || Directory.Exists(c))) {
                sources.Add(c);
            }
        }

        if (sources.Count == 0) return 1;

        string targetFolder = string.IsNullOrEmpty(destDir) ? Environment.CurrentDirectory : CleanPath(destDir);
        if (!Directory.Exists(targetFolder)) return 1;

        Type shellType = Type.GetTypeFromCLSID(new Guid("72C24DD5-D70A-438B-8A42-98424B88AFB8"));
        if (shellType == null) return 1;

        object shell = null;
        try {
            shell = Activator.CreateInstance(shellType);
            foreach (string src in sources) {
                string name = Path.GetFileName(src);
                if (string.IsNullOrEmpty(name)) name = Path.GetFileName(src.TrimEnd('\\', '/'));
                string lnkPath = Path.Combine(targetFolder, name + ".lnk");

                object shortcut = null;
                try {
                    shortcut = shellType.InvokeMember("CreateShortcut", System.Reflection.BindingFlags.InvokeMethod, null, shell, new object[] { lnkPath });
                    Type shortcutType = shortcut.GetType();

                    shortcutType.InvokeMember("TargetPath", System.Reflection.BindingFlags.SetProperty, null, shortcut, new object[] { src });
                    string workDir = Directory.Exists(src) ? src : Path.GetDirectoryName(src);
                    shortcutType.InvokeMember("WorkingDirectory", System.Reflection.BindingFlags.SetProperty, null, shortcut, new object[] { workDir });
                    if (Directory.Exists(src)) {
                        shortcutType.InvokeMember("IconLocation", System.Reflection.BindingFlags.SetProperty, null, shortcut, new object[] { "shell32.dll, 3" });
                    }
                    shortcutType.InvokeMember("Save", System.Reflection.BindingFlags.InvokeMethod, null, shortcut, null);
                } finally {
                    if (shortcut != null && Marshal.IsComObject(shortcut)) {
                        Marshal.ReleaseComObject(shortcut);
                    }
                }
            }
            return 0;
        } catch (Exception ex) {
            Log("CreateLnk Exception: " + ex.ToString());
            return 1;
        } finally {
            if (shell != null && Marshal.IsComObject(shell)) {
                Marshal.ReleaseComObject(shell);
            }
        }
    }

    static int HandleResolveLnk(string lnkPath) {
        if (string.IsNullOrEmpty(lnkPath)) return 1;
        string cleanLnk = CleanPath(lnkPath);
        if (!File.Exists(cleanLnk)) return 1;

        Type shellType = Type.GetTypeFromCLSID(new Guid("72C24DD5-D70A-438B-8A42-98424B88AFB8"));
        if (shellType == null) return 1;

        object shell = null;
        object shortcut = null;
        try {
            shell = Activator.CreateInstance(shellType);
            shortcut = shellType.InvokeMember("CreateShortcut", System.Reflection.BindingFlags.InvokeMethod, null, shell, new object[] { cleanLnk });
            Type shortcutType = shortcut.GetType();

            string target = (string)shortcutType.InvokeMember("TargetPath", System.Reflection.BindingFlags.GetProperty, null, shortcut, null);
            if (!string.IsNullOrEmpty(target)) {
                Console.WriteLine(target);
                return 0;
            }
            return 1;
        } catch (Exception ex) {
            Log("ResolveLnk Exception: " + ex.ToString());
            return 1;
        } finally {
            if (shortcut != null && Marshal.IsComObject(shortcut)) {
                Marshal.ReleaseComObject(shortcut);
            }
            if (shell != null && Marshal.IsComObject(shell)) {
                Marshal.ReleaseComObject(shell);
            }
        }
    }

    static int HandleCreateJunction(string sourcePathOrList, string destDir) {
        if (string.IsNullOrEmpty(sourcePathOrList)) return 1;

        List<string> sources = new List<string>();
        if (File.Exists(sourcePathOrList) && (sourcePathOrList.Contains("clipboard_yazi_") || sourcePathOrList.Contains("yazi_clip_list_") || sourcePathOrList.Contains("lnk_yazi_") || sourcePathOrList.Contains("junction_yazi_"))) {
            string[] lines = File.ReadAllLines(sourcePathOrList, new UTF8Encoding(false));
            foreach (string l in lines) {
                string c = CleanPath(l);
                if (!string.IsNullOrEmpty(c) && Directory.Exists(c)) {
                    sources.Add(c);
                }
            }
        } else {
            string c = CleanPath(sourcePathOrList);
            if (!string.IsNullOrEmpty(c) && Directory.Exists(c)) {
                sources.Add(c);
            }
        }

        if (sources.Count == 0) {
            Log("HandleCreateJunction: No valid directories found");
            Console.Error.WriteLine("No valid directories found to create junction");
            return 1;
        }

        string targetFolder = string.IsNullOrEmpty(destDir) ? Environment.CurrentDirectory : CleanPath(destDir);
        if (!Directory.Exists(targetFolder)) return 1;

        int successCount = 0;
        foreach (string src in sources) {
            string name = Path.GetFileName(src);
            if (string.IsNullOrEmpty(name)) name = Path.GetFileName(src.TrimEnd('\\', '/'));
            if (string.IsNullOrEmpty(name)) continue;

            string junctionPath = Path.Combine(targetFolder, name);
            if (Directory.Exists(junctionPath) || File.Exists(junctionPath)) {
                Log("Junction destination already exists: " + junctionPath);
                continue;
            }

            try {
                ProcessStartInfo psi = new ProcessStartInfo {
                    FileName = "cmd.exe",
                    Arguments = string.Format("/c mklink /J \"{0}\" \"{1}\"", junctionPath, src),
                    CreateNoWindow = true,
                    UseShellExecute = false,
                    RedirectStandardOutput = true,
                    RedirectStandardError = true
                };
                using (Process proc = Process.Start(psi)) {
                    proc.WaitForExit();
                    if (proc.ExitCode == 0) {
                        successCount++;
                        Log("Created junction: " + junctionPath + " -> " + src);
                    } else {
                        string err = proc.StandardError.ReadToEnd();
                        Log("mklink /J error: " + err);
                    }
                }
            } catch (Exception ex) {
                Log("CreateJunction Exception: " + ex.ToString());
            }
        }

        return successCount > 0 ? 0 : 1;
    }

    static string CleanLongPath(string raw) {
        if (string.IsNullOrWhiteSpace(raw)) return string.Empty;
        string p = raw.Trim('\r', '\n', '\0', ' ', '\t', '\uFEFF', '\uFFFD', '"', '\'');
        if (p.StartsWith("file:///", StringComparison.OrdinalIgnoreCase)) {
            p = p.Substring(8);
            try { p = Uri.UnescapeDataString(p); } catch { }
        } else if (p.StartsWith("file://", StringComparison.OrdinalIgnoreCase)) {
            p = p.Substring(7);
            try { p = Uri.UnescapeDataString(p); } catch { }
        }
        p = p.Replace('/', '\\');
        while (p.Length >= 3 && p[0] == '\\' && p[2] == ':') {
            p = p.Substring(1);
        }
        if (p.StartsWith(@"\\?\UNC\", StringComparison.OrdinalIgnoreCase)) {
            p = @"\\" + p.Substring(8);
        } else if (p.StartsWith(@"\\?\")) {
            p = p.Substring(4);
        }
        if (p.Length > 3 && p.EndsWith("\\")) {
            p = p.TrimEnd('\\');
        }
        return p;
    }

    static string ToExtendedPath(string p) {
        if (string.IsNullOrEmpty(p)) return p;
        if (p.StartsWith(@"\\?\")) return p;
        if (p.StartsWith(@"\\")) return @"\\?\UNC\" + p.Substring(2);
        if (p.Length >= 2 && p[1] == ':') return @"\\?\" + p;
        return p;
    }

    static string StripExtendedPrefix(string p) {
        if (string.IsNullOrEmpty(p)) return p;
        if (p.StartsWith(@"\\?\UNC\", StringComparison.OrdinalIgnoreCase)) {
            return @"\\" + p.Substring(8);
        }
        if (p.StartsWith(@"\\?\")) {
            return p.Substring(4);
        }
        return p;
    }

    static bool PathExistsWin32(string p) {
        if (string.IsNullOrEmpty(p)) return false;
        if (GetFileAttributes(ToExtendedPath(p)) != INVALID_FILE_ATTRIBUTES) return true;
        return GetFileAttributes(p) != INVALID_FILE_ATTRIBUTES;
    }

    static string ResolveShortPath(string raw) {
        string clean = CleanLongPath(raw);
        if (string.IsNullOrEmpty(clean)) return clean;

        string ext = ToExtendedPath(clean);
        StringBuilder sb = new StringBuilder(1024);
        uint len = GetShortPathName(ext, sb, (uint)sb.Capacity);
        if (len > sb.Capacity) {
            sb = new StringBuilder((int)len + 1);
            len = GetShortPathName(ext, sb, (uint)sb.Capacity);
        }
        if (len > 0) {
            return StripExtendedPrefix(sb.ToString());
        }

        if (ext != clean) {
            sb = new StringBuilder(1024);
            len = GetShortPathName(clean, sb, (uint)sb.Capacity);
            if (len > 0) {
                return StripExtendedPrefix(sb.ToString());
            }
        }

        return clean;
    }

    static int HandleShortPath(string rawPath) {
        string resolved = ResolveShortPath(rawPath);
        if (string.IsNullOrEmpty(resolved)) return 1;
        Console.WriteLine(resolved);
        return 0;
    }

    static string QuoteArg(string arg) {
        if (string.IsNullOrEmpty(arg)) return "\"\"";
        return "\"" + arg.Replace("\"", "\\\"") + "\"";
    }

    static int HandleOpenFile(string[] args) {
        string appPath = null;
        List<string> appArgs = new List<string>();
        List<string> files = new List<string>();
        bool endOfFlags = false;

        for (int i = 1; i < args.Length; i++) {
            string a = args[i];
            if (!endOfFlags && a == "--") {
                endOfFlags = true;
            } else if (!endOfFlags && a == "--app" && i + 1 < args.Length) {
                appPath = CleanLongPath(args[++i]);
            } else if (!endOfFlags && a == "--app-arg" && i + 1 < args.Length) {
                appArgs.Add(args[++i]);
            } else if (!string.IsNullOrWhiteSpace(a)) {
                files.Add(a);
            }
        }

        if (files.Count == 0) {
            Log("HandleOpenFile: no files specified");
            return 1;
        }

        List<string> resolvedFiles = new List<string>();
        foreach (string f in files) {
            string r = ResolveShortPath(f);
            if (!string.IsNullOrEmpty(r)) {
                resolvedFiles.Add(r);
            }
        }

        if (resolvedFiles.Count == 0) return 1;

        try {
            if (string.IsNullOrEmpty(appPath)) {
                foreach (string rf in resolvedFiles) {
                    if (!PathExistsWin32(rf)) {
                        Log("HandleOpenFile warning: path not found: " + rf);
                    }
                    ProcessStartInfo psi = new ProcessStartInfo {
                        FileName = rf,
                        UseShellExecute = true
                    };
                    Process.Start(psi);
                }
                return 0;
            }

            string exeName = Path.GetFileName(appPath).ToLowerInvariant();
            bool singleFilePerProcess = (exeName == "wscript.exe" || exeName == "cscript.exe");
            bool useShellExec = !appPath.Contains("\\") && !appPath.Contains(":");

            if (singleFilePerProcess) {
                foreach (string rf in resolvedFiles) {
                    List<string> cmdArgs = new List<string>();
                    foreach (string aa in appArgs) cmdArgs.Add(QuoteArg(aa));
                    cmdArgs.Add(QuoteArg(rf));
                    ProcessStartInfo psi = new ProcessStartInfo {
                        FileName = appPath,
                        Arguments = string.Join(" ", cmdArgs.ToArray()),
                        UseShellExecute = useShellExec
                    };
                    Process.Start(psi);
                }
            } else {
                List<string> cmdArgs = new List<string>();
                foreach (string aa in appArgs) cmdArgs.Add(QuoteArg(aa));
                foreach (string rf in resolvedFiles) cmdArgs.Add(QuoteArg(rf));
                ProcessStartInfo psi = new ProcessStartInfo {
                    FileName = appPath,
                    Arguments = string.Join(" ", cmdArgs.ToArray()),
                    UseShellExecute = useShellExec
                };
                Process.Start(psi);
            }
            return 0;
        } catch (Exception ex) {
            Log("HandleOpenFile Exception: " + ex.ToString());
            Console.Error.WriteLine("HandleOpenFile error: " + ex.Message);
            return 1;
        }
    }

    // =========================================================================
    // DIR-STATS NATIVO WIN32 (FindFirstFileExW, rutas largas \\?\, sin robocopy)
    // =========================================================================
    static string CombineSearchMask(string dirPath) {
        string ext = ToExtendedPath(dirPath);
        if (ext.EndsWith("\\")) return ext + "*";
        return ext + "\\*";
    }

    static string CombineChildPath(string dirPath, string name) {
        if (dirPath.EndsWith("\\")) return dirPath + name;
        return dirPath + "\\" + name;
    }

    static int HandleDirStats(string rawPath) {
        string root = CleanLongPath(rawPath);
        if (string.IsNullOrEmpty(root)) return 1;

        long subDirs = 0;
        long totalFiles = 0;
        long totalBytes = 0;

        Stack<string> stack = new Stack<string>();
        stack.Push(root);

        while (stack.Count > 0) {
            string current = stack.Pop();
            string mask = CombineSearchMask(current);
            WIN32_FIND_DATAW fd;
            IntPtr hFind = FindFirstFileExW(
                mask,
                FindExInfoBasic,
                out fd,
                FindExSearchNameMatch,
                IntPtr.Zero,
                FIND_FIRST_EX_LARGE_FETCH);

            if (hFind == INVALID_HANDLE_VALUE) {
                continue;
            }

            try {
                do {
                    string name = fd.cFileName;
                    if (name == "." || name == "..") continue;

                    bool isDir = (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0;
                    if (isDir) {
                        subDirs++;
                        bool isReparse = (fd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0;
                        if (!isReparse) {
                            stack.Push(CombineChildPath(current, name));
                        }
                    } else {
                        totalFiles++;
                        long sz = (((long)fd.nFileSizeHigh) << 32) | (uint)fd.nFileSizeLow;
                        if (sz > 0) totalBytes += sz;
                    }
                } while (FindNextFileW(hFind, out fd));
            } finally {
                FindClose(hFind);
            }
        }

        Console.WriteLine(subDirs + "|" + totalFiles + "|" + totalBytes);
        return 0;
    }

    // =========================================================================
    // SMART-SEARCH PROGRESIVO POR NIVELES (BFS: nivel 1 -> nivel 2 -> resto)
    // Bloqueo estricto en unidades cloud/streaming (G:, H:, \\)
    // =========================================================================
    static readonly HashSet<string> SEARCH_IGNORED_DIRS = new HashSet<string>(StringComparer.OrdinalIgnoreCase) {
        ".git", "node_modules", ".venv", "venv", "__pycache__",
        ".backups", "$RECYCLE.BIN", "System Volume Information", ".mypy_cache", ".pytest_cache"
    };

    static bool IsCloudOrNetworkPath(string p) {
        if (string.IsNullOrEmpty(p)) return false;
        string s = StripExtendedPrefix(p).Trim();
        if (s.StartsWith("\\\\")) return true;
        if (s.Length >= 2 && s[1] == ':') {
            char drv = char.ToUpperInvariant(s[0]);
            if (drv == 'G' || drv == 'H') return true;
        }
        return false;
    }

    static List<string> ListDirectSubdirs(string baseDir, string relPrefix) {
        List<string> result = new List<string>();
        string fullDir = string.IsNullOrEmpty(relPrefix) ? baseDir : CombineChildPath(baseDir, relPrefix);
        string mask = CombineSearchMask(fullDir);
        WIN32_FIND_DATAW fd;
        IntPtr hFind = FindFirstFileExW(
            mask,
            FindExInfoBasic,
            out fd,
            FindExSearchNameMatch,
            IntPtr.Zero,
            FIND_FIRST_EX_LARGE_FETCH);

        if (hFind == INVALID_HANDLE_VALUE) return result;
        try {
            do {
                string name = fd.cFileName;
                if (name == "." || name == "..") continue;
                bool isDir = (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0;
                bool isReparse = (fd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0;
                if (!isDir || isReparse) continue;
                if (SEARCH_IGNORED_DIRS.Contains(name)) continue;

                string rel = string.IsNullOrEmpty(relPrefix) ? name : (relPrefix + "\\" + name);
                result.Add(rel);
            } while (FindNextFileW(hFind, out fd));
        } finally {
            FindClose(hFind);
        }
        result.Sort(StringComparer.OrdinalIgnoreCase);
        return result;
    }

    static string ResolveToolExe(string name) {
        string toolsBin = Environment.GetEnvironmentVariable("YAZI_TOOLS_BIN");
        if (!string.IsNullOrEmpty(toolsBin)) {
            string candidate = Path.Combine(toolsBin.TrimEnd('\\', '/'), name + ".exe");
            if (File.Exists(candidate)) return candidate;
        }
        return name;
    }

    static string StripDotSlash(string line) {
        if (string.IsNullOrEmpty(line)) return line;
        int pos = 0;
        while (pos + 1 < line.Length && line[pos] == '\x1b' && line[pos + 1] == '[') {
            int mIdx = line.IndexOf('m', pos + 2);
            if (mIdx < 0) break;
            pos = mIdx + 1;
        }
        if (pos + 1 < line.Length && line[pos] == '.' && (line[pos + 1] == '\\' || line[pos + 1] == '/')) {
            return line.Substring(0, pos) + line.Substring(pos + 2);
        }
        return line;
    }

    static ProcessStartInfo BuildSearchPsi(string exe, string arguments, string cwd) {
        ProcessStartInfo psi = new ProcessStartInfo {
            FileName = exe,
            Arguments = arguments,
            WorkingDirectory = cwd,
            UseShellExecute = false,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            StandardOutputEncoding = Encoding.UTF8,
            StandardErrorEncoding = Encoding.UTF8,
            CreateNoWindow = true
        };

        string toolsBin = Environment.GetEnvironmentVariable("YAZI_TOOLS_BIN");
        if (!string.IsNullOrEmpty(toolsBin)) {
            string curPath = Environment.GetEnvironmentVariable("PATH") ?? "";
            if (curPath.IndexOf(toolsBin, StringComparison.OrdinalIgnoreCase) < 0) {
                psi.EnvironmentVariables["PATH"] = toolsBin + ";" + curPath;
            }
        }
        return psi;
    }

    static List<string> RunFilesWithMatches(string exe, string flags, string term, List<string> targets, string cwd) {
        List<string> matches = new List<string>();
        if (targets == null || targets.Count == 0 || string.IsNullOrEmpty(term)) return matches;

        int idx = 0;
        while (idx < targets.Count) {
            StringBuilder sb = new StringBuilder();
            sb.Append("--files-with-matches --color=never --smart-case --fixed-strings ");
            sb.Append(flags);
            sb.Append(" -- ");
            sb.Append(QuoteArg(term));

            int added = 0;
            while (idx < targets.Count) {
                string quoted = " " + QuoteArg(targets[idx]);
                if (added > 0 && sb.Length + quoted.Length > 12000) break;
                sb.Append(quoted);
                idx++;
                added++;
            }

            using (Process proc = Process.Start(BuildSearchPsi(exe, sb.ToString(), cwd))) {
                if (proc == null) continue;
                proc.ErrorDataReceived += (s, e) => { };
                proc.BeginErrorReadLine();

                string line;
                while ((line = proc.StandardOutput.ReadLine()) != null) {
                    string clean = StripDotSlash(line).Trim();
                    if (!string.IsNullOrEmpty(clean)) matches.Add(clean);
                }
                proc.WaitForExit();
            }
        }
        return matches;
    }

    static List<string> ParseSearchTerms(string query) {
        List<string> terms = new List<string>();
        if (string.IsNullOrWhiteSpace(query)) return terms;
        string trimmed = query.Trim();
        // Comillas explicitas ("..." o '...'): buscar frase exacta literal
        if (trimmed.Length >= 2 && ((trimmed[0] == '"' && trimmed[trimmed.Length - 1] == '"') || (trimmed[0] == '\'' && trimmed[trimmed.Length - 1] == '\''))) {
            string inner = trimmed.Substring(1, trimmed.Length - 2).Trim();
            if (!string.IsNullOrEmpty(inner)) terms.Add(inner);
            return terms;
        }
        string[] parts = trimmed.Split(new[] { ' ', '\t' }, StringSplitOptions.RemoveEmptyEntries);
        foreach (string p in parts) {
            if (!string.IsNullOrWhiteSpace(p)) terms.Add(p);
        }
        return terms;
    }

    static void RunSearchChunk(string exe, string depthFlags, string globFlags, List<string> terms, List<string> targets, string cwd) {
        if (targets == null || targets.Count == 0 || terms == null || terms.Count == 0) return;

        string commonLineFlags = "--color=always --line-number --with-filename --no-heading --smart-case --fixed-strings --max-columns=240 --max-columns-preview";

        if (terms.Count == 1) {
            string flags = string.IsNullOrEmpty(depthFlags)
                ? (commonLineFlags + " " + globFlags)
                : (depthFlags + " " + commonLineFlags + " " + globFlags);
            EmitSearchLines(exe, flags, terms, false, targets, cwd);
            return;
        }

        // Multi-palabra (logica AND): archivo debe contener TODOS los terminos
        string firstFlags = string.IsNullOrEmpty(depthFlags) ? globFlags : (depthFlags + " " + globFlags);
        List<string> candidates = RunFilesWithMatches(exe, firstFlags, terms[0], targets, cwd);
        for (int t = 1; t < terms.Count && candidates.Count > 0; t++) {
            candidates = RunFilesWithMatches(exe, globFlags, terms[t], candidates, cwd);
        }
        if (candidates.Count == 0) return;

        EmitSearchLines(exe, commonLineFlags, terms, true, candidates, cwd);
    }

    static void EmitSearchLines(string exe, string flags, List<string> terms, bool useDashE, List<string> targets, string cwd) {
        int idx = 0;
        while (idx < targets.Count) {
            StringBuilder sb = new StringBuilder();
            sb.Append(flags);
            if (useDashE) {
                foreach (string term in terms) {
                    sb.Append(" -e ");
                    sb.Append(QuoteArg(term));
                }
                sb.Append(" --");
            } else {
                sb.Append(" -- ");
                sb.Append(QuoteArg(terms[0]));
            }

            int added = 0;
            while (idx < targets.Count) {
                string quoted = " " + QuoteArg(targets[idx]);
                if (added > 0 && sb.Length + quoted.Length > 12000) break;
                sb.Append(quoted);
                idx++;
                added++;
            }

            using (Process proc = Process.Start(BuildSearchPsi(exe, sb.ToString(), cwd))) {
                if (proc == null) continue;
                proc.ErrorDataReceived += (s, e) => { };
                proc.BeginErrorReadLine();

                string line;
                while ((line = proc.StandardOutput.ReadLine()) != null) {
                    if (line.Length == 0) continue;
                    Console.Out.WriteLine(StripDotSlash(line));
                }
                proc.WaitForExit();
            }
        }
    }

    static int HandleSmartSearch(string[] args) {
        // smart-search <rga|rg|auto> <smart|local|all|auto> <cwd> [query...]
        if (args.Length < 4) return 1;
        string mode = args[1].ToLowerInvariant();
        string depthMode = args[2].ToLowerInvariant();
        if (mode == "auto" || depthMode == "auto") {
            string fzfPrompt = Environment.GetEnvironmentVariable("FZF_PROMPT") ?? "";
            if (mode == "auto") {
                mode = (fzfPrompt.IndexOf("[rg]", StringComparison.OrdinalIgnoreCase) >= 0) ? "rg" : "rga";
            }
            if (depthMode == "auto") {
                if (fzfPrompt.IndexOf("Nivel actual", StringComparison.OrdinalIgnoreCase) >= 0) {
                    depthMode = "local";
                } else if (fzfPrompt.IndexOf("recursivo", StringComparison.OrdinalIgnoreCase) >= 0) {
                    depthMode = "all";
                } else {
                    depthMode = "smart";
                }
            }
        }
        string cwd = CleanLongPath(args[3]);
        if (string.IsNullOrEmpty(cwd) || !Directory.Exists(cwd)) return 1;
        if (IsCloudOrNetworkPath(cwd)) return 2;

        StringBuilder qBuilder = new StringBuilder();
        for (int i = 4; i < args.Length; i++) {
            if (i > 4) qBuilder.Append(' ');
            qBuilder.Append(args[i]);
        }
        List<string> terms = ParseSearchTerms(qBuilder.ToString());
        if (terms.Count == 0) return 0;

        string exe = (mode == "rg") ? ResolveToolExe("rg") : ResolveToolExe("rga");
        string globFlags = "--glob \"!.git\" --glob \"!node_modules\" --glob \"!.venv\" --glob \"!venv\" --glob \"!__pycache__\" --glob \"!.backups\" --glob \"!*.mp4\" --glob \"!*.mkv\" --glob \"!*.avi\" --glob \"!*.mov\" --glob \"!*.webm\" --glob \"!*.mp3\" --glob \"!*.flac\" --glob \"!*.wav\" --glob \"!*.opus\" --glob \"!*.iso\" --glob \"!*.exe\" --glob \"!*.dll\" --glob \"!*.bin\" --glob \"!*.pdb\"";

        if (depthMode == "local") {
            RunSearchChunk(exe, "--max-depth 1", globFlags, terms, new List<string> { "." }, cwd);
            return 0;
        }

        if (depthMode == "all") {
            RunSearchChunk(exe, "", globFlags, terms, new List<string> { "." }, cwd);
            return 0;
        }

        // Default: "smart" (Progresivo por niveles: Nivel 1 -> Nivel 2 -> Nivel 3+)
        // Paso 1: archivos directamente en la carpeta actual (instantaneo)
        RunSearchChunk(exe, "--max-depth 1", globFlags, terms, new List<string> { "." }, cwd);

        // Paso 2: archivos en subcarpetas inmediatas (nivel 2)
        List<string> level1Dirs = ListDirectSubdirs(cwd, "");
        if (level1Dirs.Count == 0) return 0;
        RunSearchChunk(exe, "--max-depth 1", globFlags, terms, level1Dirs, cwd);

        // Paso 3: subcarpetas de nivel 3 en adelante (recursivo multi-hilo)
        List<string> level2Dirs = new List<string>();
        foreach (string d1 in level1Dirs) {
            List<string> children = ListDirectSubdirs(cwd, d1);
            if (children.Count > 0) {
                level2Dirs.AddRange(children);
            }
        }
        if (level2Dirs.Count > 0) {
            RunSearchChunk(exe, "", globFlags, terms, level2Dirs, cwd);
        }

        return 0;
    }

    // =========================================================================
    // SEARCH-PREVIEW PARA FZF (PDF con pdftotext por pagina, texto con bat, Office con rga-preproc)
    // =========================================================================
    static readonly Regex ANSI_REGEX = new Regex(@"\x1B\[[0-9;]*[a-zA-Z]", RegexOptions.Compiled);
    static readonly Regex MATCH_LINE_REGEX = new Regex(@"^((?:[a-zA-Z]:)?[^:]+):(\d+):(.*)$", RegexOptions.Compiled);
    static readonly Regex PDF_PAGE_REGEX = new Regex(@"^Page\s+(\d+):\s*(.*)$", RegexOptions.Compiled | RegexOptions.IgnoreCase);

    static int HandleSearchPreview(string[] args) {
        // search-preview <cwd> <rawLine>
        if (args.Length < 3) return 0;
        string cwd = CleanLongPath(args[1]);
        StringBuilder lineSb = new StringBuilder();
        for (int i = 2; i < args.Length; i++) {
            if (i > 2) lineSb.Append(' ');
            lineSb.Append(args[i]);
        }
        string cleanLine = ANSI_REGEX.Replace(lineSb.ToString(), "").Trim();
        if (string.IsNullOrEmpty(cleanLine)) return 0;

        Match m = MATCH_LINE_REGEX.Match(cleanLine);
        if (!m.Success) {
            Console.WriteLine(cleanLine);
            return 0;
        }

        string relPath = m.Groups[1].Value.Trim();
        if (relPath.StartsWith(".\\") || relPath.StartsWith("./")) relPath = relPath.Substring(2);
        int lineNum = 1;
        int.TryParse(m.Groups[2].Value, out lineNum);
        string matchText = m.Groups[3].Value;

        bool isRooted = (relPath.Length >= 2 && relPath[1] == ':') || relPath.StartsWith("\\\\");
        string fullPath = isRooted ? relPath : CombineChildPath(cwd, relPath.Replace('/', '\\'));
        string safePath = ResolveShortPath(fullPath);
        int dotIdx = relPath.LastIndexOf('.');
        int sepIdx = Math.Max(relPath.LastIndexOf('\\'), relPath.LastIndexOf('/'));
        string ext = (dotIdx > sepIdx && dotIdx >= 0) ? relPath.Substring(dotIdx).ToLowerInvariant() : "";

        // Encabezado limpio
        Console.WriteLine("\x1b[1;36m" + relPath + "\x1b[0m");
        Console.WriteLine("\x1b[90m" + new string('─', 60) + "\x1b[0m");

        if (ext == ".pdf") {
            int pageNum = 1;
            string snippet = matchText;
            Match pm = PDF_PAGE_REGEX.Match(matchText);
            if (pm.Success) {
                int.TryParse(pm.Groups[1].Value, out pageNum);
                snippet = pm.Groups[2].Value.Trim();
            }
            Console.WriteLine("\x1b[1;33m[PDF · Pagina " + pageNum + "]\x1b[0m\n");
            try {
                ProcessStartInfo psi = new ProcessStartInfo {
                    FileName = "pdftotext",
                    Arguments = "-f " + pageNum + " -l " + pageNum + " " + QuoteArg(safePath) + " -",
                    UseShellExecute = false,
                    RedirectStandardOutput = true,
                    RedirectStandardError = true,
                    StandardOutputEncoding = Encoding.UTF8,
                    CreateNoWindow = true
                };
                using (Process p = Process.Start(psi)) {
                    if (p != null) {
                        string txt = p.StandardOutput.ReadToEnd();
                        p.WaitForExit(3000);
                        string[] lines = txt.Split(new[] { "\r\n", "\n" }, StringSplitOptions.None);
                        int hitIdx = -1;
                        if (!string.IsNullOrEmpty(snippet) && snippet.Length >= 4) {
                            string probe = snippet.Length > 30 ? snippet.Substring(0, 30) : snippet;
                            for (int i = 0; i < lines.Length; i++) {
                                if (lines[i].IndexOf(probe, StringComparison.OrdinalIgnoreCase) >= 0) {
                                    hitIdx = i;
                                    break;
                                }
                            }
                        }
                        int start = hitIdx >= 0 ? Math.Max(0, hitIdx - 12) : 0;
                        int end = Math.Min(lines.Length, start + 55);
                        for (int i = start; i < end; i++) {
                            if (i == hitIdx) {
                                Console.WriteLine("\x1b[1;30;43m " + lines[i] + " \x1b[0m");
                            } else {
                                Console.WriteLine(lines[i]);
                            }
                        }
                        return 0;
                    }
                }
            } catch { }
            Console.WriteLine(snippet);
            return 0;
        }

        // Documentos binarios/Office/EPUB/ZIP -> rga-preproc
        if (ext == ".docx" || ext == ".xlsx" || ext == ".pptx" || ext == ".odt" || ext == ".epub" || ext == ".zip" || ext == ".7z" || ext == ".rar" || ext == ".ipynb") {
            Console.WriteLine("\x1b[1;35m[Documento · Linea " + lineNum + "]\x1b[0m\n");
            try {
                string preproc = ResolveToolExe("rga-preproc");
                ProcessStartInfo psi = new ProcessStartInfo {
                    FileName = preproc,
                    Arguments = QuoteArg(safePath),
                    UseShellExecute = false,
                    RedirectStandardOutput = true,
                    RedirectStandardError = true,
                    StandardOutputEncoding = Encoding.UTF8,
                    CreateNoWindow = true
                };
                string toolsBin = Environment.GetEnvironmentVariable("YAZI_TOOLS_BIN");
                if (!string.IsNullOrEmpty(toolsBin)) {
                    string curPath = Environment.GetEnvironmentVariable("PATH") ?? "";
                    if (curPath.IndexOf(toolsBin, StringComparison.OrdinalIgnoreCase) < 0) {
                        psi.EnvironmentVariables["PATH"] = toolsBin + ";" + curPath;
                    }
                }
                using (Process p = Process.Start(psi)) {
                    if (p != null) {
                        int cur = 0;
                        int start = Math.Max(1, lineNum - 12);
                        int end = lineNum + 38;
                        string l;
                        while ((l = p.StandardOutput.ReadLine()) != null) {
                            cur++;
                            if (cur < start) continue;
                            if (cur > end) {
                                try { p.Kill(); } catch { }
                                break;
                            }
                            if (cur == lineNum) {
                                Console.WriteLine("\x1b[1;30;43m " + cur + ": " + l + " \x1b[0m");
                            } else {
                                Console.WriteLine("\x1b[90m" + cur + ":\x1b[0m " + l);
                            }
                        }
                        return 0;
                    }
                }
            } catch { }
            Console.WriteLine(matchText);
            return 0;
        }

        // Archivos de texto y codigo -> bat con resaltado de sintaxis
        try {
            string batExe = ResolveToolExe("bat");
            int startLine = Math.Max(1, lineNum - 15);
            int endLine = lineNum + 35;
            ProcessStartInfo psi = new ProcessStartInfo {
                FileName = batExe,
                Arguments = "--color=always --style=numbers --highlight-line " + lineNum + " --line-range " + startLine + ":" + endLine + " " + QuoteArg(safePath),
                UseShellExecute = false,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                StandardOutputEncoding = Encoding.UTF8,
                CreateNoWindow = true
            };
            using (Process p = Process.Start(psi)) {
                if (p != null) {
                    string outTxt = p.StandardOutput.ReadToEnd();
                    p.WaitForExit(3000);
                    Console.Write(outTxt);
                    return 0;
                }
            }
        } catch { }

        Console.WriteLine(matchText);
        return 0;
    }

    // =========================================================================
    // PALETA DE COMANDOS Y DIRECTORIO INTERACTIVO (F1 - command-palette.yazi)
    // TSV por linea: id \t cat_code \t cat_label \t keys \t title \t action_type \t action_arg \t detail
    // =========================================================================
    static string PadRightDisplay(string s, int width) {
        if (s == null) s = "";
        int len = s.Length;
        if (len >= width) return s;
        return s + new string(' ', width - len);
    }

    static string GetCategoryColor(string catCode) {
        switch ((catCode ?? "").ToLowerInvariant()) {
            case "nav":    return "\x1b[1;36m"; // Cian brillante
            case "files":  return "\x1b[1;32m"; // Verde brillante
            case "search": return "\x1b[1;33m"; // Amarillo brillante
            case "view":   return "\x1b[1;35m"; // Magenta brillante
            case "tools":  return "\x1b[1;34m"; // Azul brillante
            case "config": return "\x1b[1;96m"; // Cian claro
            default:       return "\x1b[1;37m";
        }
    }

    static int HandlePaletteList(string[] args) {
        // palette-list <tsvPath> [filterCat]
        if (args.Length < 2) return 1;
        string tsvPath = CleanLongPath(args[1]);
        string filterCat = (args.Length >= 3) ? args[2].Trim().ToLowerInvariant() : "all";
        if (string.IsNullOrEmpty(tsvPath) || !File.Exists(tsvPath)) return 1;

        string[] lines = File.ReadAllLines(tsvPath, Encoding.UTF8);
        foreach (string line in lines) {
            if (string.IsNullOrEmpty(line)) continue;
            string[] cols = line.Split('\t');
            if (cols.Length < 7) continue;

            string id = cols[0];
            string catCode = cols[1].ToLowerInvariant();
            string catLabel = cols[2];
            string keys = cols[3];
            string title = cols[4];
            string actType = cols[5];

            if (filterCat != "all" && filterCat != "") {
                if (filterCat == "searchview") {
                    if (catCode != "search" && catCode != "view") continue;
                } else if (filterCat == "toolsconfig") {
                    if (catCode != "tools" && catCode != "config") continue;
                } else if (catCode != filterCat) {
                    continue;
                }
            }

            string catColor = GetCategoryColor(catCode);
            string execMark = (actType == "info") ? "\x1b[90m·\x1b[0m" : "\x1b[1;32m▸\x1b[0m";
            string formatted = string.Format(
                "{0}\t{1}{2}\x1b[0m  \x1b[1;97m{3}\x1b[0m  {4} {5}",
                id,
                catColor,
                PadRightDisplay("[" + catLabel + "]", 14),
                PadRightDisplay(keys, 14),
                execMark,
                title
            );
            Console.Out.WriteLine(formatted);
        }
        return 0;
    }

    static int HandlePalettePreview(string[] args) {
        // palette-preview <tsvPath> <id>
        if (args.Length < 3) return 0;
        string tsvPath = CleanLongPath(args[1]);
        string targetId = args[2].Trim();
        if (string.IsNullOrEmpty(tsvPath) || !File.Exists(tsvPath) || string.IsNullOrEmpty(targetId)) return 0;

        string[] lines = File.ReadAllLines(tsvPath, Encoding.UTF8);
        foreach (string line in lines) {
            if (string.IsNullOrEmpty(line)) continue;
            string[] cols = line.Split('\t');
            if (cols.Length < 8) continue;
            if (cols[0] != targetId) continue;

            string catCode = cols[1];
            string catLabel = cols[2];
            string keys = cols[3];
            string title = cols[4];
            string actType = cols[5];
            string actArg = cols[6];
            string detail = cols[7];

            string catColor = GetCategoryColor(catCode);
            Console.Out.WriteLine(catColor + "  " + catLabel.ToUpperInvariant() + "\x1b[0m");
            Console.Out.WriteLine("\x1b[1;97m  " + title + "\x1b[0m");
            Console.Out.WriteLine("\x1b[90m  " + new string('─', 52) + "\x1b[0m");
            Console.Out.WriteLine("");
            Console.Out.WriteLine("  \x1b[1;33mAtajo:\x1b[0m   \x1b[1;30;46m " + keys + " \x1b[0m");
            Console.Out.WriteLine("");

            if (!string.IsNullOrWhiteSpace(detail)) {
                string[] dLines = detail.Split(new[] { "||" }, StringSplitOptions.None);
                foreach (string dl in dLines) {
                    Console.Out.WriteLine("  " + dl);
                }
                Console.Out.WriteLine("");
            }

            if (actType == "cd" && !string.IsNullOrWhiteSpace(actArg)) {
                Console.Out.WriteLine("  \x1b[90mDestino:\x1b[0m \x1b[36m" + actArg + "\x1b[0m");
                Console.Out.WriteLine("");
            } else if (actType == "open_cfg" && !string.IsNullOrWhiteSpace(actArg)) {
                Console.Out.WriteLine("  \x1b[90mArchivo:\x1b[0m \x1b[36m" + actArg + "\x1b[0m");
                Console.Out.WriteLine("");
            }

            Console.Out.WriteLine("\x1b[90m  " + new string('─', 52) + "\x1b[0m");
            if (actType == "info") {
                Console.Out.WriteLine("  \x1b[33m[Referencia]\x1b[0m Pulsa \x1b[1mEsc\x1b[0m y usa el atajo directo en Yazi.");
            } else if (actType == "cd") {
                Console.Out.WriteLine("  \x1b[1;32m[Enter]\x1b[0m Ir a esta carpeta ahora   \x1b[90m·  [Esc] Cerrar\x1b[0m");
            } else if (actType == "open_cfg") {
                Console.Out.WriteLine("  \x1b[1;32m[Enter]\x1b[0m Ubicar archivo en Yazi    \x1b[90m·  [Esc] Cerrar\x1b[0m");
            } else {
                Console.Out.WriteLine("  \x1b[1;32m[Enter]\x1b[0m Ejecutar acción ahora     \x1b[90m·  [Esc] Cerrar\x1b[0m");
            }
            return 0;
        }
        return 0;
    }
}
