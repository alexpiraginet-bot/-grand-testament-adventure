// Optional local worker, never downloaded or bundled. Protocol: tools/local-render.mjs.
// No URLs, arguments, paths or process names are supplied by the web page.
using System;
using System.Diagnostics;
using System.IO;
using System.Security.Cryptography;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;

namespace Cafarnaum
{
    internal sealed class LocalFrames : IDisposable
    {
        private readonly int Width, Height;
        internal readonly int Channel, Capacity;
        private const string WorkerDigest = "a18116a1115aaf902ae5f2bf2449b4d427f9e52bd6c1db0759acd38da993003b";
        private const string PackageDigest = "6f0590d81677484f4ecdfaa5c44fc2a0e1a3835d33eefc59d656e6c3bcf35f6a";
        private readonly string root;
        private readonly Action<string> log;
        private readonly object lifetime = new object();
        private byte[] packet;
        private byte[] staged;
        private IntPtr stagedSlot;
        private Process child;
        private Stream input, output;
        private volatile bool closed;
        private uint sequence;
        private bool busy;

        internal LocalFrames(string directory, Action<string> diagnostic, int height)
        {
            if (height != 720 && height != 1080 && height != 1440)
                throw new ArgumentOutOfRangeException("height");
            Height = height;
            Width = Height * 16 / 9;
            Channel = Width * Height * 4;
            Capacity = 16 + 2 * Channel;
            packet = new byte[Capacity];
            root = directory;
            log = diagnostic;
        }

        private static void Check(FileStream file, string digest)
        {
            using (SHA256 hash = SHA256.Create())
            {
                string actual = BitConverter.ToString(hash.ComputeHash(file)).Replace("-", "");
                if (!String.Equals(actual, digest, StringComparison.OrdinalIgnoreCase))
                    throw new InvalidDataException("Assinatura dos arquivos locais divergente.");
            }
        }

        private static void ReadExactly(Stream source, byte[] data, int offset, int size)
        {
            while (size > 0)
            {
                int count = source.Read(data, offset, size);
                if (count <= 0) throw new EndOfStreamException();
                size -= count;
                offset += count;
            }
        }

        private void Start()
        {
            string exe = Path.Combine(root, "Motor", "LimiarNeural.exe");
            string archive = Path.Combine(root, "Producao", "Entrada", "VE3.zip");
            // Hold both read handles until the worker has consumed its startup data.
            using (FileStream binary = File.OpenRead(exe))
            using (FileStream zip = File.OpenRead(archive))
            {
                Check(binary, WorkerDigest);
                Check(zip, PackageDigest);
                lock (lifetime)
                {
                    if (closed) throw new ObjectDisposedException("LocalFrames");
                    child = Process.Start(new ProcessStartInfo(exe, Height == 1440 ? "--1440" : Height == 1080 ? "--1080" : "") {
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
                ReadExactly(output, packet, 0, 12);
                if (BitConverter.ToUInt32(packet, 0) != 0x354b4f4c ||
                    BitConverter.ToInt32(packet, 4) != Width || BitConverter.ToInt32(packet, 8) != Height)
                    throw new InvalidDataException("O módulo devolveu outra resolução.");
            }
        }

        private double ProcessFrame()
        {
            if (child == null) Start();
            var watch = Stopwatch.StartNew();
            input.Write(packet, 15, 1 + 2 * Channel);
            input.Flush();
            ReadExactly(output, packet, 0, 16);
            if (BitConverter.ToUInt32(packet, 0) != 0x4e525831 ||
                BitConverter.ToUInt32(packet, 4) != sequence++)
                throw new InvalidDataException("Resposta fora de ordem.");
            // Preserve the actual status and duration, including an unverified warm-up.
            ReadExactly(output, packet, 16, Channel);
            return watch.Elapsed.TotalMilliseconds;
        }

        private static void ObserveFailure(Task pending)
        {
            pending.ContinueWith(t => t.Exception.Handle(error => true), TaskContinuationOptions.OnlyOnFaulted);
        }

        // Access the WebView2 mapping only on the UI thread. Only the private packet
        // goes to the background thread, so reloading cannot unmap it under the worker.
        internal void Preload(IntPtr shared)
        {
            lock (lifetime)
            {
                if (closed || shared == IntPtr.Zero) throw new ObjectDisposedException("LocalFrames");
                if (staged == null) staged = new byte[Capacity];
                Marshal.Copy(IntPtr.Add(shared, 16), staged, 16, 2 * Channel);
                stagedSlot = shared;
            }
        }

        internal async Task<double> RenderAsync(IntPtr shared, byte flag, byte[] evidence = null, bool useStaged = false)
        {
            if (closed || busy || (flag != 2 && flag != 3))
                throw new InvalidOperationException("Pedido de quadro inválido.");
            busy = true;
            try
            {
                lock (lifetime)
                {
                    if (closed || shared == IntPtr.Zero) throw new ObjectDisposedException("LocalFrames");
                    // A normal submission invalidates any reserved input.
                    // Never swap a packet while a prior worker job is active.
                    if (useStaged && stagedSlot == shared && staged != null)
                    {
                        byte[] previous = packet;
                        packet = staged;
                        staged = previous;
                    }
                    else Marshal.Copy(IntPtr.Add(shared, 16), packet, 16, 2 * Channel);
                    stagedSlot = IntPtr.Zero;
                }
                packet[15] = flag;
                if (evidence != null) Buffer.BlockCopy(packet, 16, evidence, 0, Channel);
                double ms;
                using (var cancel = new CancellationTokenSource())
                {
                    Task expiry = Task.Delay(child == null ? 95000 : 30000, cancel.Token);
                    Task<double> frame = Task.Run((Func<double>)ProcessFrame);
                    if (await Task.WhenAny(frame, expiry) != frame)
                    {
                        Dispose();
                        // Observe the resulting interruption after the pipe closes.
                        ObserveFailure(frame);
                        throw new TimeoutException("Tempo do módulo local esgotado.");
                    }
                    cancel.Cancel();
                    ms = await frame;
                }
                lock (lifetime)
                {
                    // ReleaseFrames closes the session before disposing its mapping.
                    if (closed) throw new ObjectDisposedException("LocalFrames");
                    Marshal.Copy(packet, 0, shared, 16 + Channel);
                }
                return ms;
            }
            finally { busy = false; }
        }

        // A --probe caller can copy the exact accepted response before the next
        // command overwrites the packet. The status comes from the worker.
        internal byte[] AcceptedResponse()
        {
            if (closed || busy || BitConverter.ToUInt32(packet, 8) != 1) return null;
            var reply = new byte[16 + Channel];
            Buffer.BlockCopy(packet, 0, reply, 0, reply.Length);
            return reply;
        }

        public void Dispose()
        {
            Process worker;
            lock (lifetime)
            {
                if (closed) return;
                closed = true;
                worker = child;
            }
            if (worker == null) return;
            try
            {
                if (!busy && !worker.HasExited)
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
                try { if (!worker.HasExited) worker.Kill(); }
                catch (InvalidOperationException) { }
                catch (System.ComponentModel.Win32Exception) { }
                worker.Dispose();
            }
        }
    }
}
