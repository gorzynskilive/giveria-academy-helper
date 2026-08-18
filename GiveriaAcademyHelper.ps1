param(
    [Parameter(Mandatory=$true)][ValidateRange(1,2147483647)][int]$MaxHp,
    [Parameter(Mandatory=$true)][ValidateRange(1,2147483647)][int]$MaxMana,
    [double]$PotionThreshold = 0.85,
    [int]$RotationMs = 2000,
    [int]$VariationMs = 150,
    [int]$TargetMs = 10000,
    [switch]$StartRunning
)

$ErrorActionPreference = 'Stop'
$HelperVersion = '0.14'
$ControlPath = Join-Path $PSScriptRoot 'GiveriaHelper.control'
$StatePath = Join-Path $PSScriptRoot 'GiveriaHelper.state'
function Write-HelperLog([string]$Message, [ConsoleColor]$Color = [ConsoleColor]::Gray) {
    Write-Host $Message -ForegroundColor $Color
}

function Get-NowMilliseconds {
    return [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
}

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public static class GiveriaNative {
    [StructLayout(LayoutKind.Sequential)]
    public struct MBI64 {
        public IntPtr BaseAddress;
        public IntPtr AllocationBase;
        public uint AllocationProtect;
        public uint Alignment;
        public IntPtr RegionSize;
        public uint State;
        public uint Protect;
        public uint Type;
    }

    [DllImport("kernel32.dll", SetLastError=true)]
    public static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
    [DllImport("kernel32.dll")]
    public static extern bool CloseHandle(IntPtr handle);
    [DllImport("kernel32.dll", SetLastError=true)]
    public static extern int VirtualQueryEx(IntPtr process, IntPtr address, out MBI64 info, int length);
    [DllImport("kernel32.dll", SetLastError=true)]
    public static extern bool ReadProcessMemory(IntPtr process, IntPtr address, byte[] buffer, IntPtr size, out IntPtr read);
    [DllImport("user32.dll")]
    public static extern short GetAsyncKeyState(int key);
    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")]
    public static extern uint GetWindowThreadProcessId(IntPtr window, out uint pid);
    [DllImport("user32.dll")]
    public static extern void keybd_event(byte key, byte scan, uint flags, UIntPtr extra);

    public static long[] FindStats(int pid, uint maxHp, uint maxMana) {
        var hits = new List<long>();
        IntPtr process = OpenProcess(0x0410, false, pid);
        if (process == IntPtr.Zero) throw new Exception("OpenProcess failed: " + Marshal.GetLastWin32Error());
        try {
            long address = 0;
            int mbiSize = Marshal.SizeOf(typeof(MBI64));
            while (address < 0x00007FFFFFFF0000L) {
                MBI64 info;
                if (VirtualQueryEx(process, new IntPtr(address), out info, mbiSize) == 0) break;
                long region = info.BaseAddress.ToInt64();
                long size = info.RegionSize.ToInt64();
                uint protection = info.Protect & 0xff;
                bool readable = protection == 0x02 || protection == 0x04 || protection == 0x20 || protection == 0x40 || protection == 0x80;
                if (info.State == 0x1000 && readable && (info.Protect & 0x100) == 0 && size > 0 && size < 1073741824) {
                    for (long offset = 0; offset < size;) {
                        int wanted = (int)Math.Min(2097152, size - offset);
                        byte[] data = new byte[wanted];
                        IntPtr read;
                        if (ReadProcessMemory(process, new IntPtr(region + offset), data, new IntPtr(wanted), out read)) {
                            int count = read.ToInt32();
                            for (int i = 0; i <= count - 16; i += 4) {
                                uint currentHp = BitConverter.ToUInt32(data, i);
                                uint foundMaxHp = BitConverter.ToUInt32(data, i + 4);
                                uint currentMana = BitConverter.ToUInt32(data, i + 8);
                                uint foundMaxMana = BitConverter.ToUInt32(data, i + 12);
                                if (foundMaxHp == maxHp && foundMaxMana == maxMana && currentHp > 0 && currentHp <= maxHp && currentMana <= maxMana)
                                    hits.Add(region + offset + i);
                            }
                        }
                        offset += wanted;
                    }
                }
                long next = region + size;
                if (next <= address) break;
                address = next;
            }
        } finally { CloseHandle(process); }
        return hits.ToArray();
    }

    public static uint[] ReadStats(IntPtr process, long address) {
        byte[] data = new byte[16];
        IntPtr read;
        if (!ReadProcessMemory(process, new IntPtr(address), data, new IntPtr(16), out read) || read.ToInt64() != 16) return null;
        return new uint[] { BitConverter.ToUInt32(data,0), BitConverter.ToUInt32(data,4), BitConverter.ToUInt32(data,8), BitConverter.ToUInt32(data,12) };
    }

    public static void Tap(byte key) {
        keybd_event(key, 0, 0, UIntPtr.Zero);
        keybd_event(key, 0, 2, UIntPtr.Zero);
    }
}
'@

function Get-ClientProcess {
    Get-Process -Name 'client' -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -like '*GiveriaAcademy*' } |
        Sort-Object StartTime -Descending |
        Select-Object -First 1
}

