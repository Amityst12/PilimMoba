// Pilim MOBA: the one file a friend needs.
// It fetches the newest version from GitHub, unpacks it and starts it. The copy it leaves behind does the same at every start,
// so everybody always has the version the others have. Built by tools/build_installer.py, tried by tools/try_installer.py.

using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Net.NetworkInformation;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("Pilim MOBA Setup")]
[assembly: AssemblyProduct("Pilim MOBA")]
[assembly: AssemblyDescription("Downloads, updates and starts Pilim MOBA")]
[assembly: AssemblyVersion("1.0.0.0")]
[assembly: AssemblyFileVersion("1.0.0.0")]
[assembly: System.Runtime.Versioning.TargetFramework(".NETFramework,Version=v4.7.2")]

namespace PilimMoba
{
    static class Program
    {
        [STAThread]
        static int Main(string[] args)
        {
            // GitHub refuses everything older than TLS 1.2, which an old Windows would try first.
            ServicePointManager.SecurityProtocol = (SecurityProtocolType)3072;
            Options.Read(args);
            Say.Hebrew = Options.Lang != "" ? Options.Lang == "he" : Say.IsHebrewHere();
            bool first;
            using (new Mutex(true, "Local\\PilimMobaSetup" + (uint)Options.Test.GetHashCode(), out first))
            {
                if (!first) return 0;  // A second click while the first one is still at work.
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.Run(new Window());
            }
            return Work.Result;
        }
    }

    static class Options
    {
        public static bool Uninstall;
        // For tests only: everything lands in this folder, Windows is not touched and the window presses its own buttons.
        public static string Test = "";
        public static string Page = "";   // Another place than GitHub.
        public static string Lang = "";
        public static string Then = "";   // What to press after a failure: "again", "old" or nothing.
        public static string Start = "";  // What the game is started with; without it the game is not started.

        public static void Read(string[] args)
        {
            var said = new Dictionary<string, string>();
            foreach (string one in args)
            {
                int cut = one.IndexOf('=');
                said[cut < 0 ? one : one.Substring(0, cut)] = cut < 0 ? "" : one.Substring(cut + 1);
            }
            Uninstall = said.ContainsKey("--uninstall");
            if (!said.ContainsKey("--test")) return;
            Test = Path.GetFullPath(said["--test"]);
            said.TryGetValue("--page", out Page);
            said.TryGetValue("--lang", out Lang);
            said.TryGetValue("--then", out Then);
            said.TryGetValue("--start", out Start);
            Page = Page ?? ""; Lang = Lang ?? ""; Then = Then ?? ""; Start = Start ?? "";
        }
    }

    // --- What it says --------------------------------------------------------------------------------------------------

    static class Say
    {
        public static bool Hebrew;

        /// Most friends have an English Windows with a Hebrew keyboard.
        public static bool IsHebrewHere()
        {
            if (CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "he" || CultureInfo.CurrentCulture.TwoLetterISOLanguageName == "he") return true;
            return InputLanguage.InstalledInputLanguages.Cast<InputLanguage>().Any(one => one.Culture.TwoLetterISOLanguageName == "he");
        }

        static string Of(string hebrew, string english) { return Hebrew ? hebrew : english; }

        public static string Hello { get { return Of("לחיצה אחת, והמשחק מותקן ונפתח", "One click, and the game is installed and opens"); } }
        public static string HelloSmall { get { return Of("הורדה של כ-150 מגה. לא צריך שום דבר נוסף.", "A download of about 150 MB. Nothing else is needed."); } }
        public static string Install { get { return Of("להתקין ולשחק", "INSTALL AND PLAY"); } }
        public static string Looking { get { return Of("בודק אם יש גרסה חדשה", "Looking for a new version"); } }
        public static string Fetching { get { return Of("מוריד את המשחק", "Downloading the game"); } }
        public static string Unpacking { get { return Of("מתקין", "Installing"); } }
        public static string Starting { get { return Of("המשחק נפתח", "The game is starting"); } }
        public static string NoAnswer { get { return Of("אין תשובה מ-GitHub. בדקו את החיבור לאינטרנט ונסו שוב.", "GitHub does not answer. Check your connection and try again."); } }
        public static string Broken { get { return Of("ההורדה נקטעה או נפגמה. נסו שוב.", "The download broke off or was damaged. Try again."); } }
        public static string Again { get { return Of("לנסות שוב", "TRY AGAIN"); } }
        public static string PlayOld { get { return Of("לשחק בגרסה הקיימת", "PLAY THE OLD VERSION"); } }
        public static string Ask { get { return Of("להסיר את Pilim MOBA מהמחשב?", "Remove Pilim MOBA from this computer?"); } }
        public static string AskSmall { get { return Of("ההגדרות, הגביעים וההקלטות נשמרים.", "Settings, trophies and recordings are kept."); } }
        public static string Remove { get { return Of("להסיר", "REMOVE"); } }
        public static string Cancel { get { return Of("ביטול", "CANCEL"); } }
        public static string Removed { get { return Of("המשחק הוסר", "The game was removed"); } }
        public static string IsOpen { get { return Of("המשחק או השרת שלו עדיין פתוחים. סגרו אותם ונסו שוב.", "The game or its server is still open. Close them and try again."); } }

