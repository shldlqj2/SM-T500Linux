#Requires -Version 7.4
# Use -BackupRoot for a fresh capture or -StageOnly to reuse an existing capture.
# The original tar retains symlinks and special files. Only regular files and
# directories are materialized on the host.
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[A-Za-z0-9]+$')]
    [string] $Serial,
    [string] $BackupRoot,
    [string] $FirmwareRoot,
    [switch] $StageOnly
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (!$BackupRoot) { $BackupRoot = Join-Path $repo "backups/$Serial" }
if (!$FirmwareRoot) { $FirmwareRoot = Join-Path $repo 'debian-gta4l/firmware' }
$BackupRoot = [IO.Path]::GetFullPath($BackupRoot)
$FirmwareRoot = [IO.Path]::GetFullPath($FirmwareRoot)

function Invoke-DeviceText([string] $Command) {
    $output = & $adbPath -s $Serial shell "su -c '$Command'"
    if ($LASTEXITCODE -ne 0) { throw "ADB shell failed ($LASTEXITCODE) for $Command" }
    $output
}

function Save-DeviceStream([string] $Command, [string] $Path, [long] $ExpectedBytes = -1) {
    $start = [Diagnostics.ProcessStartInfo]::new($adbPath)
    $start.UseShellExecute = $false
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    foreach ($argument in @('-s', $Serial, 'exec-out', "su -c '$Command'")) {
        $start.ArgumentList.Add($argument)
    }

    $partial = "$Path.partial"
    $stream = [IO.File]::Open($partial, 'CreateNew', 'Write', 'None')
    try {
        $process = [Diagnostics.Process]::Start($start)
        try {
            $errors = $process.StandardError.ReadToEndAsync()
            $process.StandardOutput.BaseStream.CopyTo($stream)
            $process.WaitForExit()
            $stderr = $errors.GetAwaiter().GetResult()
            if ($process.ExitCode -ne 0 -or $stderr.Trim()) {
                throw "ADB stream failed ($($process.ExitCode)) for $Command. $stderr"
            }
            if ($ExpectedBytes -ge 0 -and $stream.Length -ne $ExpectedBytes) {
                throw "$partial has $($stream.Length) bytes. Expected $ExpectedBytes."
            }
            $stream.Flush($true)
        } finally {
            $process.Dispose()
        }
    } finally {
        $stream.Dispose()
    }
    [IO.File]::Move($partial, $Path)
}

function Expand-RegularTar([string] $Archive, [string] $Destination) {
    $file = [IO.File]::OpenRead($Archive)
    try {
        if ($file.Length -lt 1024 -or $file.Length % 512 -ne 0) {
            throw "Invalid tar length for $Archive."
        }
        $footer = [byte[]]::new(1024)
        $file.Position = $file.Length - $footer.Length
        $file.ReadExactly($footer)
        if ($footer -ne 0) { throw "Missing end-of-archive blocks in $Archive." }
        $file.Position = 0
        $reader = [System.Formats.Tar.TarReader]::new($file, $true)
        try {
            while ($entry = $reader.GetNextEntry()) {
                if ($entry.EntryType -notin @('Directory', 'RegularFile', 'V7RegularFile')) {
                    continue
                }
                $path = [IO.Path]::GetFullPath((Join-Path $Destination $entry.Name))
                $prefix = [IO.Path]::TrimEndingDirectorySeparator($Destination) + [IO.Path]::DirectorySeparatorChar
                if (!$path.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) -and $path -ne $Destination) {
                    throw "Unsafe tar entry $($entry.Name)"
                }
                if ($entry.EntryType -eq 'Directory') {
                    $null = [IO.Directory]::CreateDirectory($path)
                    continue
                }
                $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
                if (Test-Path -LiteralPath $path -PathType Leaf) {
                    $archiveHash = if ($entry.DataStream) {
                        [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($entry.DataStream))
                    } else {
                        [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([byte[]]::new(0)))
                    }
                    if ((Get-FileHash -LiteralPath $path).Hash -ne $archiveHash) {
                        throw "Existing file conflicts with tar entry $($entry.Name). Full archive retained at $Archive."
                    }
                    continue
                }
                $output = [IO.File]::Open($path, 'CreateNew', 'Write', 'None')
                try {
                    if ($entry.DataStream) { $entry.DataStream.CopyTo($output) }
                    if ($output.Length -ne $entry.Length) { throw "Incomplete tar entry $($entry.Name)" }
                } finally {
                    $output.Dispose()
                }
            }
        } finally {
            $reader.Dispose()
        }
    } finally {
        $file.Dispose()
    }
}