function Get-ForegroundProcessInfo {
    [uint32]$foregroundPid = 0
    $window = [GiveriaNative]::GetForegroundWindow()
    if ($window -eq [IntPtr]::Zero) { return $null }
    [void][GiveriaNative]::GetWindowThreadProcessId($window, [ref]$foregroundPid)
    try {
        $process = Get-Process -Id $foregroundPid -ErrorAction Stop
        [pscustomobject]@{ Id = [int]$foregroundPid; Name = $process.ProcessName }
    } catch {
        [pscustomobject]@{ Id = [int]$foregroundPid; Name = '?' }
    }
}

function Test-GiveriaForeground($Info, [int]$ClientPid) {
    if (-not $Info) { return $false }
    if ($Info.Id -eq $ClientPid) { return $true }
    if ($Info.Name -in @('client', 'giveria')) { return $true }
    return $false
}

Write-HelperLog "Giveria Academy Helper v$HelperVersion" Cyan
Write-Host "Wartosci startowe: max HP $MaxHp | max MP $MaxMana (biezace zasoby nie musza byc pelne)"
Write-Host "HP potion: $([math]::Round($PotionThreshold * 100))% | rotation: $RotationMs-$($RotationMs + $VariationMs) ms | target: $TargetMs ms"
Write-Host 'Klawisze: potion [,] | rotation [.] | target [Space]'
Write-Host 'F8 = start/pauza, F9 = zakoncz. Klawisze sa wysylane tylko gdy gra jest aktywnym oknem.'

$client = Get-ClientProcess
if (-not $client) { throw 'Nie znaleziono uruchomionego procesu client.exe z katalogu GiveriaAcademy.' }

Write-HelperLog "Proces klienta: PID $($client.Id), path=$($client.Path). Skanowanie HP/MP..." Cyan
$candidates = [GiveriaNative]::FindStats($client.Id, [uint32]$MaxHp, [uint32]$MaxMana)
if ($candidates.Count -eq 0) { throw "Nie znaleziono struktury statystyk. Sprawdz, czy podano AKTUALNE MAKSYMALNE wartosci: HP=$MaxHp i MP=$MaxMana. Biezace HP/MP nie musza byc pelne." }
Write-HelperLog "Kandydaci struktury: $($candidates.Count). Helper gotowy i domyslnie wstrzymany." Green
foreach ($candidateAddress in @($candidates)) {
    Write-HelperLog ("Adres kandydata: 0x{0:X16} typ={1}" -f [int64]$candidateAddress, $candidateAddress.GetType().FullName) Cyan
}

$handle = [GiveriaNative]::OpenProcess(0x0410, $false, $client.Id)
if ($handle -eq [IntPtr]::Zero) { throw 'Nie mozna otworzyc procesu do odczytu.' }

$running = [bool]$StartRunning
Remove-Item -LiteralPath $ControlPath -Force -ErrorAction SilentlyContinue
Set-Content -LiteralPath $StatePath -Value $(if ($running) { 'ON' } else { 'OFF' }) -Encoding ASCII
$f8Down = $false
$f9Down = $false
$nextRotation = (Get-NowMilliseconds) + $RotationMs
$nextTarget = (Get-NowMilliseconds) + $TargetMs
$nextPotion = 0L
$lastStatus = 0L
$firstRead = $true