        public static string NewVersion(string version) { return Of("יצאה גרסה ", "Version ") + version + Of(", מוריד אותה", " is out, downloading it"); }
        public static string NoRoom(long megabytes) { return Of("אין מספיק מקום פנוי בדיסק. צריך " + megabytes + " מגה.", "The disk is too full. " + megabytes + " MB are needed."); }
        public static string Trouble(string what) { return Of("משהו לא הסתדר: ", "Something went wrong: ") + what; }

        public static string Progress(long done, long all, double left)
        {
            string text = Of(Mega(done) + " מתוך " + Mega(all) + " מגה", Mega(done) + " of " + Mega(all) + " MB");
            if (left < 0) return text;
            int minutes = (int)Math.Round(left / 60);
            if (left < 50) return text + Of(", עוד פחות מדקה", ", less than a minute left");
            return text + (minutes <= 1 ? Of(", עוד כדקה", ", about a minute left") : Of(", עוד כ-" + minutes + " דקות", ", about " + minutes + " minutes left"));
        }

        static long Mega(long bytes) { return bytes / 1000000; }
    }

    // --- Where it puts things --------------------------------------------------------------------------------------------

    static class Place
    {
        static string Known(Environment.SpecialFolder real, string test)
        {
            return Options.Test == "" ? Environment.GetFolderPath(real) : Path.Combine(Options.Test, test);
        }

        public static string Home { get { return Path.Combine(Known(Environment.SpecialFolder.LocalApplicationData, "local"), "Programs", "Pilim MOBA"); } }
        public static string Game { get { return Path.Combine(Home, "game"); } }
        public static string Fresh { get { return Path.Combine(Home, "new"); } }
        public static string Old { get { return Path.Combine(Home, "old"); } }
        public static string Part { get { return Path.Combine(Home, "download.part"); } }
        public static string Exe { get { return Path.Combine(Game, "PilimMoba.exe"); } }
        public static string Launcher { get { return Path.Combine(Home, "Pilim MOBA.exe"); } }
        public static string Log { get { return Path.Combine(Home, "log.txt"); } }
        public static string[] Shortcuts
        {
            get
            {
                return new[] { Path.Combine(Known(Environment.SpecialFolder.DesktopDirectory, "desktop"), "Pilim MOBA.lnk"),
                    Path.Combine(Known(Environment.SpecialFolder.Programs, "menu"), "Pilim MOBA.lnk") };
            }
        }
        public static string Entry
        {
            get { return Options.Test == "" ? @"Software\Microsoft\Windows\CurrentVersion\Uninstall\PilimMoba" : @"Software\PilimMobaSetupTest"; }
        }

        /// The version that is ready to be played, "" if there is none.
        public static string Installed
        {
            get
            {
                string note = Path.Combine(Game, "version.txt");
                if (!File.Exists(note) || !File.Exists(Exe) || !File.Exists(Path.ChangeExtension(Exe, ".pck"))) return "";
                string version = File.ReadAllText(note).Trim();
                return Net.IsVersion(version) ? version : "";
            }
        }
    }

    // --- GitHub ------------------------------------------------------------------------------------------------------

    static class Net
    {
        public const string Repo = "https://github.com/Amityst12/PilimMoba";
        const string Api = "https://api.github.com/repos/Amityst12/PilimMoba";
        const string Number = @"\d{1,3}\.\d{1,3}\.\d{1,3}";
        static bool _direct = true;

        public static bool IsVersion(string text) { return Regex.IsMatch(text, "^" + Number + "$"); }

        public static bool IsNewer(string version, string than) { return new Version(version) > new Version(than); }

        static string Page { get { return Options.Page != "" ? Options.Page : Repo; } }

        static string FileOf(string version) { return "PilimMoba-" + version + ".zip"; }

        static HttpWebRequest Request(string url, int patience)
        {
            var request = (HttpWebRequest)WebRequest.Create(url);
            request.UserAgent = "PilimMoba-Setup";
            request.Timeout = patience;
            request.ReadWriteTimeout = 20000;
            if (_direct) request.Proxy = null;  // Looking for a proxy takes seconds, and hardly any home has one.
            return request;
        }

        /// The number of the newest version, null if there is no answer. The page of the newest version leads on to a page with
        /// its number in the address, and unlike the API it may be asked as often as one likes.
        public static string Newest()
        {
            if (!NetworkInterface.GetIsNetworkAvailable()) return null;
            foreach (bool direct in new[] { true, false })
            {
                _direct = direct;
                try
                {
                    HttpWebRequest request = Request(Page + "/releases/latest", 8000);
                    request.AllowAutoRedirect = false;
                    using (var answer = (HttpWebResponse)request.GetResponse())
                    {
                        Match found = Regex.Match(answer.Headers["Location"] ?? "", "/releases/tag/v(" + Number + ")$");
                        if (found.Success) return found.Groups[1].Value;
                        Log.Write("no version in the answer " + (int)answer.StatusCode);
                    }
                }
                catch (Exception error) { Log.Write("asked for the version: " + error.Message); }  // Also a broken proxy: the installed version still starts.
            }
            return null;
        }