function New-DeviceBackup {
    $adbPath = (Get-Command adb -CommandType Application | Select-Object -First 1).Source
    $devices = & $adbPath devices -l
    if ($LASTEXITCODE -ne 0 -or !($devices -match "^$Serial\s+device\s")) {
        throw "ADB device $Serial is unavailable."
    }
    $identity = Invoke-DeviceText 'id'
    if ($identity -notmatch '^uid=0\(root\)') { throw "Root unavailable for $Serial." }
    $product = Invoke-DeviceText 'getprop ro.product.device'
    if ($product -notmatch '^gta4l(wifi)?$') { throw "Unexpected product $product on $Serial." }
    $byName = (Invoke-DeviceText 'for d in /dev/block/bootdevice/by-name /dev/block/by-name; do if [ -b "$d/boot" ]; then echo "$d"; break; fi; done')
    if (!$byName) { throw 'No named block directory containing boot.' }

    if (Test-Path -LiteralPath $BackupRoot) { throw "Backup path already exists. Choose a fresh -BackupRoot. $BackupRoot" }
    $partitionRoot = Join-Path $BackupRoot 'partitions'
    $null = [IO.Directory]::CreateDirectory($partitionRoot)
    $null = [IO.Directory]::CreateDirectory($extractRoot)

    $gpt = Invoke-DeviceText 'if command -v sgdisk >/dev/null; then sgdisk --print /dev/block/mmcblk0 || echo "sgdisk failed; see sysfs below"; fi'
    $sysfs = Invoke-DeviceText 'set -e; for p in /sys/block/mmcblk0/mmcblk0p*; do echo "[$p]"; cat "$p/uevent"; printf "start="; cat "$p/start"; printf "size="; cat "$p/size"; done'
    @('# sgdisk --print /dev/block/mmcblk0') + $gpt + @('', '# eMMC sysfs metadata (start and size in 512-byte sectors)') + $sysfs |
        Set-Content -LiteralPath (Join-Path $BackupRoot 'partition-table.txt') -Encoding utf8

    $deviceInfo = Join-Path $BackupRoot 'device-info.txt'
    @('=== adb devices -l ===', ($devices -match "^$Serial\s"), '', '=== Magisk id ===', $identity) |
        Set-Content -LiteralPath $deviceInfo -Encoding utf8
    foreach ($command in @('cat /proc/cmdline', 'getprop', 'dmesg', 'cat /proc/mounts', "ls -l $byName")) {
        @('', "=== $command ===") + (Invoke-DeviceText $command) | Add-Content -LiteralPath $deviceInfo -Encoding utf8
    }

    $partitionMetadata = @{}
    foreach ($record in (($sysfs -join [char]10) -split '(?m)(?=^\[/sys/)')) {
        if ($record -match '(?m)^PARTNAME=([a-zA-Z0-9_.-]+)$') {
            $name = $Matches[1]
            if ($record -notmatch '(?m)^DEVNAME=(mmcblk0p\d+)$') { throw "Missing block node for $name." }
            $node = $Matches[1]
            if ($record -notmatch '(?m)^size=(\d+)$') { throw "Missing sector count for $name." }
            $partitionMetadata[$name] = @{ Node = $node; Sectors = [long]$Matches[1] }
        }
    }
    $required = @('boot', 'recovery', 'dtbo', 'efs', 'sec_efs', 'apnhlos')
    foreach ($name in $required) {
        if (!$partitionMetadata.ContainsKey($name)) { throw "Required partition $name is absent." }
    }
    $names = @($required + @('fsg', 'fsc', 'bluetooth', 'qupfw', 'grd_fw', 'pmic', 'imagefv', 'toolsfv') +
        @($partitionMetadata.Keys | Sort-Object | Where-Object { $_ -match '^(modem|mba|radio|persist|adsp|cdsp|dsp|wlan|firmware)' })) |
        Where-Object { $partitionMetadata.ContainsKey($_) } | Select-Object -Unique

    $inventory = foreach ($name in $names) {
        $metadata = $partitionMetadata[$name]
        $expected = $metadata.Sectors * 512
        $block = "$byName/$name"
        if ((Invoke-DeviceText "readlink -f $block") -ne "/dev/block/$($metadata.Node)") { throw "Unexpected block target for $name." }
        $relative = "partitions/$name.img"
        $dump = Join-Path $BackupRoot $relative
        Write-Host "Reading $name ($expected bytes)"
        Save-DeviceStream "dd if=$block bs=1M 2>/dev/null" $dump $expected
        $hostHash = (Get-FileHash -LiteralPath $dump -Algorithm SHA256).Hash.ToLowerInvariant()
        $deviceHash = ((Invoke-DeviceText "sha256sum $block") -split '\s+')[0].ToLowerInvariant()
        if ($deviceHash -notmatch '^[0-9a-f]{64}$') { throw "Invalid device hash for $name." }
        [pscustomobject]@{
            Partition = $name; Block = $metadata.Node; Sectors = $metadata.Sectors
            ExpectedBytes = $expected; DumpBytes = (Get-Item -LiteralPath $dump).Length
            Image = $relative; SHA256 = $hostHash; DeviceSHA256 = $deviceHash; Match = ($hostHash -eq $deviceHash)
        }
    }
    $inventory | Export-Csv -LiteralPath (Join-Path $BackupRoot 'partition-inventory.csv')
    $inventory | ForEach-Object { "$($_.SHA256)  $($_.Image)" } |
        Set-Content -LiteralPath (Join-Path $BackupRoot 'SHA256SUMS.txt') -Encoding ascii
    foreach ($row in $inventory) {
        if ((Get-FileHash -LiteralPath (Join-Path $BackupRoot $row.Image)).Hash -ne $row.SHA256) {
            throw "Host checksum verification failed for $($row.Image)."
        }
        if (!$row.Match) { Write-Warning "Live block checksum differed for $($row.Partition). See partition-inventory.csv." }
    }

    $requestedPaths = @(
        'vendor/firmware', 'vendor/firmware_mnt/image', 'vendor/firmware-modem', 'vendor/bt_firmware/image',
        'mnt/vendor/persist/sensors', 'persist/sensors', 'vendor/etc/sensors',
        'vendor/lib64/rfsa/adsp', 'vendor/lib/rfsa/adsp', 'vendor/dsp/adsp', 'vendor/dsp/cdsp'
    )
    $existingPaths = Invoke-DeviceText ('for p in ' + ($requestedPaths -join ' ') + '; do if [ -d "/$p" ]; then echo "$p"; fi; done')
    foreach ($requiredPath in @('vendor/firmware', 'vendor/firmware_mnt/image')) {
        if ($existingPaths -cnotcontains $requiredPath) { throw "Missing required firmware directory /$requiredPath." }
    }
    $requestedPaths | ForEach-Object { "/$_ : $(if ($_ -cin $existingPaths) { 'captured' } else { 'absent' })" } |
        Set-Content -LiteralPath (Join-Path $BackupRoot 'source-paths.txt') -Encoding utf8
    $archive = Join-Path $extractRoot 'android-files.tar'
    Write-Host 'Reading mounted firmware and sensor files'
    Save-DeviceStream ('tar -cf - -C / ' + ($existingPaths -join ' ')) $archive

    $socinfo = @('hw_platform', 'platform_subtype', 'platform_subtype_id', 'platform_version', 'revision', 'soc_id')
    $socRoot = Join-Path $extractRoot 'socinfo'
    $null = [IO.Directory]::CreateDirectory($socRoot)
    foreach ($field in $socinfo) {
        Save-DeviceStream "cat /sys/devices/soc0/$field" (Join-Path $socRoot $field)
    }
}