try {
    while (-not $client.HasExited) {
        $guiToggle = Test-Path -LiteralPath $ControlPath
        if ($guiToggle) { Remove-Item -LiteralPath $ControlPath -Force -ErrorAction SilentlyContinue }
        $f8 = ([GiveriaNative]::GetAsyncKeyState(0x77) -band 0x8000) -ne 0
        $f9 = ([GiveriaNative]::GetAsyncKeyState(0x78) -band 0x8000) -ne 0
        if (($f8 -and -not $f8Down) -or $guiToggle) {
            $running = -not $running
            Set-Content -LiteralPath $StatePath -Value $(if ($running) { 'ON' } else { 'OFF' }) -Encoding ASCII
            Write-HelperLog ($(if ($running) { 'START' } else { 'PAUZA' })) $(if ($running) { 'Green' } else { 'Yellow' })
            $nextRotation = (Get-NowMilliseconds) + (Get-Random -Minimum $RotationMs -Maximum ($RotationMs+$VariationMs+1))
            $nextTarget = (Get-NowMilliseconds) + $TargetMs
        }
        if ($f9 -and -not $f9Down) { break }
        $f8Down = $f8; $f9Down = $f9

        $best = $null
        $validCandidates = 0
        foreach ($address in $candidates) {
            if ($firstRead) { Write-HelperLog ("PRZED ReadStats address=0x{0:X16} handle=0x{1:X}" -f [int64]$address, $handle.ToInt64()) Cyan }
            $stats = [GiveriaNative]::ReadStats($handle, [int64]$address)
            if ($null -eq $stats) { continue }
            [uint32]$readHp = $stats[0]
            [uint32]$readMaxHp = $stats[1]
            [uint32]$readMana = $stats[2]
            [uint32]$readMaxMana = $stats[3]
            if ($firstRead) { Write-HelperLog "PO ReadStats HP=$readHp/$readMaxHp MP=$readMana/$readMaxMana" Cyan }
            $validCandidates++
            $best = [pscustomobject]@{ Hp=$readHp; MaxHp=$readMaxHp; Mana=$readMana; MaxMana=$readMaxMana }
        }
        $firstRead = $false

        $now = Get-NowMilliseconds

        $foregroundInfo = Get-ForegroundProcessInfo
        $foreground = Test-GiveriaForeground $foregroundInfo $client.Id

        if ($now - $lastStatus -ge 1000) {
            $mode = if ($running) { 'ON' } else { 'OFF' }
            $fgName = if ($foregroundInfo) { "$($foregroundInfo.Name)($($foregroundInfo.Id))" } else { 'brak' }
            if ($best) {
                Write-HelperLog "HP $($best.Hp)/$($best.MaxHp) | MP $($best.Mana)/$($best.MaxMana) | $mode | aktywne: $fgName | gra: $foreground"
            } else {
                Write-HelperLog "BRAK ODCZYTU HP/MP | $mode | aktywne: $fgName | gra: $foreground" Red
            }
            $lastStatus = $now
        }
        if ($running -and $foreground -and $best) {
            $ratio = [double]$best.Hp / [double]$best.MaxHp
            if ($ratio -le $PotionThreshold -and $now -ge $nextPotion) {
                [GiveriaNative]::Tap(0xBC) # VK_OEM_COMMA
                Write-HelperLog 'ACTION POTION [,]' Magenta
                $nextPotion = $now + 350
            }
            if ($now -ge $nextRotation) {
                [GiveriaNative]::Tap(0xBE) # VK_OEM_PERIOD
                Write-HelperLog 'ACTION ROTATION [.]' Magenta
                $nextRotation = $now + (Get-Random -Minimum $RotationMs -Maximum ($RotationMs+$VariationMs+1))
            }
            if ($now -ge $nextTarget) {
                [GiveriaNative]::Tap(0x20) # VK_SPACE
                Write-HelperLog 'ACTION TARGET [Space]' Magenta
                $nextTarget = $now + $TargetMs
            }
        }

        Start-Sleep -Milliseconds 25
        $client.Refresh()
    }
} catch {
    Write-HelperLog "BLAD: $($_.Exception.GetType().FullName): $($_.Exception.Message)" Red
    Write-HelperLog "MIEJSCE: $($_.InvocationInfo.PositionMessage)" Red
} finally {
    Set-Content -LiteralPath $StatePath -Value 'STOPPED' -Encoding ASCII
    [void][GiveriaNative]::CloseHandle($handle)
    Write-HelperLog 'Zakonczono.' Yellow
}