        /// What GitHub says the SHA-256 of the file is, "" if it does not say: the API answers 60 questions an hour per address.
        public static string Fingerprint(string version)
        {
            try
            {
                HttpWebRequest request = Request((Options.Page != "" ? Options.Page + "/api" : Api) + "/releases/tags/v" + version, 8000);
                request.Accept = "application/vnd.github+json";
                using (WebResponse answer = request.GetResponse())
                using (var reader = new StreamReader(answer.GetResponseStream(), Encoding.UTF8))
                {
                    var said = (Dictionary<string, object>)new JavaScriptSerializer().DeserializeObject(reader.ReadToEnd());
                    foreach (Dictionary<string, object> file in (object[])said["assets"])
                    {
                        string digest = file.ContainsKey("digest") ? file["digest"] as string : null;
                        if ((string)file["name"] == FileOf(version) && digest != null && Regex.IsMatch(digest, "^sha256:[0-9a-f]{64}$")) return digest.Substring(7);
                    }
                }
            }
            catch (Exception error) { Log.Write("asked for the fingerprint: " + error.Message); }
            return "";
        }

        /// Downloads a version and returns the SHA-256 of what arrived.
        public static string Fetch(string version, string target, Action<long, long> tell)
        {
            HttpWebRequest request = Request(Page + "/releases/download/v" + version + "/" + FileOf(version), 20000);
            using (WebResponse answer = request.GetResponse())
            using (Stream from = answer.GetResponseStream())
            using (FileStream to = File.Create(target))
            using (var hash = new SHA256CryptoServiceProvider())
            {
                long all = answer.ContentLength, done = 0;
                var buffer = new byte[1 << 16];
                int got;
                while ((got = from.Read(buffer, 0, buffer.Length)) > 0)
                {
                    to.Write(buffer, 0, got);
                    hash.TransformBlock(buffer, 0, got, null, 0);
                    done += got;
                    tell(done, all);
                }
                hash.TransformFinalBlock(buffer, 0, 0);
                if (all > 0 && done != all) throw new IOException("only " + done + " of " + all + " bytes arrived");
                return BitConverter.ToString(hash.Hash).Replace("-", "").ToLowerInvariant();
            }
        }
    }

    static class Log
    {
        public static void Write(string line)
        {
            try
            {
                if (!Directory.Exists(Place.Home)) return;
                if (File.Exists(Place.Log) && new FileInfo(Place.Log).Length > 100000) File.Delete(Place.Log);
                File.AppendAllText(Place.Log, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss ", CultureInfo.InvariantCulture) + line + "\r\n");
            }
            catch (Exception) { }  // The log is never worth a failure.
        }
    }

    // --- The work itself, on a thread of its own ------------------------------------------------------------------------------

    enum Step { Hello, Working, Failed, Ask, Done }

    /// What the window shows. Never changed, only replaced, so the window can read it at any time.
    sealed class State
    {
        public readonly Step Step;
        public readonly string Line, Small;
        public readonly double Share;       // Of the bar; below 0 nobody knows how long it takes.
        public readonly bool OldIsOffered;  // The installed version can be played instead.

        public State(Step step, string line, string small, double share, bool oldIsOffered)
        {
            Step = step; Line = line; Small = small; Share = share; OldIsOffered = oldIsOffered;
        }
    }

    /// A failure whose message is meant for whoever sits in front of the window.
    sealed class Refusal : Exception { public Refusal(string message) : base(message) { } }

    static class Work
    {
        const long Room = 700;  // Megabytes: the download, the new version and the old one lie beside each other for a moment.

        public static volatile State Now = new State(Step.Working, "", "", -1, false);
        public static volatile bool MustNotClose;
        public static volatile bool WantsOld;  // Somebody would rather play now than wait for the new version.
        public static int Result;
        static bool _isFromOutside;

        public static void Begin()
        {
            _isFromOutside = !Application.ExecutablePath.Equals(Place.Launcher, StringComparison.OrdinalIgnoreCase);
            if (Options.Uninstall) Now = new State(Step.Ask, Say.Ask, Say.AskSmall, 0, false);
            else
            {
                PutBack();
                if (Place.Installed == "") Now = new State(Step.Hello, Say.Hello, Say.HelloSmall, 0, false);
                else Go();
            }
        }

        public static void Go() { Run(Options.Uninstall ? (Action)Remove : Play); }

        public static void PlayOld()
        {
            if (Now.Step == Step.Failed) Run(StartGame);
            else WantsOld = true;
        }

        static void Run(Action job)
        {
            WantsOld = false;
            Now = new State(Step.Working, Options.Uninstall ? "" : Say.Looking, "", -1, false);
            new Thread(() =>
            {
                try { job(); }
                catch (OperationCanceledException) { Log.Write("the old version instead"); Run(StartGame); }
                catch (Exception error)
                {
                    Log.Write(error.ToString());
                    MustNotClose = false;
                    Result = 2;
                    bool isPlayable = !Options.Uninstall && Place.Installed != "";
                    Now = new State(Step.Failed, error is Refusal ? error.Message : Say.Trouble(error.Message), "", 0, isPlayable);
                }
            }) { IsBackground = true }.Start();
        }

