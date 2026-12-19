[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$Original,
    [Parameter(Mandatory=$true)][string]$Destination,
    [string]$Native="$PSScriptRoot/prebuilt"
)
$ErrorActionPreference="Stop"
$source=(Resolve-Path -LiteralPath $Original).Path
$target=(New-Item -ItemType Directory -Path $Destination -Force).FullName
if ($source -eq $target) { throw 'Use a separate output directory' }
Add-Type -AssemblyName System.IO.Compression.FileSystem
foreach($kind in @('debug','release')){
    $file=Join-Path $target "android_$kind.apk"
    if(Test-Path -LiteralPath $file){throw "Output already exists at $file"}
    Copy-Item -LiteralPath "$source/android_$kind.apk" -Destination $file
    $z=[IO.Compression.ZipFile]::Open($file,[IO.Compression.ZipArchiveMode]::Update)
    try {
        $dex=@($z.Entries|Where-Object {$_.FullName -match '^classes[0-9]*\.dex$'}).Count+1
        $null=[IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z,"$Native/classes.dex","classes$dex.dex",[IO.Compression.CompressionLevel]::NoCompression)
        foreach($abi in @('arm64-v8a','x86_64')){
            $null=[IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z,"$Native/$abi/libswme_host.so","lib/$abi/libswme_host.so",[IO.Compression.CompressionLevel]::NoCompression)
        }
    } finally { $z.Dispose() }
    Write-Output $file
}
