# Setup.ps1 - save NinjaTrader login credentials to Windows Credential Manager,
# install the scripts to Documents\NT-Autologin and create the shortcuts.
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File Setup.ps1          (install, or update credentials)
#   powershell -NoProfile -ExecutionPolicy Bypass -File Setup.ps1 -Remove  (delete credentials and shortcuts)
#
# Install step (runs after the credentials are saved):
#   - Moves Setup.bat, Setup.ps1, Login.bat and Login.ps1 from this folder to
#     <Documents>\NT-Autologin. If a move fails, the file is copied and the original deleted.
#     If Parallels has redirected Documents to the Mac (\\Mac\Home\Documents or a network
#     drive), the local C:\Users\<you>\Documents is used instead.
#   - Optionally builds "NinjaTrader Auto Login.exe" in that folder (a checkbox, ticked
#     automatically when Windows runs in Parallels). It is a tiny launcher that starts
#     Login.ps1 without a console window; its source is saved next to it as a .cs file, and
#     it is compiled with the C# compiler that comes with Windows (nothing is downloaded).
#     Parallels makes one Mac app per program file and skips shortcuts to programs it
#     already lists (such as powershell.exe), so the launcher is what makes the shortcut
#     show up as an app on the Mac. Regular Windows PCs don't need it.
#   - Creates "NinjaTrader Auto Login" on the Desktop and in the Start Menu, pointing at the
#     launcher if built, otherwise at PowerShell running Login.ps1.
#   - Gives the launcher and shortcuts their own icon, "NinjaTrader Auto Login.ico": NinjaTrader's
#     icon from this PC with a small key badge, so it is easy to tell apart from NinjaTrader.
#   - Afterwards offers to delete the downloaded files (asks first; Recycle Bin where possible):
#     the folder Setup was run from, only if nothing but README.md is left in it, and the zip
#     it came from, only if it is named like the folder, sits next to it or in Downloads, and
#     contains Setup.ps1 and Login.ps1.
#   - If already installed (scripts in Documents\NT-Autologin and a shortcut present), Setup
#     only updates the credentials: the username is pre-filled, and a blank password keeps the
#     saved one. Run from another folder (e.g. a new download), it also offers to update the
#     installed scripts, keeping the existing launcher choice.
#
# Changes from the original:
#   - Writes the credential with the CredWrite API instead of "cmdkey /pass:...",
#     so the password never appears on a process command line (and quotes in it work).
#   - Persists to this machine only (CRED_PERSIST_LOCAL_MACHINE), not roaming profiles.
#   - Adds -Remove to delete the saved credential.
#   - Clears the password text box once it has been used.

param([switch]$Remove)

# Needs Windows PowerShell 5.1 (powershell.exe, part of Windows). PowerShell 7 (pwsh) lacks
# parts of the .NET Framework this script uses (such as the C# compiler), so stop with a
# clear message instead.
if ($PSVersionTable.PSEdition -eq 'Core') {
    Write-Host ('This script needs Windows PowerShell (powershell.exe), not PowerShell 7 (pwsh). ' +
                'Double-click Setup.bat to run it.')
    exit 1
}

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

Add-Type @"
using System;
using System.Runtime.InteropServices;

public static class NTCredWriter {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct CREDENTIAL {
        public int Flags;
        public int Type;
        public string TargetName;
        public string Comment;
        public System.Runtime.InteropServices.ComTypes.FILETIME LastWritten;
        public int CredentialBlobSize;
        public IntPtr CredentialBlob;
        public int Persist;
        public int AttributeCount;
        public IntPtr Attributes;
        public string TargetAlias;
        public string UserName;
    }

    private const int CRED_TYPE_GENERIC = 1;
    private const int CRED_PERSIST_LOCAL_MACHINE = 2;

    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool CredWriteW(ref CREDENTIAL credential, int flags);

    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool CredDeleteW(string target, int type, int flags);