        /// Everything from the question for the newest version to the running game.
        static void Play()
        {
            string have = Place.Installed;
            Directory.CreateDirectory(Place.Home);
            Log.Write("installed: " + (have == "" ? "nothing" : have));
            string newest = Within(have == "" ? 30000 : 4000, Net.Newest);
            Log.Write("newest: " + (newest ?? "no answer"));
            if (newest == null && have == "") throw new Refusal(Say.NoAnswer);
            bool isNew = newest != null && (have == "" || Net.IsNewer(newest, have));
            if (isNew)
            {
                // The game itself may have opened this window, and needs a moment to close.
                for (int turn = 0; turn < 20 && IsInUse(Place.Exe); turn++) Thread.Sleep(250);
                if (IsInUse(Place.Exe)) throw new Refusal(Say.IsOpen);
                Get(newest, have != "");
                Swap(newest);
            }
            if (isNew || _isFromOutside) Settle(Place.Installed);
            StartGame();
        }

        /// The answer, or null if it takes too long: whoever wants to play does not wait for a slow line.
        static string Within(int milliseconds, Func<string> question)
        {
            string answer = null;
            var thread = new Thread(() => { answer = question(); }) { IsBackground = true };
            thread.Start();
            return thread.Join(milliseconds) ? answer : null;
        }

        static void Get(string version, bool isUpdate)
        {
            long free = new DriveInfo(Path.GetPathRoot(Place.Home)).AvailableFreeSpace / 1000000;
            if (free < Room) throw new Refusal(Say.NoRoom(Room));
            string line = isUpdate ? Say.NewVersion(version) : Say.Fetching;
            string expected = Net.Fingerprint(version);
            Log.Write("expected: " + (expected == "" ? "unknown" : expected));
            for (int turn = 1; ; turn++)
            {
                Now = new State(Step.Working, line, "", -1, isUpdate);
                try
                {
                    var clock = Stopwatch.StartNew();
                    long told = -1000;
                    string found = Net.Fetch(version, Place.Part, (done, all) =>
                    {
                        if (WantsOld) throw new OperationCanceledException();
                        if (clock.ElapsedMilliseconds - told < 100) return;
                        told = clock.ElapsedMilliseconds;
                        double left = told > 3000 && done > 0 ? (all - done) / (double)done * told / 1000 : -1;
                        Now = new State(Step.Working, line, Say.Progress(done, all, left), all > 0 ? done / (double)all : -1, isUpdate);
                    });
                    Log.Write("downloaded: " + found);
                    if (expected == "" || found == expected) break;
                    if (turn >= 2) throw new Refusal(Say.Broken);
                }
                catch (Exception error)
                {
                    if (!(error is IOException || error is WebException)) throw;
                    Log.Write("download " + turn + ": " + error.Message);
                    if (turn >= 3) throw new Refusal(Say.Broken);
                    Thread.Sleep(2000);
                }
            }
            Now = new State(Step.Working, Say.Unpacking, "", 0, false);
            Delete(Place.Fresh);
            Unpack(Place.Part, Place.Fresh);
            File.WriteAllText(Path.Combine(Place.Fresh, "version.txt"), version);
            File.Delete(Place.Part);
        }

        static void Unpack(string zip, string target)
        {
            string root = Path.GetFullPath(target) + "\\";
            using (ZipArchive box = ZipFile.OpenRead(zip))
            {
                long all = box.Entries.Sum(one => one.Length), done = 0;
                var buffer = new byte[1 << 18];
                foreach (ZipArchiveEntry entry in box.Entries)
                {
                    string name = entry.FullName.Substring(entry.FullName.IndexOf('/') + 1);  // Everything lies in one folder.
                    if (name == "" || name.EndsWith("/")) continue;
                    string path = Path.GetFullPath(Path.Combine(target, name));
                    if (!path.StartsWith(root, StringComparison.OrdinalIgnoreCase)) throw new Refusal(Say.Broken);
                    Directory.CreateDirectory(Path.GetDirectoryName(path));
                    using (Stream from = entry.Open())
                    using (FileStream to = File.Create(path))
                    {
                        int got;
                        while ((got = from.Read(buffer, 0, buffer.Length)) > 0)
                        {
                            to.Write(buffer, 0, got);
                            done += got;
                            Now = new State(Step.Working, Say.Unpacking, "", done / (double)Math.Max(all, 1), false);
                        }
                    }
                }
            }
            if (!File.Exists(Path.Combine(target, "PilimMoba.exe")) || !File.Exists(Path.Combine(target, "PilimMoba.pck"))) throw new Refusal(Say.Broken);
        }

        /// The new version takes the place of the old one, or everything stays as it was.
        static void Swap(string version)
        {
            Delete(Place.Old);
            MustNotClose = true;
            bool had = Directory.Exists(Place.Game);
            if (had)
            {
                try { Move(Place.Game, Place.Old); }
                catch (Exception error) { Log.Write(error.Message); throw new Refusal(Say.IsOpen); }
            }
            try { Move(Place.Fresh, Place.Game); }
            catch (Exception) { if (had) Move(Place.Old, Place.Game); throw; }
            MustNotClose = false;
            Delete(Place.Old);
            Log.Write("ready: " + version);
        }

