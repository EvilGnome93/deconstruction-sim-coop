// DS Co-op Relay: the network half of the Deconstruction Simulator co-op mod.
//
// UE4SS Lua has no sockets, so the mod talks to this helper through two text files in its folder:
//   net_outbox.txt  the mod appends one line per thing the local player breaks; we send each new line
//   net_inbox.txt   we append every line the other players send; the mod reads and applies it
// Players meet in a Steam lobby (friends only) and the lines travel over Steam's P2P network,
// relayed by Steam, so nobody has to open ports or share an IP address.
using System.Diagnostics;
using System.Text;
using Steamworks;
using Steamworks.Data;

namespace DSCoopRelay;

internal static class Program
{
    const string Version = "1";
    const uint GameAppId = 2487150; // Deconstruction Simulator on Steam
    const string GameProcess = "DeconstructionSim-Win64-Shipping";
    const string LobbyKey = "dscoop";

    static string modDir = "";
    static string outboxPath = "";
    static string inboxPath = "";
    static string logPath = "";
    static Lobby? lobby;
    static volatile bool quit;
    static readonly object logLock = new();

    static int Main(string[] args)
    {
        Console.Title = "DS Co-op Relay";
        Console.OutputEncoding = Encoding.UTF8;
        logPath = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "relay_log.txt");
        File.WriteAllText(logPath, "");
        try
        {
            return Run(args).GetAwaiter().GetResult();
        }
        catch (Exception e)
        {
            Log("Something went wrong: " + e);
            return Finish(1);
        }
    }

    static async Task<int> Run(string[] args)
    {
        Log($"DS Co-op Relay v{Version}");
        uint appId = GameAppId;
        string? mode = null, code = null;
        for (int i = 0; i < args.Length; i++)
        {
            string a = args[i].ToLowerInvariant();
            if (a == "--appid" && i + 1 < args.Length) appId = uint.Parse(args[++i]);
            else if (a == "--mod" && i + 1 < args.Length) modDir = args[++i];
            else if (a == "host" || a == "join") mode = a;
            else if (mode == "join" && code == null) code = args[i];
        }

        if (modDir == "") modDir = FindModDir() ?? "";
        if (modDir == "" || !File.Exists(Path.Combine(modDir, "Scripts", "main.lua")))
        {
            Log("I can't find the DSCoopProbe mod folder.");
            Log("Put this program in ...\\ue4ss\\Mods\\DSCoopProbe\\relay\\ and start it again.");
            return Finish(1);
        }
        outboxPath = Path.Combine(modDir, "net_outbox.txt");
        inboxPath = Path.Combine(modDir, "net_inbox.txt");
        Log("Mod folder: " + modDir);

        // Steam would treat us as the running game: if we started first, Steam could refuse to launch the real game.
        if (Process.GetProcessesByName(GameProcess).Length == 0)
        {
            Log("Waiting for the game. Start Deconstruction Simulator, this window continues by itself...");
            while (Process.GetProcessesByName(GameProcess).Length == 0) await Task.Delay(1000);
            await Task.Delay(3000);
        }

        try
        {
            SteamClient.Init(appId, true);
        }
        catch (Exception e)
        {
            Log("Steam did not start: " + e.Message);
            Log("Is Steam running and are you logged in?");
            return Finish(1);
        }
        Log($"Steam OK, you are {SteamClient.Name}");
        Console.CancelKeyPress += (_, e) => { e.Cancel = true; quit = true; };

        SteamNetworking.AllowP2PPacketRelay(true);
        SteamNetworking.OnP2PSessionRequest = id =>
        {
            if (IsMember(id)) SteamNetworking.AcceptP2PSessionWithUser(id);
            else Log($"Ignored a connection from {id} (not in our lobby)");
        };
        SteamNetworking.OnP2PConnectionFailed = (id, err) => Log($"Connection to {NameOf(id)} failed: {err}");
        SteamMatchmaking.OnLobbyMemberJoined += (l, f) => { Log($"{f.Name} joined"); Send(f.Id, Hello()); };
        SteamMatchmaking.OnLobbyMemberLeave += (l, f) => Log($"{f.Name} left");
        SteamMatchmaking.OnLobbyMemberDisconnected += (l, f) => Log($"{f.Name} lost connection");

        if (mode == null)
        {
            Console.WriteLine();
            Console.WriteLine("  1 = Host (you load your save, friends join you)");
            Console.WriteLine("  2 = Join a friend");
            Console.Write("Type 1 or 2 and press Enter: ");
            mode = (Console.ReadLine() ?? "").Trim() == "2" ? "join" : "host";
        }

        bool ok = mode == "host" ? await Host() : await Join(code);
        if (!ok) return Finish(1);

        foreach (var f in Others()) Send(f.Id, Hello());
        Log("Relay running. Keep this window open while you play. Press Q to stop.");
        RelayLoop();
        lobby?.Leave();
        return Finish(0);
    }

    static async Task<bool> Host()
    {
        Lobby? made = await SteamMatchmaking.CreateLobbyAsync(4);
        if (made == null)
        {
            Log("Steam could not make a lobby.");
            return false;
        }
        var l = made.Value;
        l.SetFriendsOnly();
        l.SetJoinable(true);
        l.SetData(LobbyKey, Version);
        lobby = l;
        Log("Lobby is open. Your friend starts this program and picks 2 (Join).");
        Log($"If their program can't find you, give them this join code: {l.Id.Value}");
        return true;
    }

    static async Task<bool> Join(string? code)
    {
        ulong id = 0;
        if (string.IsNullOrWhiteSpace(code))
        {
            Log("Looking for a friend who is hosting...");
            var hosts = new List<(Friend friend, Lobby lobby)>();
            foreach (var f in SteamFriends.GetFriends())
            {
                if (!f.IsPlayingThisGame) continue;
                var info = f.GameInfo;
                if (info?.Lobby is Lobby fl && fl.Id.Value != 0) hosts.Add((f, fl));
            }
            if (hosts.Count == 1)
            {
                id = hosts[0].lobby.Id.Value;
                Log($"Found {hosts[0].friend.Name}");
            }
            else if (hosts.Count > 1)
            {
                for (int i = 0; i < hosts.Count; i++) Console.WriteLine($"  {i + 1} = {hosts[i].friend.Name}");
                Console.Write("Who do you want to join? Type the number and press Enter: ");
                int.TryParse(Console.ReadLine(), out int pick);
                id = hosts[Math.Max(0, Math.Min(hosts.Count - 1, pick - 1))].lobby.Id.Value;
            }
            else
            {
                Console.Write("No hosting friend found. Type the join code from your friend and press Enter: ");
                code = Console.ReadLine();
            }
        }
        if (id == 0 && !ulong.TryParse((code ?? "").Trim(), out id))
        {
            Log("That is not a valid join code.");
            return false;
        }

        Lobby? joined = await SteamMatchmaking.JoinLobbyAsync(id);
        if (joined == null)
        {
            Log("Could not join that lobby. Is your friend's relay still running?");
            return false;
        }
        lobby = joined.Value;
        string theirVersion = lobby.Value.GetData(LobbyKey);
        if (theirVersion == "") Log("Warning: this lobby was not made by DS Co-op Relay.");
        else if (theirVersion != Version) Log($"Warning: the host has relay v{theirVersion}, you have v{Version}. Use the same version.");
        Log($"Joined the lobby of {lobby.Value.Owner.Name}");
        return true;
    }

    static void RelayLoop()
    {
        File.WriteAllText(inboxPath, "");
        long outPos = File.Exists(outboxPath) ? new FileInfo(outboxPath).Length : 0; // skip what is already there
        var pending = new StringBuilder();
        int sent = 0, got = 0;
        var lastStatus = DateTime.Now;

        while (!quit)
        {
            if (Console.KeyAvailable && Console.ReadKey(true).Key == ConsoleKey.Q) break;

            // outgoing: new complete lines of the outbox
            foreach (string line in ReadNewLines(outboxPath, ref outPos, pending))
            {
                var others = Others().ToList();
                foreach (var f in others) Send(f.Id, line);
                sent++;
                Log(others.Count > 0 ? "sent " + Short(line) : "nobody to send to yet: " + Short(line));
            }

            // incoming
            while (SteamNetworking.IsP2PPacketAvailable())
            {
                var packet = SteamNetworking.ReadP2PPacket();
                if (packet == null) break;
                string text = Encoding.UTF8.GetString(packet.Value.Data);
                if (text.StartsWith("H\t"))
                {
                    var parts = text.Split('\t');
                    Log($"Connected with {NameOf(packet.Value.SteamId)}" + (parts.Length > 2 && parts[2] != Version ? $" (they have relay v{parts[2]}, you have v{Version}!)" : ""));
                    continue;
                }
                if (!IsMember(packet.Value.SteamId)) continue;
                AppendInbox(text + "\n");
                got++;
                Log($"got  {Short(text)}  (from {NameOf(packet.Value.SteamId)})");
            }

            if ((DateTime.Now - lastStatus).TotalSeconds > 60)
            {
                lastStatus = DateTime.Now;
                Log($"status: {Others().Count()} other player(s) in lobby, {sent} sent, {got} received");
            }
            Thread.Sleep(30);
        }
    }

    static IEnumerable<string> ReadNewLines(string path, ref long pos, StringBuilder pending)
    {
        var lines = new List<string>();
        if (!File.Exists(path)) return lines;
        try
        {
            using var fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            if (fs.Length < pos) { pos = 0; pending.Clear(); } // the mod started over (game restarted)
            if (fs.Length == pos) return lines;
            fs.Seek(pos, SeekOrigin.Begin);
            var buf = new byte[fs.Length - pos];
            int n = fs.Read(buf, 0, buf.Length);
            pos += n;
            pending.Append(Encoding.UTF8.GetString(buf, 0, n));
        }
        catch (IOException)
        {
            return lines; // the mod is writing right now, try again next round
        }
        string all = pending.ToString();
        int last = all.LastIndexOf('\n');
        if (last < 0) return lines;
        foreach (string l in all.Substring(0, last).Split('\n'))
        {
            string t = l.TrimEnd('\r');
            if (t != "") lines.Add(t);
        }
        pending.Remove(0, last + 1);
        return lines;
    }

    static void AppendInbox(string text)
    {
        var bytes = Encoding.UTF8.GetBytes(text);
        for (int attempt = 0; attempt < 20; attempt++)
        {
            try
            {
                using var fs = new FileStream(inboxPath, FileMode.Append, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete);
                fs.Write(bytes, 0, bytes.Length);
                return;
            }
            catch (IOException)
            {
                Thread.Sleep(10);
            }
        }
        Log("Could not write to net_inbox.txt, one event lost: " + Short(text));
    }

    static string Hello() => $"H\t{SteamClient.Name}\t{Version}";

    static void Send(SteamId to, string line)
    {
        var data = Encoding.UTF8.GetBytes(line);
        if (!SteamNetworking.SendP2PPacket(to, data, data.Length, 0, P2PSend.Reliable))
            Log($"Steam refused to send to {NameOf(to)}");
    }

    static IEnumerable<Friend> Others() =>
        lobby == null ? Enumerable.Empty<Friend>() : lobby.Value.Members.Where(f => f.Id != SteamClient.SteamId);

    static bool IsMember(SteamId id) => lobby != null && lobby.Value.Members.Any(f => f.Id == id);

    static string NameOf(SteamId id) => new Friend(id).Name ?? id.ToString();

    static string Short(string line) => line.Replace('\t', ' ');

    static string? FindModDir()
    {
        var dir = new DirectoryInfo(AppDomain.CurrentDomain.BaseDirectory);
        for (int i = 0; i < 3 && dir != null; i++, dir = dir.Parent)
            if (File.Exists(Path.Combine(dir.FullName, "Scripts", "main.lua"))) return dir.FullName;
        return null;
    }

    static int Finish(int code)
    {
        try { if (SteamClient.IsValid) SteamClient.Shutdown(); } catch { }
        Log(code == 0 ? "Stopped." : "Stopped with a problem, see above.");
        Console.WriteLine("Press Enter to close this window.");
        Console.ReadLine();
        return code;
    }

    static void Log(string msg)
    {
        string line = $"{DateTime.Now:HH:mm:ss} {msg}";
        lock (logLock)
        {
            Console.WriteLine(line);
            try { File.AppendAllText(logPath, line + Environment.NewLine); } catch { }
        }
    }
}