    public static void Save(string target, string user, string password) {
        IntPtr blob = Marshal.StringToCoTaskMemUni(password);
        try {
            CREDENTIAL c = new CREDENTIAL();
            c.Type = CRED_TYPE_GENERIC;
            c.TargetName = target;
            c.UserName = user;
            c.CredentialBlob = blob;
            c.CredentialBlobSize = password.Length * 2;
            c.Persist = CRED_PERSIST_LOCAL_MACHINE;
            if (!CredWriteW(ref c, 0)) {
                throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
            }
        } finally {
            // Overwrite the unmanaged copy before freeing it.
            for (int i = 0; i < password.Length * 2; i++) { Marshal.WriteByte(blob, i, 0); }
            Marshal.FreeCoTaskMem(blob);
        }
    }

    public static bool Delete(string target) {
        return CredDeleteW(target, CRED_TYPE_GENERIC, 0);
    }

    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool CredReadW(string target, int type, int flags, out IntPtr credential);

    [DllImport("advapi32.dll")]
    private static extern void CredFree(IntPtr buffer);

    // Returns { user, password } or null if not found.
    public static string[] Read(string target) {
        IntPtr ptr;
        if (!CredReadW(target, CRED_TYPE_GENERIC, 0, out ptr)) { return null; }
        try {
            CREDENTIAL c = (CREDENTIAL)Marshal.PtrToStructure(ptr, typeof(CREDENTIAL));
            string pass = (c.CredentialBlobSize > 0)
                ? Marshal.PtrToStringUni(c.CredentialBlob, c.CredentialBlobSize / 2)
                : "";
            return new string[] { c.UserName, pass };
        } finally {
            CredFree(ptr);
        }
    }
}

public static class NTIconExtract {
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern uint PrivateExtractIcons(string file, int index, int cx, int cy,
                                                   IntPtr[] icons, int[] ids, uint count, uint flags);

    [DllImport("user32.dll")]
    public static extern bool DestroyIcon(IntPtr icon);

    // Returns the first icon of a file at the given size (call DestroyIcon on it), or IntPtr.Zero.
    public static IntPtr Extract(string file, int size) {
        IntPtr[] icons = new IntPtr[1];
        int[] ids = new int[1];
        uint n = PrivateExtractIcons(file, 0, size, size, icons, ids, 1, 0);
        return (n == 1) ? icons[0] : IntPtr.Zero;
    }
}
"@

$Target = 'NinjaTrader8Login'
$Title  = 'NinjaTrader Auto Login'

function Show-Message($text, $icon) {
    [void][System.Windows.Forms.MessageBox]::Show($text, $Title,
        [System.Windows.Forms.MessageBoxButtons]::OK, $icon)
}

$ShortcutName = 'NinjaTrader Auto Login.lnk'
$ScriptFiles  = @('Setup.bat', 'Setup.ps1', 'Login.bat', 'Login.ps1')

function Get-ShortcutPaths {
    @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs')) |
        Where-Object { $_ } | ForEach-Object { Join-Path $_ $ShortcutName }
}

# <Documents>\NT-Autologin on a local disk.
function Get-InstallFolder {
    $docs = [Environment]::GetFolderPath('MyDocuments')
    $isLocal = $false
    if ($docs -and -not $docs.StartsWith('\\')) {
        try { $isLocal = ((New-Object System.IO.DriveInfo([System.IO.Path]::GetPathRoot($docs))).DriveType -eq 'Fixed') } catch { }
    }
    if (-not $isLocal) { $docs = Join-Path $env:USERPROFILE 'Documents' }
    Join-Path $docs 'NT-Autologin'
}

