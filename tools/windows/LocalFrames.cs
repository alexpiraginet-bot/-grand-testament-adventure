// Optional local worker, never downloaded or bundled. Source: neural/host.cpp.
// No URLs, arguments, paths or process names are supplied by the web page.
using System;
using System.Diagnostics;
using System.IO;
using System.IO.MemoryMappedFiles;
using System.Security.Cryptography;
using System.Threading;
using System.Threading.Tasks;

namespace Cafarnaum
{
    internal sealed class LocalFrames : IDisposable
    {
        internal const string Folder = "Direto";
        internal const string WorkerName = "nvngx.dll";
        internal const string ModuleName = "nvngx_dlssnr.dll";
        // NVIDIA-signed 310.9.16, the only module this build accepts.
        private const string ModuleDigest = "2bc19bc09a7b89dd44f73e2ac0108fcc586e2154bdd0830f242f4f040e28789f";
        // Model B is NVIDIA's faster network and its own default.
        private const int Preset = 2;

        private readonly int Width, Height;
        internal readonly int Channel, Capacity;
        private readonly string root;
        private readonly Action<string> log;
        private readonly object lifetime = new object();
        private readonly byte[] head = new byte[16];
        private MemoryMappedFile file;
        private MemoryMappedViewAccessor view;
        private unsafe byte* map;
        private FileStream module;
        private Process child;
        private Stream input, output;
        private volatile bool closed, started;
        private uint sequence;
        private int slot, waiting;
        private Task<double> last = Task.FromResult(0.0);

        internal static bool Installed(string neural)
        {
            string folder = Path.Combine(neural, Folder);
            return File.Exists(Path.Combine(folder, WorkerName)) && File.Exists(Path.Combine(folder, ModuleName));
        }

        internal LocalFrames(string directory, Action<string> diagnostic, int height)
        {
            if (height != 720 && height != 1080 && height != 1440)
                throw new ArgumentOutOfRangeException("height");
            Height = height;
            Width = Height * 16 / 9;
            Channel = Width * Height * 4;
            Capacity = 16 + 2 * Channel;
            root = Path.Combine(directory, Folder);
            log = diagnostic;
        }

        private static void ReadExactly(Stream source, byte[] data, int size)
        {
            for (int offset = 0; offset < size;)
            {
                int count = source.Read(data, offset, size - offset);
                if (count <= 0) throw new EndOfStreamException();
                offset += count;
            }
        }

        private void Start()
        {
            // Keep the verified module open without write sharing while in use.
            module = new FileStream(Path.Combine(root, ModuleName), FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 20);
            using (SHA256 hash = SHA256.Create())
            {
                string actual = BitConverter.ToString(hash.ComputeHash(module)).Replace("-", "");
                if (!String.Equals(actual, ModuleDigest, StringComparison.OrdinalIgnoreCase))
                    throw new InvalidDataException("Assinatura dos arquivos locais divergente.");
            }
            string name = "Cafarnaum.NR." + Guid.NewGuid().ToString("N");
            lock (lifetime)
            {
                if (closed) throw new ObjectDisposedException("LocalFrames");
                child = Process.Start(new ProcessStartInfo(Path.Combine(root, WorkerName),
                    "--serve . " + Width + " " + Height + " " + Preset + " " + Memory(name)) {
                    WorkingDirectory = root, CreateNoWindow = true, UseShellExecute = false,
                    RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true
                });
                child.ErrorDataReceived += (sender, e) => {
                    if (log != null && e.Data != null) log("worker " + e.Data);
                };
                child.BeginErrorReadLine();
                input = child.StandardInput.BaseStream;
                output = child.StandardOutput.BaseStream;
            }
            ReadExactly(output, head, 12);
            if (BitConverter.ToUInt32(head, 0) != 0x354b4f4c ||
                BitConverter.ToInt32(head, 4) != Width || BitConverter.ToInt32(head, 8) != Height)
                throw new InvalidDataException("O módulo devolveu outra resolução.");
        }