        /// Somebody pulled the plug between the two moves: the old version is still there under its other name.
        static void PutBack()
        {
            try { if (!Directory.Exists(Place.Game) && Directory.Exists(Place.Old)) Directory.Move(Place.Old, Place.Game); }
            catch (Exception error) { Log.Write(error.Message); }
        }

        /// A virus scanner may still be reading what was just written, so a move gets a few seconds.
        static void Move(string from, string to)
        {
            for (int turn = 1; ; turn++)
            {
                try { Directory.Move(from, to); return; }
                catch (Exception error)
                {
                    if (!(error is IOException || error is UnauthorizedAccessException) || turn >= 15) throw;
                    Thread.Sleep(300);
                }
            }
        }

        static void Delete(string folder)
        {
            for (int turn = 1; Directory.Exists(folder); turn++)
            {
                try { Directory.Delete(folder, true); }
                catch (Exception error)
                {
                    if (!(error is IOException || error is UnauthorizedAccessException)) throw;
                    if (turn >= 10) { Log.Write("could not delete " + folder + ": " + error.Message); return; }
                    Thread.Sleep(300);
                }
            }
        }

        static bool IsInUse(string path)
        {
            if (!File.Exists(path)) return false;
            try { using (File.Open(path, FileMode.Open, FileAccess.ReadWrite, FileShare.None)) return false; }
            catch (Exception) { return true; }
        }

        /// The copy that starts the game from now on, its two shortcuts, and the entry under the installed apps.
        static void Settle(string version)
        {
            if (_isFromOutside)
            {
                // Byte by byte: a copied file would keep the mark of a download, and Windows would warn at every start.
                byte[] self = File.ReadAllBytes(Application.ExecutablePath);
                if (!File.Exists(Place.Launcher) || !File.ReadAllBytes(Place.Launcher).SequenceEqual(self)) File.WriteAllBytes(Place.Launcher, self);
                foreach (string path in Place.Shortcuts)
                {
                    try { Shortcut.Make(path, Place.Launcher, "Pilim MOBA"); }
                    catch (Exception error) { Log.Write("shortcut " + path + ": " + error.Message); }
                }
            }
            try
            {
                using (RegistryKey key = Registry.CurrentUser.CreateSubKey(Place.Entry))
                {
                    key.SetValue("DisplayName", "Pilim MOBA");
                    key.SetValue("DisplayVersion", version);
                    key.SetValue("Publisher", "Pilim MOBA");
                    key.SetValue("DisplayIcon", Place.Launcher);
                    key.SetValue("InstallLocation", Place.Home);
                    key.SetValue("UninstallString", "\"" + Place.Launcher + "\" --uninstall");
                    key.SetValue("URLInfoAbout", Net.Repo);
                    key.SetValue("NoModify", 1, RegistryValueKind.DWord);
                    key.SetValue("NoRepair", 1, RegistryValueKind.DWord);
                    long size = new DirectoryInfo(Place.Game).GetFiles("*", SearchOption.AllDirectories).Sum(one => one.Length);
                    key.SetValue("EstimatedSize", (int)(size / 1024), RegistryValueKind.DWord);
                }
            }
            catch (Exception error) { Log.Write("entry: " + error.Message); }
        }

        static void StartGame()
        {
            Now = new State(Step.Working, Say.Starting, "", 1, false);
            Log.Write("starting " + Place.Installed);
            Result = 0;
            if (Options.Test != "" && Options.Start == "") Thread.Sleep(1200);
            else
            {
                using (Process game = Process.Start(new ProcessStartInfo(Place.Exe, Options.Start) { WorkingDirectory = Place.Game, UseShellExecute = false }))
                {
                    // The picture stays until the game has a window of its own.
                    for (int turn = 0; turn < 100 && !game.HasExited; turn++)
                    {
                        Thread.Sleep(120);
                        game.Refresh();
                        if (game.MainWindowHandle != IntPtr.Zero) break;
                    }
                }
            }
            Now = new State(Step.Done, Say.Starting, "", 1, false);
        }

        /// Takes away what Settle and Swap have made, and nothing else.
        static void Remove()
        {
            if (IsInUse(Place.Exe)) throw new Refusal(Say.IsOpen);
            foreach (string folder in new[] { Place.Fresh, Place.Old, Place.Game }) Delete(folder);
            foreach (string file in Place.Shortcuts.Concat(new[] { Place.Part, Place.Log })) File.Delete(file);
            Registry.CurrentUser.DeleteSubKeyTree(Place.Entry, false);
            // A program cannot delete itself while it runs, but it can move out of its folder.
            string away = Path.Combine(Path.GetTempPath(), "PilimMoba-removed-" + Process.GetCurrentProcess().Id + ".exe");
            if (_isFromOutside) File.Delete(Place.Launcher);
            else File.Move(Place.Launcher, away);
            if (Directory.Exists(Place.Home) && !Directory.EnumerateFileSystemEntries(Place.Home).Any()) Directory.Delete(Place.Home);
            Now = new State(Step.Working, Say.Removed, "", 1, false);
            Thread.Sleep(1500);
            Now = new State(Step.Done, Say.Removed, "", 1, false);
        }
    }

    /// The usual way through a script object loses names it cannot spell, such as a Hebrew user name on an English Windows.
    static class Shortcut
    {
        [ComImport, Guid("00021401-0000-0000-C000-000000000046")]
        class ShellLink { }