$extractRoot = Join-Path $BackupRoot 'extracted'
if (!$StageOnly) { New-DeviceBackup }
Expand-RegularTar (Join-Path $extractRoot 'android-files.tar') $extractRoot
if (!(Test-Path -LiteralPath (Join-Path $extractRoot 'vendor/firmware') -PathType Container)) {
    throw "Missing extracted firmware in $extractRoot."
}

function Copy-StageFile([string] $Source, [string] $Destination) {
    $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Destination))
    if (Test-Path -LiteralPath $Destination) {
        if ((Get-FileHash -LiteralPath $Source).Hash -ne (Get-FileHash -LiteralPath $Destination).Hash) {
            throw "Staged file differs. Use a fresh -FirmwareRoot. $Destination"
        }
        return
    }
    [IO.File]::Copy($Source, $Destination, $false)
}

$libFirmware = Join-Path $FirmwareRoot 'lib/firmware'
$qcomFirmware = Join-Path $libFirmware 'qcom/sm6115/Samsung/gta4l'
$qcomShare = Join-Path $FirmwareRoot 'usr/share/qcom/sm6115/Samsung/gta4l'
$prefixes = @('adsp', 'cdsp', 'modem', 'mba', 'a610_zap', 'venus', 'wlanmdsp', 'ipa_fws', 'bdwlan')
$pattern = '^(' + ($prefixes -join '|') + ')'
$staged = @{}
foreach ($image in @('vendor/firmware_mnt/image', 'vendor/firmware-modem/image', 'vendor/bt_firmware/image')) {
    $directory = Join-Path $extractRoot $image
    if (!(Test-Path -LiteralPath $directory -PathType Container)) { continue }
    foreach ($file in (Get-ChildItem -LiteralPath $directory -File | Where-Object Name -Match $pattern)) {
        $name = $file.Name.ToLowerInvariant()
        # Match the importer: later partitions take priority for equal names.
        $staged[$name] = $file.FullName
    }
}
foreach ($prefix in $prefixes) {
    if ($staged.ContainsKey("$prefix.mdt") -and !$staged.ContainsKey("$prefix.mbn") -and
        ($staged.Keys -match "^$prefix\.b\d\d$")) {
        $staged["$prefix.mbn"] = $staged["$prefix.mdt"]
    }
}
foreach ($name in ($staged.Keys | Sort-Object)) {
    Copy-StageFile $staged[$name] (Join-Path $qcomFirmware $name)
}
foreach ($file in (Get-ChildItem -LiteralPath (Join-Path $extractRoot 'vendor/firmware') -File -Recurse |
    Where-Object Name -Match '^(Himax_firmware_.*\.bin|novatek_ts_fw_.*\.bin|focal.*_ts_fw_.*\.bin|fs1801\.fsm)$')) {
    Copy-StageFile $file.FullName (Join-Path $libFirmware $file.Name)
}