function Install-NTAutoLogin([bool]$BuildLauncher) {
    $dest = Get-InstallFolder
    New-Item -ItemType Directory -Path $dest -Force | Out-Null

    $here = (Resolve-Path -LiteralPath $PSScriptRoot).ProviderPath.TrimEnd('\')
    $there = (Resolve-Path -LiteralPath $dest).ProviderPath.TrimEnd('\')
    if ($here -ne $there) {
        foreach ($f in $ScriptFiles) {
            $p = Join-Path $here $f
            if (-not (Test-Path -LiteralPath $p)) { continue }
            try {
                Move-Item -LiteralPath $p -Destination $there -Force
            } catch {
                # Move failed: copy, then delete the original.
                Copy-Item -LiteralPath $p -Destination $there -Force
                try { Remove-Item -LiteralPath $p -Force } catch { $script:CopiedInstead += $f }
            }
        }
    }
    $loginPs1 = Join-Path $there 'Login.ps1'
    if (-not (Test-Path -LiteralPath $loginPs1)) {
        throw "Login.ps1 was not found next to Setup.ps1, so nothing was installed. Keep all four files together."
    }
    Get-ChildItem -LiteralPath $there -File | Unblock-File

    $ntExe = $null
    foreach ($root in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if (-not $root) { continue }
        $p = Join-Path $root 'NinjaTrader 8\bin\NinjaTrader.exe'
        if (Test-Path -LiteralPath $p) { $ntExe = $p; break }
    }

    # Icon: NinjaTrader's icon with a key badge, so the shortcut is easy to tell apart from NinjaTrader.
    $icoPath = Join-Path $there 'NinjaTrader Auto Login.ico'
    if ($ntExe) { try { New-BadgedIcon $ntExe $icoPath } catch { } }
    if (-not (Test-Path -LiteralPath $icoPath)) { $icoPath = $null }

    # Build the launcher exe if wanted. If that fails, fall back to a shortcut that runs PowerShell directly.
    $launcher = $null
    if ($BuildLauncher) {
        try {
            $launcher = New-Launcher $there $icoPath
        } catch {
            $script:LauncherNote = "The launcher could not be built ($($_.Exception.Message)), so the shortcut runs PowerShell directly. It works in Windows, but Parallels may not show it as a Mac app.`n`n"
        }
    } else {
        # Not wanted: remove a launcher left by an earlier install.
        foreach ($old in @('NinjaTrader Auto Login.exe', 'NinjaTrader Auto Login.cs')) {
            $oldPath = Join-Path $there $old
            if (Test-Path -LiteralPath $oldPath) { Remove-Item -LiteralPath $oldPath -Force -ErrorAction SilentlyContinue }
        }
    }

    $ws = New-Object -ComObject WScript.Shell
    foreach ($lnkPath in Get-ShortcutPaths) {
        $lnk = $ws.CreateShortcut($lnkPath)
        if ($launcher) {
            $lnk.TargetPath = $launcher
            $lnk.Arguments = ''
        } else {
            $lnk.TargetPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
            $lnk.Arguments = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$loginPs1`""
        }
        $lnk.WorkingDirectory = $there
        $lnk.Description = 'Start NinjaTrader 8 and log in'
        if ($icoPath)    { $lnk.IconLocation = "$icoPath,0" }
        elseif ($ntExe)  { $lnk.IconLocation = "$ntExe,0" }
        $lnk.Save()
    }
    return $there
}

# Source of "NinjaTrader Auto Login.exe": it only starts Login.ps1 (in the same folder)
# with PowerShell, without a console window, passing on any arguments.
# A separate exe is needed because Parallels makes one Mac app per program file, and
# skips shortcuts that point at a program it already lists (such as powershell.exe).
$LauncherSource = @"
using System;
using System.Diagnostics;
using System.IO;

static class NinjaTraderAutoLoginLauncher {
    [STAThread]
    static int Main(string[] args) {
        string dir = AppDomain.CurrentDomain.BaseDirectory;
        string script = Path.Combine(dir, "Login.ps1");
        if (!File.Exists(script)) { return 1; }

        string powershell = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System),
                                         @"WindowsPowerShell\v1.0\powershell.exe");
        string arguments = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + script + "\"";
        foreach (string a in args) { arguments += " \"" + a.Replace("\"", "\\\"") + "\""; }

        ProcessStartInfo psi = new ProcessStartInfo(powershell, arguments);
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;
        psi.WorkingDirectory = dir;
        Process.Start(psi);
        return 0;
    }
}
"@

# Compiles the launcher with the C# compiler built into the .NET Framework (part of Windows).
# Also saves its source next to it, so you can see exactly what it does.
function New-Launcher($folder, $icoFile) {
    $exePath = Join-Path $folder 'NinjaTrader Auto Login.exe'
    $srcPath = Join-Path $folder 'NinjaTrader Auto Login.cs'
    Set-Content -LiteralPath $srcPath -Value $LauncherSource -Encoding ASCII

    # Try with the icon first; if the compiler rejects the icon, build without it.
    $attempts = @()
    if ($icoFile) { $attempts += "/target:winexe /optimize+ /win32icon:`"$icoFile`"" }
    $attempts += '/target:winexe /optimize+'

    $lastError = $null
    foreach ($options in $attempts) {
        if (Test-Path -LiteralPath $exePath) { Remove-Item -LiteralPath $exePath -Force }
        $cp = New-Object System.CodeDom.Compiler.CompilerParameters
        $cp.GenerateExecutable = $true
        $cp.GenerateInMemory = $false
        $cp.OutputAssembly = $exePath
        [void]$cp.ReferencedAssemblies.Add('System.dll')
        $cp.CompilerOptions = $options
        $provider = New-Object Microsoft.CSharp.CSharpCodeProvider
        $result = $provider.CompileAssemblyFromSource($cp, $LauncherSource)
        if (-not $result.Errors.HasErrors -and (Test-Path -LiteralPath $exePath)) { return $exePath }
        $lastError = ($result.Errors | Where-Object { -not $_.IsWarning } | ForEach-Object { $_.ErrorText }) -join '; '
    }
    if (-not $lastError) { $lastError = 'the compiler did not produce the exe' }
    throw $lastError
}

# Builds "NinjaTrader Auto Login.ico": NinjaTrader's own icon, taken from NinjaTrader.exe on this
# PC, with a small key badge in the bottom-right corner so the shortcut is easy to tell apart from
# NinjaTrader itself. The file holds 256, 48, 32 and 16 pixel images (PNG inside ICO).
function New-BadgedIcon($sourceExe, $icoPath) {
    $handle = [NTIconExtract]::Extract($sourceExe, 256)
    if ($handle -eq [IntPtr]::Zero) { throw 'could not read the NinjaTrader icon' }
    try { $base = [System.Drawing.Icon]::FromHandle($handle).ToBitmap() }
    finally { [void][NTIconExtract]::DestroyIcon($handle) }

    $images = @()
    try {
        foreach ($size in @(256, 48, 32, 16)) {
            $bmp = Get-BadgedBitmap $base $size
            $ms = New-Object System.IO.MemoryStream
            try { $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png) } finally { $bmp.Dispose() }
            $images += ,@($size, $ms.ToArray())
            $ms.Dispose()
        }
    } finally { $base.Dispose() }

    # ICO layout: 6-byte header, a 16-byte entry per image, then the PNG data.
    $out = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter($out)
    $bw.Write([UInt16]0); $bw.Write([UInt16]1); $bw.Write([UInt16]$images.Count)
    $offset = 6 + 16 * $images.Count
    foreach ($img in $images) {
        if ($img[0] -ge 256) { $dim = 0 } else { $dim = $img[0] }   # 0 means 256
        $bw.Write([byte]$dim); $bw.Write([byte]$dim); $bw.Write([byte]0); $bw.Write([byte]0)
        $bw.Write([UInt16]1); $bw.Write([UInt16]32)
        $bw.Write([UInt32]$img[1].Length); $bw.Write([UInt32]$offset)
        $offset += $img[1].Length
    }
    foreach ($img in $images) { $bw.Write([byte[]]$img[1]) }
    $bw.Flush()
    [System.IO.File]::WriteAllBytes($icoPath, $out.ToArray())
    $bw.Dispose()
}

# Draws the base icon at the given size with the badge: a dark circle with a white rim in the
# bottom-right corner, holding a white key (just the circle at sizes below 24 pixels).
function Get-BadgedBitmap($base, [int]$size) {
    $bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    try {
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $g.DrawImage($base, 0, 0, $size, $size)

        $white = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
        $dark  = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 30, 41, 59))
        [float]$d = $size * 0.52
        [float]$x = $size - $d
        [float]$y = $size - $d
        [float]$rim = [Math]::Max(1.0, $size * 0.035)
        $g.FillEllipse($white, [float]$x, [float]$y, [float]$d, [float]$d)
        $g.FillEllipse($dark, [float]($x + $rim), [float]($y + $rim), [float]($d - 2 * $rim), [float]($d - 2 * $rim))

        if ($size -ge 24) {
            [float]$k = $d * 0.56                     # key length
            [float]$r = $d * 0.13                     # radius of the key's ring
            [float]$w = [Math]::Max(1.0, $d * 0.085)  # line width
            $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::White, $w)
            $g.TranslateTransform([float]($x + $d / 2), [float]($y + $d / 2))
            $g.RotateTransform([float]-45)
            $g.DrawEllipse($pen, [float](-$k / 2), [float](-$r), [float](2 * $r), [float](2 * $r))
            $g.DrawLine($pen, [float](-$k / 2 + 2 * $r), [float]0, [float]($k / 2), [float]0)
            $g.DrawLine($pen, [float]($k / 2 - $w / 2), [float]0, [float]($k / 2 - $w / 2), [float]($r * 0.95))
            $g.DrawLine($pen, [float]($k / 2 - $w * 2.3), [float]0, [float]($k / 2 - $w * 2.3), [float]($r * 0.7))
            $pen.Dispose()
        }
        $white.Dispose()
        $dark.Dispose()
    } finally { $g.Dispose() }
    return $bmp
}