        private unsafe string Memory(string name)
        {
            file = MemoryMappedFile.CreateNew(name, 6L * Channel);
            view = file.CreateViewAccessor();
            view.SafeMemoryMappedViewHandle.AcquirePointer(ref map);
            return name;
        }

        private unsafe void Send(IntPtr shared, byte flag, int target)
        {
            lock (lifetime)
            {
                if (closed) throw new ObjectDisposedException("LocalFrames");
                Buffer.MemoryCopy((byte*)shared + 16, map + 2L * target * Channel, 2L * Channel, 2L * Channel);
                input.WriteByte((byte)(flag | (target << 2)));
                input.Flush();
            }
        }

        private unsafe void ReadReply(IntPtr shared, int target)
        {
            ReadExactly(output, head, 16);
            if (BitConverter.ToUInt32(head, 0) != 0x4e525831 || BitConverter.ToUInt32(head, 4) != sequence++)
                throw new InvalidDataException("Resposta fora de ordem.");
            lock (lifetime)
            {
                // ReleaseFrames closes the session before disposing its mapping.
                if (closed) throw new ObjectDisposedException("LocalFrames");
                System.Runtime.InteropServices.Marshal.Copy(head, 0, shared, 16);
                Buffer.MemoryCopy(map + (4L + target) * Channel, (byte*)shared + 16, Channel, Channel);
            }
        }

        // UI thread only. Two images may be on their way: the first one starts
        // the worker, later ones are handed over at once. Replies keep the order.
        internal async Task<double> RenderAsync(IntPtr shared, byte flag)
        {
            if (closed || waiting >= 2 || shared == IntPtr.Zero || (flag != 2 && flag != 3))
                throw new InvalidOperationException("Pedido de quadro inválido.");
            waiting++;
            try
            {
                var watch = Stopwatch.StartNew();
                int target = slot;
                slot = 1 - slot;
                bool cold = !started;
                if (!cold) Send(shared, flag, target);
                Task<double> before = last;
                Task<double> frame = last = Task.Run(async () => {
                    await before;
                    if (cold)
                    {
                        if (child == null) Start();
                        started = true;
                        Send(shared, flag, target);
                    }
                    ReadReply(shared, target);
                    return watch.Elapsed.TotalMilliseconds;
                });
                using (var cancel = new CancellationTokenSource())
                {
                    Task expiry = Task.Delay(cold ? 95000 : 30000, cancel.Token);
                    if (await Task.WhenAny(frame, expiry) != frame)
                    {
                        Dispose();
                        // Observe the resulting interruption after the pipe closes.
                        var ignored = frame.ContinueWith(t => t.Exception.Handle(error => true), TaskContinuationOptions.OnlyOnFaulted);
                        throw new TimeoutException("Tempo do módulo local esgotado.");
                    }
                    cancel.Cancel();
                    return await frame;
                }
            }
            finally { waiting--; }
        }

        public unsafe void Dispose()
        {
            Process worker;
            lock (lifetime)
            {
                if (closed) return;
                closed = true;
                worker = child;
                if (map != null) { view.SafeMemoryMappedViewHandle.ReleasePointer(); map = null; }
                if (view != null) view.Dispose();
                if (file != null) file.Dispose();
            }
            try
            {
                if (worker != null && waiting == 0 && !worker.HasExited)
                {
                    input.WriteByte(255);
                    input.Flush();
                    input.Close();
                    if (worker.WaitForExit(1500)) return;
                }
            }
            catch (Exception) { /* A closed pipe is also a reason to check this child. */ }
            finally
            {
                if (worker != null)
                {
                    try { if (!worker.HasExited) worker.Kill(); }
                    catch (InvalidOperationException) { }
                    catch (System.ComponentModel.Win32Exception) { }
                    worker.Dispose();
                }
                if (module != null) module.Dispose();
            }
        }
    }
}