        [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("000214F9-0000-0000-C000-000000000046")]
        interface IShellLink
        {
            void GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder path, int size, IntPtr data, int flags);
            void GetIDList(out IntPtr list);
            void SetIDList(IntPtr list);
            void GetDescription([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder text, int size);
            void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string text);
            void GetWorkingDirectory([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder path, int size);
            void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string path);
            void GetArguments([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder text, int size);
            void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string text);
            void GetHotkey(out short key);
            void SetHotkey(short key);
            void GetShowCmd(out int how);
            void SetShowCmd(int how);
            void GetIconLocation([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder path, int size, out int index);
            void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string path, int index);
            void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string path, int reserved);
            void Resolve(IntPtr window, int flags);
            void SetPath([MarshalAs(UnmanagedType.LPWStr)] string path);
        }

        public static void Make(string path, string target, string description)
        {
            Directory.CreateDirectory(Path.GetDirectoryName(path));
            var link = (IShellLink)new ShellLink();
            link.SetPath(target);
            link.SetWorkingDirectory(Path.GetDirectoryName(target));
            link.SetIconLocation(target, 0);
            link.SetDescription(description);
            ((System.Runtime.InteropServices.ComTypes.IPersistFile)link).Save(path, true);
        }
    }

    // --- The window ----------------------------------------------------------------------------------------------------

    sealed class Window : Form
    {
        readonly float _scale;
        readonly Bitmap _back;
        readonly Pressable _main, _other, _close, _hide;
        readonly System.Windows.Forms.Timer _beat = new System.Windows.Forms.Timer { Interval = 33 };
        readonly Stopwatch _clock = Stopwatch.StartNew();
        State _shown;
        double _bar;

        public Window()
        {
            using (Graphics g = CreateGraphics()) _scale = g.DpiX / 96f;
            Text = "Pilim MOBA";
            Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
            FormBorderStyle = FormBorderStyle.None;
            AutoScaleMode = AutoScaleMode.None;
            ClientSize = new Size(Px(960), Px(540));
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Color.FromArgb(10, 18, 34);
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer, true);
            _back = new Bitmap(ClientSize.Width, ClientSize.Height);
            using (Stream art = Assembly.GetExecutingAssembly().GetManifestResourceStream("art.jpg"))
            using (Image picture = Image.FromStream(art))
            using (Graphics g = Graphics.FromImage(_back))
            {
                g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                g.DrawImage(picture, new Rectangle(Point.Empty, _back.Size));
            }
            _main = Add(new Pressable(_back, Look.Gold, _scale), () => Work.Go());
            _other = Add(new Pressable(_back, Look.Quiet, _scale), () => { if (_shown.Step == Step.Ask) Close(); else Work.PlayOld(); });
            _close = Add(new Pressable(_back, Look.Cross, _scale), Close);
            _hide = Add(new Pressable(_back, Look.Dash, _scale), () => WindowState = FormWindowState.Minimized);
            _close.SetBounds(Px(916), Px(10), Px(34), Px(34));
            _hide.SetBounds(Px(878), Px(10), Px(34), Px(34));
            _close.AccessibleName = "Close";
            _hide.AccessibleName = "Minimize";
            AcceptButton = _main;
            if (Options.Test != "")
            {
                Screen screen = Screen.AllScreens.FirstOrDefault(one => !one.Primary) ?? Screen.PrimaryScreen;
                StartPosition = FormStartPosition.Manual;
                Location = new Point(screen.WorkingArea.X + (screen.WorkingArea.Width - Width) / 2, screen.WorkingArea.Y + (screen.WorkingArea.Height - Height) / 2);
            }
            Work.Begin();
            _beat.Tick += (sender, e) => Beat();
            _beat.Start();
            Beat();
        }

        int Px(double units) { return (int)Math.Round(units * _scale); }

        Pressable Add(Pressable button, Action press)
        {
            button.Click += (sender, e) => press();
            Controls.Add(button);
            return button;
        }

        protected override bool ShowWithoutActivation { get { return Options.Test != ""; } }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams made = base.CreateParams;
                made.Style |= 0x20000;       // A click in the taskbar puts the window away.
                made.ClassStyle |= 0x20000;  // A shadow under it.
                return made;
            }
        }

        [DllImport("dwmapi.dll")]
        static extern int DwmSetWindowAttribute(IntPtr window, int what, ref int value, int size);
        [DllImport("user32.dll")]
        static extern bool ReleaseCapture();
        [DllImport("user32.dll")]
        static extern IntPtr SendMessage(IntPtr window, int message, IntPtr a, IntPtr b);

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            int round = 2;
            try { DwmSetWindowAttribute(Handle, 33, ref round, 4); }  // Round corners, where Windows has them.
            catch (Exception) { }
        }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            base.OnMouseDown(e);
            if (e.Button != MouseButtons.Left) return;
            ReleaseCapture();
            SendMessage(Handle, 0xA1, (IntPtr)2, IntPtr.Zero);  // The whole picture can be dragged like a title bar.
        }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            if (Work.MustNotClose) e.Cancel = true;
            base.OnFormClosing(e);
        }

        void Beat()
        {
            State now = Work.Now;
            bool isOther = _shown == null || _shown.Step != now.Step || _shown.OldIsOffered != now.OldIsOffered;
            bool isMoving = now.Step == Step.Working && (now.Share < 0 || Math.Abs(_bar - now.Share) > 0.001);
            if (!ReferenceEquals(now, _shown) || isMoving) Invalidate(new Rectangle(0, Px(320), Width, Px(220)));
            _shown = now;
            _bar = now.Share < _bar ? Math.Max(now.Share, 0) : _bar + (now.Share - _bar) * 0.25;
            if (isOther) Arrange();
            if (Options.Test != "") Rehearse(isOther);
            if (now.Step == Step.Done) { _beat.Stop(); Close(); }
        }

        void Arrange()
        {
            bool isQuestion = _shown.Step != Step.Working && _shown.Step != Step.Done;
            _main.Text = _shown.Step == Step.Hello ? Say.Install : _shown.Step == Step.Ask ? Say.Remove : Say.Again;
            _other.Text = _shown.Step == Step.Ask ? Say.Cancel : Say.PlayOld;
            bool hasOther = _shown.Step == Step.Ask || _shown.OldIsOffered;  // Not Visible itself: before the window is shown that is false.
            _main.Visible = isQuestion;
            _other.Visible = hasOther;
            if (!isQuestion) _other.SetBounds(Px(355), Px(470), Px(250), Px(40));
            else if (!hasOther) _main.SetBounds(Px(320), Px(404), Px(320), Px(64));
            else
            {
                _main.SetBounds(Px(Say.Hebrew ? 490 : 190), Px(408), Px(280), Px(56));
                _other.SetBounds(Px(Say.Hebrew ? 190 : 490), Px(408), Px(280), Px(56));
            }
            if (isQuestion) _main.Select();
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.DrawImageUnscaled(_back, 0, 0);
            if (_shown == null) return;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
            bool isWorking = _shown.Step == Step.Working || _shown.Step == Step.Done;
            Write(g, _shown.Line, 23, FontStyle.Bold, Color.White, isWorking ? 376 : 356);
            Write(g, _shown.Small, 15, FontStyle.Regular, Color.FromArgb(205, 220, 240), isWorking ? 444 : 496);
            if (!isWorking) return;
            var track = new RectangleF(Px(200), Px(408), Px(560), Px(14));
            using (GraphicsPath path = Round(track, track.Height / 2))
            using (var dark = new SolidBrush(Color.FromArgb(190, 6, 12, 24)))
            using (var rim = new Pen(Color.FromArgb(150, 201, 162, 75), Math.Max(1, _scale)))
            {
                g.FillPath(dark, path);
                g.DrawPath(rim, path);
            }
            RectangleF full = RectangleF.Inflate(track, -Px(3), -Px(3));
            float from = 0, to = (float)_bar;
            if (_shown.Share < 0)
            {
                double beat = _clock.Elapsed.TotalSeconds * 0.7 % 1.0 * 1.3;
                from = (float)Math.Max(0, beat - 0.3);
                to = (float)Math.Min(1, beat);
            }
            if (Say.Hebrew) { float kept = from; from = 1 - to; to = 1 - kept; }
            var fill = new RectangleF(full.X + full.Width * from, full.Y, Math.Max(full.Height, full.Width * (to - from)), full.Height);
            if (fill.Right > full.Right) fill.X = full.Right - fill.Width;
            using (GraphicsPath path = Round(fill, fill.Height / 2))
            using (var gold = new LinearGradientBrush(RectangleF.Inflate(fill, 1, 1), Color.FromArgb(255, 232, 160), Color.FromArgb(214, 150, 48), 90f)) g.FillPath(gold, path);
        }

        void Write(Graphics g, string text, float size, FontStyle style, Color color, float middle)
        {
            if (text == "") return;
            using (var font = new Font("Segoe UI", size * _scale, style, GraphicsUnit.Pixel))
            using (var format = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
            using (var shade = new SolidBrush(Color.FromArgb(170, 4, 8, 18)))
            using (var brush = new SolidBrush(color))
            {
                if (Say.Hebrew) format.FormatFlags |= StringFormatFlags.DirectionRightToLeft;
                var box = new RectangleF(Px(110), Px(middle - 34), Px(740), Px(68));
                box.Offset(0, Px(1.5));
                g.DrawString(text, font, shade, box, format);
                box.Offset(0, -Px(1.5));
                g.DrawString(text, font, brush, box, format);
            }
        }

        public static GraphicsPath Round(RectangleF box, float radius)
        {
            var path = new GraphicsPath();
            float wide = Math.Max(0.1f, Math.Min(radius * 2, Math.Min(box.Width, box.Height)));
            path.AddArc(box.X, box.Y, wide, wide, 180, 90);
            path.AddArc(box.Right - wide, box.Y, wide, wide, 270, 90);
            path.AddArc(box.Right - wide, box.Bottom - wide, wide, wide, 0, 90);
            path.AddArc(box.X, box.Bottom - wide, wide, wide, 90, 90);
            path.CloseFigure();
            return path;
        }

        // --- Tests: the window takes pictures of itself and presses its own buttons ---------------------------------------------

        int _pictures;
        long _since;
        bool _hasPicture, _hasHalf;

        void Rehearse(bool isOther)
        {
            if (isOther) { _since = _clock.ElapsedMilliseconds; _hasPicture = false; }
            long waited = _clock.ElapsedMilliseconds - _since;
            if (waited > 300 && !_hasPicture) { _hasPicture = true; Picture(_shown.Step.ToString().ToLowerInvariant()); }
            if (_shown.Step == Step.Working && _shown.Share > 0.45 && _shown.Small != "" && !_hasHalf) { _hasHalf = true; Picture("half"); }
            if (waited < 900 || _shown.Step == Step.Working) return;
            _since = _clock.ElapsedMilliseconds;
            if (_shown.Step != Step.Failed) _main.PerformClick();
            else if (Options.Then == "again") { Options.Then = ""; _main.PerformClick(); }
            else if (Options.Then == "old") _other.PerformClick();
            else Close();
        }

        void Picture(string name)
        {
            using (var picture = new Bitmap(Width, Height))
            {
                DrawToBitmap(picture, new Rectangle(Point.Empty, picture.Size));
                Directory.CreateDirectory(Options.Test);
                picture.Save(Path.Combine(Options.Test, "picture_" + (++_pictures) + "_" + name + ".png"));
            }
        }
    }

    enum Look { Gold, Quiet, Cross, Dash }

    sealed class Pressable : Button
    {
        readonly Bitmap _back;
        readonly Look _look;
        readonly float _scale;
        bool _isOver, _isDown;

        public Pressable(Bitmap back, Look look, float scale)
        {
            _back = back; _look = look; _scale = scale;
            TabStop = look == Look.Gold || look == Look.Quiet;
            Cursor = Cursors.Hand;
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer, true);
        }

        protected override void OnMouseEnter(EventArgs e) { _isOver = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { _isOver = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseDown(MouseEventArgs e) { _isDown = true; Invalidate(); base.OnMouseDown(e); }
        protected override void OnMouseUp(MouseEventArgs e) { _isDown = false; Invalidate(); base.OnMouseUp(e); }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.DrawImage(_back, ClientRectangle, new Rectangle(Left, Top, Width, Height), GraphicsUnit.Pixel);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
            RectangleF box = RectangleF.Inflate(ClientRectangle, -2 * _scale, -2 * _scale);
            if (_isDown) box.Offset(0, _scale);
            if (_look == Look.Cross || _look == Look.Dash) { Sign(g, box); return; }
            bool isGold = _look == Look.Gold;
            Color top = isGold ? (_isOver ? Color.FromArgb(255, 240, 186) : Color.FromArgb(250, 220, 138)) : Color.FromArgb(_isOver ? 230 : 190, 24, 40, 70);
            Color low = isGold ? (_isOver ? Color.FromArgb(232, 170, 66) : Color.FromArgb(206, 143, 44)) : Color.FromArgb(_isOver ? 230 : 190, 12, 22, 42);
            using (GraphicsPath path = Window.Round(box, 10 * _scale))
            using (var fill = new LinearGradientBrush(RectangleF.Inflate(box, 1, 1), top, low, 90f))
            using (var rim = new Pen(isGold ? Color.FromArgb(255, 246, 214) : Color.FromArgb(170, 201, 162, 75), 1.5f * _scale))
            {
                g.FillPath(fill, path);
                g.DrawPath(rim, path);
            }
            if (Focused && ShowFocusCues)
                using (GraphicsPath path = Window.Round(RectangleF.Inflate(box, -4 * _scale, -4 * _scale), 7 * _scale))
                using (var ring = new Pen(isGold ? Color.FromArgb(120, 60, 34, 4) : Color.FromArgb(160, 255, 255, 255), _scale)) g.DrawPath(ring, path);
            float size = (isGold ? Height > 60 * _scale ? 23 : 19 : Height > 50 * _scale ? 17 : 15) * _scale;
            using (var font = new Font("Segoe UI", size, isGold ? FontStyle.Bold : FontStyle.Regular, GraphicsUnit.Pixel))
            using (var ink = new SolidBrush(isGold ? Color.FromArgb(48, 28, 4) : Color.FromArgb(232, 238, 248)))
            using (var format = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
            {
                if (Say.Hebrew) format.FormatFlags |= StringFormatFlags.DirectionRightToLeft;
                g.DrawString(Text, font, ink, box, format);
            }
        }

        void Sign(Graphics g, RectangleF box)
        {
            if (_isOver)
                using (GraphicsPath path = Window.Round(box, 8 * _scale))
                using (var fill = new SolidBrush(_look == Look.Cross ? Color.FromArgb(200, 178, 48, 48) : Color.FromArgb(110, 255, 255, 255))) g.FillPath(fill, path);
            float x = box.X + box.Width / 2, y = box.Y + box.Height / 2, r = 5.5f * _scale;
            using (var pen = new Pen(Color.FromArgb(235, 255, 255, 255), 1.8f * _scale) { StartCap = LineCap.Round, EndCap = LineCap.Round })
            {
                if (_look == Look.Dash) { g.DrawLine(pen, x - r, y, x + r, y); return; }
                g.DrawLine(pen, x - r, y - r, x + r, y + r);
                g.DrawLine(pen, x - r, y + r, x + r, y - r);
            }
        }
    }
}