if ($Remove) {
    $msg = if ([NTCredWriter]::Delete($Target)) { 'Saved credentials were deleted.' } else { 'No saved credentials were found.' }
    foreach ($lnkPath in Get-ShortcutPaths) {
        if (Test-Path -LiteralPath $lnkPath) { Remove-Item -LiteralPath $lnkPath -Force }
    }
    Show-Message "$msg`nShortcuts were removed. The script files were left in:`n$(Get-InstallFolder)" ([System.Windows.Forms.MessageBoxIcon]::Information)
    exit 0
}

# True when Windows is running as a Parallels Desktop virtual machine.
function Test-Parallels {
    try {
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        if ("$($cs.Manufacturer) $($cs.Model)" -match 'Parallels') { return $true }
    } catch { }
    foreach ($root in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if ($root -and (Test-Path -LiteralPath (Join-Path $root 'Parallels\Parallels Tools'))) { return $true }
    }
    return $false
}

# --- Clean-up of the downloaded files ------------------------------------------
# After the scripts have been moved out of the folder Setup was run from, offer to delete
# that folder (only if nothing but README.md is left in it) and the zip it came from (only a
# zip named like the folder, next to it or in Downloads, that contains Setup.ps1 and Login.ps1).
function Get-DownloadLeftovers($sourceDir) {
    $items = @()
    # Never offer a drive root or a standard user folder (if the zip was extracted straight into it).
    $protected = @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('MyDocuments'),
                   $env:USERPROFILE, (Join-Path $env:USERPROFILE 'Desktop'),
                   (Join-Path $env:USERPROFILE 'Documents'), (Join-Path $env:USERPROFILE 'Downloads')) |
                 Where-Object { $_ } | ForEach-Object { $_.TrimEnd('\') }
    $isProtected = ($protected -contains $sourceDir) -or -not (Split-Path -Parent $sourceDir)
    $remaining = @(Get-ChildItem -LiteralPath $sourceDir -Force -ErrorAction SilentlyContinue)
    if (-not $isProtected -and @($remaining | Where-Object { $_.Name -ne 'README.md' }).Count -eq 0) { $items += $sourceDir }

    $zipName = (Split-Path -Leaf $sourceDir) + '.zip'
    $candidates = @((Join-Path (Split-Path -Parent $sourceDir) $zipName),
                    (Join-Path (Join-Path $env:USERPROFILE 'Downloads') $zipName)) | Select-Object -Unique
    foreach ($zip in $candidates) {
        if ((Test-Path -LiteralPath $zip -PathType Leaf) -and (Test-OurZip $zip)) { $items += $zip }
    }
    return ,$items
}

function Test-OurZip($zipPath) {
    try {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $archive = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
        try {
            $names = @($archive.Entries | ForEach-Object { Split-Path -Leaf $_.FullName })
            return (($names -contains 'Setup.ps1') -and ($names -contains 'Login.ps1'))
        } finally { $archive.Dispose() }
    } catch { return $false }
}

# Deletes a file or folder, to the Recycle Bin where Windows supports it. Returns $true on success.
function Remove-Leftover($path) {
    try {
        Add-Type -AssemblyName Microsoft.VisualBasic
        $ui = [Microsoft.VisualBasic.FileIO.UIOption]::OnlyErrorDialogs
        $bin = [Microsoft.VisualBasic.FileIO.RecycleOption]::SendToRecycleBin
        if (Test-Path -LiteralPath $path -PathType Container) {
            [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($path, $ui, $bin)
        } else {
            [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($path, $ui, $bin)
        }
        return $true
    } catch { return $false }
}

# --- Existing install? ---------------------------------------------------------
# Installed = Login.ps1 is in Documents\NT-Autologin and a shortcut exists (after -Remove the
# shortcuts are gone, so Setup does a full install again). When installed, Setup only updates
# the credentials, unless "Also update the installed scripts" is ticked (shown when Setup is
# run from another folder, e.g. a newly downloaded version).
$installDir  = Get-InstallFolder
$isInstalled = (Test-Path -LiteralPath (Join-Path $installDir 'Login.ps1')) -and
               (@(Get-ShortcutPaths | Where-Object { Test-Path -LiteralPath $_ }).Count -gt 0)
$runningFromInstall = $false
if ($isInstalled) {
    $hereDir  = (Resolve-Path -LiteralPath $PSScriptRoot).ProviderPath.TrimEnd('\')
    $thereDir = (Resolve-Path -LiteralPath $installDir).ProviderPath.TrimEnd('\')
    $runningFromInstall = ($hereDir -eq $thereDir)
}
$updateMode = $isInstalled
$saved = [NTCredWriter]::Read($Target)   # { user, password } or $null

# --- Form --------------------------------------------------------------------
$form = New-Object System.Windows.Forms.Form
if ($updateMode) { $form.Text = "$Title - Update credentials" } else { $form.Text = "$Title - Setup" }
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.MinimizeBox = $false
$form.Topmost = $true

$y = 15
$lbl = New-Object System.Windows.Forms.Label
if ($updateMode) {
    $lbl.Text = "Existing install found in:`n$installDir`n`nEnter your NinjaTrader login."
    if ($saved) { $lbl.Text += ' Leave the password blank to keep the saved one.' }
    $lblHeight = 80
} else {
    $lbl.Text = 'Credentials are saved in Windows Credential Manager for this user on this PC.'
    $lblHeight = 30
}
$lbl.Location = New-Object System.Drawing.Point(20, $y)
$lbl.Size = New-Object System.Drawing.Size(370, $lblHeight)
$form.Controls.Add($lbl)
$y += $lblHeight + 14

$lblEmail = New-Object System.Windows.Forms.Label
$lblEmail.Text = 'Username or email:'
$lblEmail.Location = New-Object System.Drawing.Point(20, ($y + 3))
$lblEmail.Size = New-Object System.Drawing.Size(115, 20)
$form.Controls.Add($lblEmail)

$txtEmail = New-Object System.Windows.Forms.TextBox
$txtEmail.Location = New-Object System.Drawing.Point(140, $y)
$txtEmail.Size = New-Object System.Drawing.Size(250, 20)
if ($saved -and $saved[0]) { $txtEmail.Text = $saved[0] }
$form.Controls.Add($txtEmail)
$y += 38

$lblPass = New-Object System.Windows.Forms.Label
$lblPass.Text = 'Password:'
$lblPass.Location = New-Object System.Drawing.Point(20, ($y + 3))
$lblPass.Size = New-Object System.Drawing.Size(115, 20)
$form.Controls.Add($lblPass)

$txtPass = New-Object System.Windows.Forms.TextBox
$txtPass.Location = New-Object System.Drawing.Point(140, $y)
$txtPass.Size = New-Object System.Drawing.Size(250, 20)
$txtPass.UseSystemPasswordChar = $true
$form.Controls.Add($txtPass)
$y += 38

# Adds a checkbox with a grey explanation underneath; returns the checkbox.
function Add-OptionBox($text, $hint, [bool]$checked) {
    $chk = New-Object System.Windows.Forms.CheckBox
    $chk.Text = $text
    $chk.Location = New-Object System.Drawing.Point(20, $script:y)
    $chk.Size = New-Object System.Drawing.Size(380, 22)
    $chk.Checked = $checked
    $form.Controls.Add($chk)

    $h = New-Object System.Windows.Forms.Label
    $h.Text = $hint
    $h.Location = New-Object System.Drawing.Point(37, ($script:y + 23))
    $h.Size = New-Object System.Drawing.Size(360, 45)
    $h.ForeColor = [System.Drawing.SystemColors]::GrayText
    $form.Controls.Add($h)

    $script:y += 23 + 45 + 7
    return $chk
}

$chkLauncher = $null
$chkReinstall = $null
if (-not $updateMode) {
    $inParallels = Test-Parallels
    $hint = 'Lets the shortcut appear as a Mac app you can put in the Dock. Not needed on a regular Windows PC.'
    if ($inParallels) { $hint += ' Parallels detected, so this is ticked.' }
    $chkLauncher = Add-OptionBox 'Create a launcher app for Parallels on a Mac' $hint $inParallels
} elseif (-not $runningFromInstall) {
    $chkReinstall = Add-OptionBox 'Also update the installed scripts with the files in this folder' `
        'Use this after downloading a new version. Your launcher and shortcuts are kept.' $false
}

$btnSave = New-Object System.Windows.Forms.Button
$btnSave.Text = 'Save'
$btnSave.Location = New-Object System.Drawing.Point(90, $y)
$btnSave.Size = New-Object System.Drawing.Size(100, 30)
$btnSave.DialogResult = [System.Windows.Forms.DialogResult]::OK
$form.AcceptButton = $btnSave
$form.Controls.Add($btnSave)

$btnCancel = New-Object System.Windows.Forms.Button
$btnCancel.Text = 'Cancel'
$btnCancel.Location = New-Object System.Drawing.Point(210, $y)
$btnCancel.Size = New-Object System.Drawing.Size(100, 30)
$btnCancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
$form.CancelButton = $btnCancel
$form.Controls.Add($btnCancel)

$form.ClientSize = New-Object System.Drawing.Size(410, ($y + 30 + 15))

$result = $form.ShowDialog()
if ($result -ne [System.Windows.Forms.DialogResult]::OK) { exit 0 }

$email = $txtEmail.Text.Trim()
$pass  = $txtPass.Text
$txtPass.Text = ''
$buildLauncher = [bool]($chkLauncher -and $chkLauncher.Checked)
$reinstall     = [bool]($chkReinstall -and $chkReinstall.Checked)
$form.Dispose()

# In update mode, a blank password keeps the saved one.
$keptPassword = $false
if ($pass -eq '' -and $updateMode -and $saved) {
    $pass = $saved[1]
    $keptPassword = $true
}
$saved = $null

if ($email -eq '' -or $pass -eq '') {
    Show-Message 'Username and password cannot be empty.' ([System.Windows.Forms.MessageBoxIcon]::Warning)
    exit 1
}

try {
    [NTCredWriter]::Save($Target, $email, $pass)
} catch {
    Show-Message "Could not save credentials:`n$($_.Exception.Message)" ([System.Windows.Forms.MessageBoxIcon]::Error)
    exit 1
} finally {
    $pass = $null
}

if ($keptPassword) { $savedText = 'Username saved; password unchanged.' } else { $savedText = 'Credentials saved.' }

# Existing install and no reinstall asked for: credentials only.
if ($updateMode -and -not $reinstall) {
    Show-Message "$savedText`n`nNothing else was changed." ([System.Windows.Forms.MessageBoxIcon]::Information)
    exit 0
}

# Reinstall keeps the launcher choice of the existing install.
if ($updateMode) { $buildLauncher = Test-Path -LiteralPath (Join-Path $installDir 'NinjaTrader Auto Login.exe') }

try {
    $script:CopiedInstead = @()
    $script:LauncherNote = ''
    $installed = Install-NTAutoLogin $buildLauncher
} catch {
    Show-Message ("$savedText But installing the scripts failed:`n$($_.Exception.Message)`n`n" +
                  "Check the script files are in this folder or in Documents\NT-Autologin, then run Setup again.") ([System.Windows.Forms.MessageBoxIcon]::Warning)
    exit 1
}

$note = ''
if ($script:CopiedInstead.Count -gt 0) {
    $note = "Copied but could not delete the original of: $($script:CopiedInstead -join ', '). You can delete those from:`n$PSScriptRoot`n`n"
}
if ($updateMode) { $doneText = 'Installed scripts updated in:' } else { $doneText = 'Scripts moved to:' }
$finalText = "$savedText`n`n$doneText`n$installed`n`n$note$script:LauncherNote" +
             "Start NinjaTrader with the 'NinjaTrader Auto Login' shortcut on the Desktop or in the " +
             "Start Menu (on the Mac: Launchpad / Applications (Parallels))."

# Offer to delete the downloaded files, if Setup was run from somewhere else and moved everything.
$leftovers = @()
$sourceDir = (Resolve-Path -LiteralPath $PSScriptRoot).ProviderPath.TrimEnd('\')
if ($script:CopiedInstead.Count -eq 0 -and $sourceDir -ne $installed.TrimEnd('\')) {
    $leftovers = Get-DownloadLeftovers $sourceDir
}
if ($leftovers.Count -eq 0) {
    Show-Message $finalText ([System.Windows.Forms.MessageBoxIcon]::Information)
    exit 0
}

$question = "$finalText`n`nDelete the downloaded files? They are no longer needed:`n" +
            (($leftovers | ForEach-Object { "  $_" }) -join "`n") +
            "`n`n(They go to the Recycle Bin where possible.)"
$answer = [System.Windows.Forms.MessageBox]::Show($question, $Title,
    [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Information)
if ($answer -eq [System.Windows.Forms.DialogResult]::Yes) {
    Set-Location -LiteralPath $env:TEMP
    [Environment]::CurrentDirectory = $env:TEMP
    $failed = @($leftovers | Where-Object { -not (Remove-Leftover $_) })
    if ($failed.Count -gt 0) {
        Show-Message ("These could not be deleted (they may be open in another program). You can delete them yourself:`n" +
                      (($failed | ForEach-Object { "  $_" }) -join "`n")) ([System.Windows.Forms.MessageBoxIcon]::Warning)
    }
}