$registry = 'mnt/vendor/persist/sensors/registry'
if (!(Test-Path -LiteralPath (Join-Path $extractRoot $registry))) { $registry = 'persist/sensors/registry' }
$shareDirectories = [ordered]@{
    'dsp/adsp' = 'vendor/dsp/adsp'
    'dsp/cdsp' = 'vendor/dsp/cdsp'
    'sensors/registry' = "$registry/registry"
    'sensors/config.kapali' = "$registry/config"
    'socinfo' = 'socinfo'
}
foreach ($destination in $shareDirectories.Keys) {
    $source = Join-Path $extractRoot $shareDirectories[$destination]
    if (!(Test-Path -LiteralPath $source -PathType Container)) { continue }
    foreach ($file in (Get-ChildItem -LiteralPath $source -File -Recurse)) {
        $relative = [IO.Path]::GetRelativePath($source, $file.FullName)
        Copy-StageFile $file.FullName (Join-Path $qcomShare "$destination/$relative")
    }
}
foreach ($pair in @(@('sns_reg_config', 'sns_reg.conf'), @('sns_reg_version', 'sns_reg_version'))) {
    $source = Join-Path $extractRoot "$registry/$($pair[0])"
    if (Test-Path -LiteralPath $source -PathType Leaf) {
        Copy-StageFile $source (Join-Path $qcomShare "sensors/$($pair[1])")
    }
}
Write-Host "Finished firmware staging in $FirmwareRoot"
if (!$StageOnly -and (Import-Csv -LiteralPath (Join-Path $BackupRoot 'partition-inventory.csv') | Where-Object Match -EQ 'False')) {
    throw 'At least one device checksum differed. See partition-inventory.csv.'
}
