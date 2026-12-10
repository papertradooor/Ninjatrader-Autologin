# NinjaTrader 8 Auto Login

Starts NinjaTrader 8 and fills in your login for you, using the password saved in Windows Credential Manager.

This is a fork of [Ilasorf/Ninjatrader-Autologin](https://github.com/Ilasorf/Ninjatrader-Autologin). The original idea and design are theirs. This version ships the scripts as plain, readable PowerShell instead of base64, and fixes several safety issues (see [Changes from the original](#changes-from-the-original)).

---

## Files

| File | What it is |
|---|---|
| `Setup.bat` | Double-click this once. It runs `Setup.ps1`. |
| `Setup.ps1` | Saves your credentials, installs the scripts and creates the shortcuts. |
| `Login.bat` | Runs `Login.ps1`. You normally use the shortcut instead. |
| `Login.ps1` | Starts NinjaTrader and logs in. |

Keep all four files in the same folder. The `.bat` files are one-line launchers: Windows opens `.ps1` files in Notepad when you double-click them, so the `.bat` files are what make double-clicking work.

**Read the scripts before you run them.** They are short and commented, and anything that handles your password should be checked.

---

## Install

1. Download the four files (or the zip from [Releases](../../releases) and extract it).
2. If you downloaded a zip: before extracting, right-click it, choose **Properties**, tick **Unblock** if shown, and click **OK**.
3. Double-click **`Setup.bat`**, enter your NinjaTrader username (or email, if that's how you log in) and password, and click **Save**.

Setup then:

- saves your username and password in **Windows Credential Manager** (for your Windows user, on this PC only);
- moves the four scripts to **`Documents\NT-Autologin`** (if a move fails, it copies the file and deletes the original);
- if **Create a launcher app for Parallels on a Mac** is ticked, builds **`NinjaTrader Auto Login.exe`** in that folder: a tiny launcher that starts `Login.ps1` without a console window. It is compiled on your PC with the C# compiler that comes with Windows, and its source is saved next to it as `NinjaTrader Auto Login.cs`. The box is ticked automatically when Setup detects Parallels; on a regular Windows PC you don't need it;
- creates a **NinjaTrader Auto Login** shortcut on the **Desktop** and in the **Start Menu** (pointing at the launcher if built).

When it's done, Setup offers to delete the downloaded files: the extracted folder (only if nothing but `README.md` is left in it) and the zip it came from. It lists them and asks first, and they go to the Recycle Bin where possible.

## Daily use

Start NinjaTrader with the **NinjaTrader Auto Login** shortcut, **instead of** the normal NinjaTrader icon. It starts NinjaTrader, waits for the login window and logs you in.

- Don't type in other windows for the few seconds the login takes.
- If NinjaTrader is already running, the script stops with a message instead of typing into it.

### Parallels on a Mac

Parallels turns Windows Start Menu items into Mac apps. With **Share Windows applications with Mac** turned on (VM settings, **Options > Applications**), **NinjaTrader Auto Login** appears in Launchpad and in Finder under **Applications (Parallels)** in your home folder. Drag it to your Dock. Restart the VM once if it doesn't show up.

**Show Windows applications folder in Dock** doesn't need to be ticked; **Share Windows applications with Mac** is the only setting that matters.

Parallels makes one Mac app per program file and skips shortcuts that point at a program it already lists (for example `powershell.exe`, or `NinjaTrader.exe` with extra options). That's why Setup offers to build its own launcher exe: keep **Create a launcher app for Parallels on a Mac** ticked (Setup ticks it automatically when it detects Parallels).

Parallels names these apps with random IDs, so searching for them by file name in Terminal finds nothing; use Launchpad or Finder.

#### Updating the icon on the Mac

After an update that changes the icon, Parallels and macOS may keep showing the old one. Run this in Terminal on the Mac; it marks the NinjaTrader Auto Login app as changed and restarts the Dock (your Dock items stay where they are):

```bash
for a in ~/"Applications (Parallels)"/*/*.app; do n=$(mdls -raw -name kMDItemDisplayName "$a"); case "$n" in *"Auto Login"*) touch "$a"; echo "Refreshed: $a";; esac; done; killall Dock
```

If it prints nothing, Parallels hasn't created the Mac app yet: check that Setup's Parallels launcher box was ticked and restart the VM. If the Dock still shows the old icon, remove it from the Dock and drag it in again from **Applications (Parallels)**.

#### Documents folder shared with the Mac

If Parallels has linked your Windows Documents folder to the Mac, Setup installs to the local `C:\Users\<you>\Documents\NT-Autologin` instead, so the shortcut keeps working if folder sharing is turned off.

## Change password, update or uninstall

- **New password or username:** double-click `Setup.bat` in `Documents\NT-Autologin`. Setup sees the existing install and only updates the saved credentials: your username is filled in, and leaving the password blank keeps the saved one.
- **New version:** download and extract it, double-click its `Setup.bat`, and tick **Also update the installed scripts with the files in this folder**. Your launcher and shortcuts are kept.
- **Uninstall:** run `Setup.bat -Remove` from a command prompt in that folder. It deletes the saved credentials and both shortcuts. Then delete the `Documents\NT-Autologin` folder.

## NinjaTrader in a non-standard folder

The script looks in `Program Files\NinjaTrader 8` and in the Windows uninstall registry. If it can't find NinjaTrader, create a text file called `NT_Path.txt` in `Documents\NT-Autologin` containing the full path to `NinjaTrader.exe` on one line, for example:

```
D:\Trading\NinjaTrader 8\bin\NinjaTrader.exe
```

## If the signature check fails

Before starting NinjaTrader, `Login.ps1` checks that `NinjaTrader.exe` has a valid code signature from NinjaTrader. If you get a signature error and you're sure the file is genuine, you can skip the check by adding `-SkipSignatureCheck` to the end of the shortcut's **Target** (right-click the shortcut, **Properties**).

---

## How it works

**`Setup.ps1`** shows a small form and saves the credentials with the Windows `CredWrite` API (target name `NinjaTrader8Login`, stored for this machine only). The password is never passed on a command line.

**`NinjaTrader Auto Login.exe`** (optional, built by Setup) only starts `Login.ps1` from its own folder with PowerShell, without a console window, passing on any arguments.

**`NinjaTrader Auto Login.ico`** (built by Setup) is NinjaTrader's icon, taken from `NinjaTrader.exe` on your PC, with a small key badge in the bottom-right corner, so the shortcut is easy to tell apart from NinjaTrader itself. No NinjaTrader artwork is included in this repository.

**`Login.ps1`**:

1. reads the credentials from Credential Manager;
2. finds `NinjaTrader.exe` and checks its code signature;
3. starts NinjaTrader and waits (up to 60 seconds) for a window containing a **password field**;
4. brings that window to the front;
5. fills in the username (only if the field is empty and clearly the username field) and the password using **UI Automation**, then clicks **Log In**.

If UI Automation can't fill a field or find the button, it falls back to the keyboard. Before typing it switches to NinjaTrader and checks that NinjaTrader is in front and the password field has focus; if not, it stops without typing anything.

### Security notes

- Nothing is sent over the network. The scripts make no web requests and don't write anything except the installed files, the launcher and the shortcuts.
- The launcher exe is built on your PC from the source in `Setup.ps1` (also saved as `NinjaTrader Auto Login.cs`). Antivirus software may occasionally flag new, unsigned exe files; if that happens, check the `.cs` file to see what it does.
- The clipboard is never used.
- Credential Manager protects the password from other Windows users, but **any program running as your Windows user can read it**. That is true of any saved password on Windows. Don't use this on a shared account.

---

## Changes from the original

- Plain, readable PowerShell instead of base64-encoded commands.
- No clipboard: the original could leave the password in Windows clipboard history (Win+V) or cloud clipboard sync.
- Setup no longer runs `cmdkey /pass:<password>`, which exposed the password on a process command line and broke passwords containing quotes.
- Credentials are stored for this machine only, instead of roaming with the Windows profile.
- Only types into NinjaTrader: checks the foreground window and focused field before typing or pressing Enter, and stops otherwise.
- Only fills a field that reports itself as a password field (the original guessed "the second text box").
- Waits for the login form itself, and refuses to run if NinjaTrader is already open.
- No longer searches whole drives (`C:\`, `D:\`, `E:\`) for any `NinjaTrader.exe`; checks the code signature before starting it.
- `NT_Path.txt` is actually supported (the original README mentioned it but the script never read it).
- Fills the username if empty, and clicks **Log In** through UI Automation instead of a blind Enter.
- Reliably brings NinjaTrader to the front, and no longer un-maximizes the window.
- Setup installs the scripts to `Documents\NT-Autologin`, can build a small launcher exe (so Parallels shows it as a Mac app; ticked automatically in Parallels), and creates Desktop and Start Menu shortcuts; `-Remove` uninstalls.

## Requirements and testing

- Windows 10 or 11 with Windows PowerShell 5.1 (built in). The `.bat` files, the shortcut and the launcher always use it; PowerShell 7 (`pwsh`) isn't supported, and the scripts say so if started with it.
- NinjaTrader 8

Tested on Windows running in Parallels Desktop on macOS, with NinjaTrader 8 in the standard install folder. Other setups may need `NT_Path.txt`. If something doesn't work, please open an issue with the error message.

## Credits and license

Based on [Ilasorf/Ninjatrader-Autologin](https://github.com/Ilasorf/Ninjatrader-Autologin) by Ilasorf. The original repository has no license yet; a license has been requested from the author. Until then, no license is granted for this fork beyond what GitHub's terms allow for forks.
