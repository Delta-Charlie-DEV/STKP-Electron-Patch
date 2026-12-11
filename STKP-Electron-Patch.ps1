param([switch]$Restore)
$ErrorActionPreference = 'Stop'
$log = Join-Path $env:TEMP ('STKP-Electron-Patch-v1.0.1-' + (Get-Date -Format yyyyMMdd-HHmmss) + '.log')
Start-Transcript -Path $log | Out-Null
try {
$root = Join-Path $env:LOCALAPPDATA 'Programs\simtoolkitpro'
$backup = "$root.original"
$stage = "$root.patch-stage"
function Get-RunningStkp {
    Get-CimInstance Win32_Process -Filter "Name='SimToolkitPro.exe'" | Where-Object {
        -not $_.ExecutablePath -or $_.ExecutablePath -eq "$root\SimToolkitPro.exe"
    }
}
# Use an exact same-volume directory rename, never a nested Move-Item.
function Move-DirectoryWithRetry([string]$source, [string]$destination) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $attempt = 0
    while ($true) {
        if (!(Test-Path -LiteralPath $source -PathType Container)) { throw "Source directory missing: $source" }
        if (Test-Path -LiteralPath $destination) { throw "Destination already exists: $destination" }
        $attempt++
        Write-Host "Directory move attempt $attempt : $source -> $destination"
        try {
            [IO.Directory]::Move($source, $destination)
            Write-Host 'Directory move successful.'
            return
        } catch {
            $failure = $_
            Write-Warning ("Directory move failed: {0}" -f $failure.Exception.Message)
            if ($clock.Elapsed.TotalSeconds -ge 30) { throw $failure }
            $remaining = [Math]::Max(0, [Math]::Ceiling(30 - $clock.Elapsed.TotalSeconds))
            Write-Host "Close File Explorer or terminal windows accessing the affected folders. Retrying ($remaining seconds remaining)..." -ForegroundColor Yellow
            Start-Sleep -Seconds 2
        }
    }
}
function Assert-StageClosed {
    $prefix = $stage.TrimEnd('\') + '\'
    $clock = [Diagnostics.Stopwatch]::StartNew()
    do {
        $running = @(Get-CimInstance Win32_Process | Where-Object {
            $_.ExecutablePath -and $_.ExecutablePath.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)
        })
        if ($running.Count -eq 0) { return }
        foreach ($entry in $running) { Write-Warning "Staging process still running: $($entry.Name) PID $($entry.ProcessId)" }
        Start-Sleep -Seconds 1
    } while ($clock.Elapsed.TotalSeconds -lt 30)
    throw 'Staging processes are still running. Installation stopped before moving the original.'
}
function Confirm-Action([string]$message) {
    (Read-Host "$message [y/N]") -match '^(y|yes|o|oui)$'
}
function Wait-StkpClosed([int]$seconds) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while (@(Get-RunningStkp).Count -gt 0 -and $clock.Elapsed.TotalSeconds -lt $seconds) {
        Write-Progress -Activity 'Waiting for SimToolkitPro to close' -Status ('{0}/{1} seconds' -f [int]$clock.Elapsed.TotalSeconds,$seconds) -PercentComplete ([Math]::Min(100,100*$clock.Elapsed.TotalSeconds/$seconds))
        Start-Sleep -Milliseconds 500
    }
    Write-Progress -Activity 'Waiting for SimToolkitPro to close' -Completed
    return (@(Get-RunningStkp).Count -eq 0)
}
function Assert-Closed {
    $running = @(Get-RunningStkp)
    if ($running.Count -eq 0) { return }
    Write-Host 'SimToolkitPro is running. Save your work and finish any active flight first.' -ForegroundColor Yellow
    if (!(Confirm-Action 'Close SimToolkitPro now?')) {
        Write-Host 'Cancelled. Installation unchanged.' -ForegroundColor Yellow
        exit 0
    }
    foreach ($entry in $running) {
        if ($entry.ExecutablePath -ne "$root\SimToolkitPro.exe") { continue }
        $proc = Get-Process -Id $entry.ProcessId -ErrorAction SilentlyContinue
        if ($proc -and $proc.MainWindowHandle -ne 0) { [void]$proc.CloseMainWindow() }
    }
    if (!(Wait-StkpClosed 30)) {
        Write-Host 'SimToolkitPro is still running. Forced closure may lose unsaved data.' -ForegroundColor Yellow
        if (!(Confirm-Action 'Force close remaining SimToolkitPro processes?')) {
            Write-Host 'Cancelled. Installation unchanged.' -ForegroundColor Yellow
            exit 0
        }
        foreach ($entry in @(Get-RunningStkp)) {
            if ($entry.ExecutablePath -ne "$root\SimToolkitPro.exe") { continue }
            Stop-Process -Id $entry.ProcessId -Force -ErrorAction SilentlyContinue
        }
        if (!(Wait-StkpClosed 10)) {
            Write-Host 'Unable to close all processes. Close SimToolkitPro manually and retry. Installation unchanged.' -ForegroundColor Yellow
            exit 1
        }
    }
    Write-Host 'SimToolkitPro closed. Continuing...' -ForegroundColor Green
}
# Copy all icon resources, including their original language and group IDs.
function Copy-OriginalIcons($source, $destination) {
    if (-not ('StkpIconResources' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.ComponentModel;
public static class StkpIconResources {
    delegate bool Names(IntPtr h, IntPtr t, IntPtr n, IntPtr p);
    delegate bool Langs(IntPtr h, IntPtr t, IntPtr n, ushort l, IntPtr p);
    [DllImport("kernel32", CharSet=CharSet.Unicode, SetLastError=true)] static extern IntPtr LoadLibraryEx(string f, IntPtr h, uint flags);
    [DllImport("kernel32")] static extern bool FreeLibrary(IntPtr h);
    [DllImport("kernel32", CharSet=CharSet.Unicode, SetLastError=true)] static extern bool EnumResourceNames(IntPtr h, IntPtr t, Names cb, IntPtr p);
    [DllImport("kernel32", CharSet=CharSet.Unicode, SetLastError=true)] static extern bool EnumResourceLanguages(IntPtr h, IntPtr t, IntPtr n, Langs cb, IntPtr p);
    [DllImport("kernel32", CharSet=CharSet.Unicode, SetLastError=true)] static extern IntPtr FindResourceEx(IntPtr h, IntPtr t, IntPtr n, ushort l);
    [DllImport("kernel32", SetLastError=true)] static extern uint SizeofResource(IntPtr h, IntPtr r);
    [DllImport("kernel32", SetLastError=true)] static extern IntPtr LoadResource(IntPtr h, IntPtr r);
    [DllImport("kernel32")] static extern IntPtr LockResource(IntPtr h);
    [DllImport("kernel32", CharSet=CharSet.Unicode, SetLastError=true)] static extern IntPtr BeginUpdateResource(string f, bool delete);
    [DllImport("kernel32", CharSet=CharSet.Unicode, SetLastError=true)] static extern bool UpdateResource(IntPtr h, IntPtr t, IntPtr n, ushort l, IntPtr data, uint size);
    [DllImport("kernel32", CharSet=CharSet.Unicode, SetLastError=true)] static extern bool EndUpdateResource(IntPtr h, bool discard);
    public static void Copy(string source, string destination) {
        IntPtr src=LoadLibraryEx(source,IntPtr.Zero,2), dst=IntPtr.Zero;
        if(src==IntPtr.Zero) throw new Win32Exception();
        bool ok=false; int error=0;
        try {
            dst=BeginUpdateResource(destination,false);
            if(dst==IntPtr.Zero) throw new Win32Exception();
            foreach(int type in new int[]{3,14}) {
                int count=0;
                Names names=delegate(IntPtr h,IntPtr t,IntPtr n,IntPtr p) {
                    Langs langs=delegate(IntPtr hh,IntPtr tt,IntPtr nn,ushort l,IntPtr pp) {
                        IntPtr r=FindResourceEx(hh,tt,nn,l);
                        if(r==IntPtr.Zero) {error=Marshal.GetLastWin32Error(); return false;}
                        uint size=SizeofResource(hh,r);
                        IntPtr data=LockResource(LoadResource(hh,r));
                        if(data==IntPtr.Zero || size==0 || !UpdateResource(dst,tt,nn,l,data,size)) {error=Marshal.GetLastWin32Error(); return false;}
                        count++; return true;
                    };
                    return EnumResourceLanguages(h,t,n,langs,IntPtr.Zero);
                };
                if(!EnumResourceNames(src,new IntPtr(type),names,IntPtr.Zero) || count==0) throw new Win32Exception(error!=0?error:Marshal.GetLastWin32Error());
            }
            ok=true;
        } finally {
            bool committed=dst==IntPtr.Zero || EndUpdateResource(dst,!ok);
            FreeLibrary(src);
            if(ok && !committed) throw new Win32Exception();
        }
    }
}
'@
    }
    [StkpIconResources]::Copy($source,$destination)
}
$step = 0
$timer = [Diagnostics.Stopwatch]::StartNew()
function Step([string]$message) {
    $script:step++
    Write-Host ("[{0:00}/13] {1} (elapsed: {2:mm\:ss})" -f $script:step,$message,$timer.Elapsed) -ForegroundColor Cyan

}
Write-Host 'STKP Electron Patch v1.0.1' -ForegroundColor Cyan
function Verify-Archive($file, $name, $sumsUrl) {
    $sumFile = "$file.sha256.txt"
    Run curl.exe @('-fLsS', $sumsUrl, '-o', $sumFile)
    $sums = [System.IO.File]::ReadAllText($sumFile)
    $pattern = '(?m)^([a-fA-F0-9]{64})[ \t]+\*?' + [regex]::Escape($name) + '[ \t]*\r?$'
    $match = [regex]::Match($sums, $pattern)
    if (!$match.Success) { throw "Checksum entry not found: $name ($sumFile)" }
    $expected = $match.Groups[1].Value
    $actual = (Get-FileHash $file -Algorithm SHA256).Hash
    if ($actual -ne $expected) { throw "Checksum mismatch: $name; expected $expected; actual $actual" }
    Write-Host "SHA256 verified: $name" -ForegroundColor Green
}
function Run($exe, $arguments) {
    & $exe @arguments
    if ($LASTEXITCODE -ne 0) { throw "$exe failed ($LASTEXITCODE)" }
}
Assert-Closed
if ($Restore) {
    if (!(Test-Path "$backup\SimToolkitPro.exe")) { throw 'Original installation backup not found.' }
    $discard = "$root.patched-$(Get-Date -Format yyyyMMdd-HHmmss)"
    Move-DirectoryWithRetry $root $discard
    try { Move-DirectoryWithRetry $backup $root } catch {
        $restoreFailure = $_
        try { Move-DirectoryWithRetry $discard $root } catch {
            throw "Restore and rollback failed. Preserve both directories: $backup and $discard. Error: $_"
        }
        throw $restoreFailure
    }
    Write-Host 'Original installation restored. User data was not rolled back.'
    return
}
if ((Test-Path $backup) -or (Test-Path $stage)) { throw 'Backup or staging directory already exists. Stop and inspect it.' }
if (!(Test-Path "$root\resources\app.asar")) { throw 'Standard SimToolkitPro installation not found.' }
$work = Join-Path $env:TEMP ('stkp-patch-' + [guid]::NewGuid())
New-Item -ItemType Directory $work | Out-Null
$completed = $false
$originalRestoredAfterFailure = $false
$oldPath = $env:Path
Push-Location $work
try {
    Step 'Downloading portable Node.js'
    Run curl.exe @('-fLsS','https://nodejs.org/dist/v24.11.1/node-v24.11.1-win-x64.zip','-o',"$work\node.zip")
    Verify-Archive "$work\node.zip" 'node-v24.11.1-win-x64.zip' 'https://nodejs.org/dist/v24.11.1/SHASUMS256.txt'
    Step 'Extracting Node.js'
    New-Item -ItemType Directory "$work\node" | Out-Null
    Run tar.exe @('-xf',"$work\node.zip",'-C',"$work\node")
    $env:Path = "$work\node\node-v24.11.1-win-x64;$oldPath"
    Step 'Preparing dependencies (may take a minute)'
    $npmLog = "$log.npm.txt"
    Write-Host 'Installing dependencies (details in npm log)...'
    $savedPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        & npm.cmd init -y --silent *> $npmLog
        if ($LASTEXITCODE -ne 0) { throw "npm init failed; see $npmLog" }
        & npm.cmd install --ignore-scripts '@electron/asar@4.3.4' 'https://github.com/WiseLibs/better-sqlite3/archive/refs/tags/v12.12.0.tar.gz' *>> $npmLog
        if ($LASTEXITCODE -ne 0) { throw "npm install failed; see $npmLog" }
    } finally { $ErrorActionPreference = $savedPreference }
    Copy-Item "$work\package-lock.json" "$log.package-lock.json"
    $savedPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        & npm.cmd audit --json 2>> $npmLog | Set-Content "$log.audit.json" -Encoding UTF8
        $auditExit = $LASTEXITCODE
    } finally { $ErrorActionPreference = $savedPreference }
    $audit = Get-Content "$log.audit.json" -Raw | ConvertFrom-Json
    if ($auditExit -ne 0 -or $null -eq $audit.metadata.vulnerabilities -or $audit.metadata.vulnerabilities.total -ne 0) { throw "Dependency audit failed or reported vulnerabilities; see $log.audit.json" }
    Write-Host 'Dependencies installed; npm audit: 0 vulnerabilities.' -ForegroundColor Green
    Step 'Downloading Electron 43.9.1'
    Run curl.exe @('-fLsS','https://github.com/electron/electron/releases/download/v43.9.1/electron-v43.9.1-win32-x64.zip','-o',"$work\electron.zip")
    Verify-Archive "$work\electron.zip" 'electron-v43.9.1-win32-x64.zip' 'https://github.com/electron/electron/releases/download/v43.9.1/SHASUMS256.txt'
    Step 'Extracting Electron (may take several minutes)'
    New-Item -ItemType Directory $stage | Out-Null
    Run tar.exe @('-xf',"$work\electron.zip",'-C',$stage)
    Step 'Downloading SQLite native module'
    Run curl.exe @('-fLsS','https://github.com/WiseLibs/better-sqlite3/releases/download/v12.12.0/better-sqlite3-v12.12.0-electron-v148-win32-x64.tar.gz','-o',"$work\sqlite.tar.gz")
    $release = Invoke-RestMethod 'https://api.github.com/repos/WiseLibs/better-sqlite3/releases/tags/v12.12.0'
    $asset = $release.assets | Where-Object name -eq 'better-sqlite3-v12.12.0-electron-v148-win32-x64.tar.gz' | Select-Object -First 1
    if ($asset.digest -match '^sha256:([a-fA-F0-9]{64})$') {
        if ((Get-FileHash "$work\sqlite.tar.gz" -Algorithm SHA256).Hash -ne $Matches[1]) { throw 'SQLite checksum verification failed.' }
    } else { throw 'SQLite publisher SHA256 digest unavailable; installation stopped.' }
    Write-Host 'SHA256 verified: SQLite native module' -ForegroundColor Green
    Run tar.exe @('-xzf',"$work\sqlite.tar.gz",'-C',"$work\node_modules\better-sqlite3")
    Step 'Reading ASAR index and extracting startup files only'
    $app = "$stage\resources\app.asar"
    $helper = "$work\rewrite-asar.js"
    @'
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const [mode, source, work, dest] = process.argv.slice(2);
const fd = fs.openSync(source, 'r');
function read(n, pos) { const b=Buffer.alloc(n); let i=0; while(i<n){const k=fs.readSync(fd,b,i,n-i,pos+i);if(!k)throw Error('Unexpected EOF');i+=k;}return b; }
const size=read(8,0); if(size.readUInt32LE(0)!==4)throw Error('Invalid ASAR size pickle');
const hs=size.readUInt32LE(4); if(hs<8 || hs>128*1024*1024)throw Error('Invalid ASAR header size');
const raw=read(hs,8), len=raw.readUInt32LE(4);
if(len>hs-8)throw Error('Invalid ASAR header');
const header=JSON.parse(raw.subarray(8,8+len).toString('utf8')), base=8+hs;
const payload=fs.fstatSync(fd).size-base;
function entry(name){let n=header;for(const part of name.split('/'))n=n.files?.[part];return n;}
function extract(name){const n=entry(name);if(!n||n.files||n.link)throw Error('Invalid entry '+name);return n.unpacked?fs.readFileSync(path.join(source+'.unpacked',name)):read(n.size,base+Number(n.offset));}
function integrity(b){const hash=x=>crypto.createHash('sha256').update(x).digest('hex');const blockSize=4194304,blocks=[];for(let i=0;i<b.length;i+=blockSize)blocks.push(hash(b.subarray(i,i+blockSize)));if(!blocks.length)blocks.push(hash(b));return {algorithm:'SHA256',hash:hash(b),blockSize,blocks};}
if(mode==='extract'){
 for(const name of ['main.js','package.json'])fs.writeFileSync(path.join(work,name),extract(name));
 fs.closeSync(fd);process.exit(0);
}
if(mode!=='rewrite')throw Error('Unknown mode');
const unpacked=dest+'.unpacked';
if(fs.existsSync(source+'.unpacked'))fs.cpSync(source+'.unpacked',unpacked,{recursive:true});
const modules=entry('node_modules');if(!modules?.files?.['better-sqlite3'])throw Error('Original SQLite entry missing');
function tree(dir){const files={};for(const item of fs.readdirSync(dir,{withFileTypes:true})){const p=path.join(dir,item.name);if(item.isDirectory())files[item.name]=tree(p);else if(item.isFile()){const b=fs.readFileSync(p);files[item.name]={size:b.length,unpacked:true,integrity:integrity(b)};}else throw Error('Unsupported SQLite entry '+p);}return {files};}
for(const name of ['better-sqlite3','bindings','file-uri-to-path']){
 if(name!=='better-sqlite3' && modules.files[name])continue;
 const from=path.join(work,'node_modules',name),to=path.join(unpacked,'node_modules',name);
 if(!fs.existsSync(from))throw Error('Missing dependency '+name);
 fs.rmSync(to,{recursive:true,force:true});fs.mkdirSync(path.dirname(to),{recursive:true});fs.cpSync(from,to,{recursive:true});modules.files[name]=tree(from);
}
const main=fs.readFileSync(path.join(work,'main.js'));
header.files['main.js']={size:main.length,offset:String(payload),integrity:integrity(main)};
const json=Buffer.from(JSON.stringify(header)), padded=(json.length+3)&~3;
const h=Buffer.alloc(8+padded);h.writeUInt32LE(4+padded,0);h.writeUInt32LE(json.length,4);json.copy(h,8);
const prefix=Buffer.alloc(8);prefix.writeUInt32LE(4,0);prefix.writeUInt32LE(h.length,4);
const out=fs.openSync(dest,'wx');
function write(b){let i=0;while(i<b.length)i+=fs.writeSync(out,b,i,b.length-i);}
try{write(prefix);write(h);let done=0,last=-1;while(done<payload){const b=read(Math.min(8*1024*1024,payload-done),base+done);write(b);done+=b.length;const percent=Math.floor(done*100/payload);if(percent>=last+10||percent===100){console.log('ASAR payload: '+percent+'% ('+Math.round(done/1048576)+' / '+Math.round(payload/1048576)+' MiB)');last=percent;}}write(main);}finally{fs.closeSync(out);fs.closeSync(fd);}
async function verify() {
const asar=await import('@electron/asar');
if(!asar.extractFile(dest,'main.js').equals(main))throw Error('Rewritten main.js verification failed');
if(!asar.extractFile(dest,'package.json').equals(fs.readFileSync(path.join(work,'package.json'))))throw Error('Package verification failed');
const native=path.join('node_modules','better-sqlite3','build','Release','better_sqlite3.node');
const nativeEntry=entry(native.split(path.sep).join('/'));
if(!nativeEntry?.unpacked)throw Error('SQLite native entry missing from rebuilt index');
if(!fs.existsSync(path.join(unpacked,native)))throw Error('SQLite native file missing from unpacked directory');
if(!asar.extractFile(dest,native).equals(fs.readFileSync(path.join(work,native))))throw Error('SQLite archive verification failed');
console.log('ASAR verification: OK');
}
verify().catch(e=>{console.error(e);process.exitCode=1;});
'@ | Set-Content $helper -Encoding ASCII
    Run node.exe @($helper,'extract',"$root\resources\app.asar",$work,$app)
    $pkg = Get-Content "$work\package.json" -Raw | ConvertFrom-Json
    if ($pkg.version -ne '1.3.6' -or $pkg.name -ne 'simtoolkitpro') { throw 'Unsupported STKP package.' }
    Step 'Applying compatibility changes'
    $main = "$work\main.js"
    $js = [IO.File]::ReadAllText($main)
    $changes = [ordered]@{
        'process.env.NODE_TLS_REJECT_UNAUTHORIZED="0"' = 'process.env.NODE_TLS_REJECT_UNAUTHORIZED="1"'
        'webSecurity:!1' = 'webSecurity:!0'
        'r.app.commandLine.appendSwitch("disable-features","OutOfBlinkCors,CrossOriginOpenerPolicy")' = 'void 0'
        '_.checkForUpdatesAndNotify()' = 'Promise.resolve(null)'
    }
    foreach ($key in $changes.Keys) {
        if (!$js.Contains($key)) { throw "Expected startup code not found: $key" }
        $js = $js.Replace($key,$changes[$key])
    }
    $titlePatch = @'
;require('electron').app.on('browser-window-created', function(event, win) {
    const suffix = ' - Electron Patch v1.0.1';
    function isMain() { return /\/resources\/app(?:\.asar)?\/index\.html(?:[?#]|$)/i.test(win.webContents.getURL()); }
    function label(title) { return title.endsWith(suffix) ? title : title + suffix; }
    win.on('page-title-updated', function(event, title) {
        if (!win.isDestroyed() && isMain()) { event.preventDefault(); win.setTitle(label(title)); }
    });
    win.webContents.on('did-finish-load', function() {
        if (!win.isDestroyed() && isMain()) win.setTitle(label(win.getTitle()));
    });
    win.webContents.on('dom-ready', function() {
        if (win.isDestroyed() || !isMain()) return;
        win.webContents.executeJavaScript(`(() => {
            const id = 'stkp-community-patch-label';
            function update() {
                if (document.getElementById(id)) return;
                const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
                let node;
                while ((node = walker.nextNode())) {
                    if (!node.nodeValue.includes('Sim use only')) continue;
                    let host = node.parentElement;
                    if (!host || /^(SCRIPT|STYLE)$/.test(host.tagName)) continue;
                    for (let i = 0; i < 3 && host; i++, host = host.parentElement) {
                        if (!host.textContent.includes('1.3.6') || host.textContent.trim().length > 100) continue;
                        const badge = document.createElement('span');
                        badge.id = id;
                        badge.textContent = ' | Electron Patch v1.0.1';
                        badge.style.cssText = 'color:#55c990;white-space:nowrap;';
                        host.appendChild(badge);
                        return;
                    }
                }
            }
            update();
            new MutationObserver(update).observe(document.body, {childList:true,subtree:true,characterData:true});
        })()`).catch(error => console.warn('Patch label:', error.message));
    });
});
'@
    $js = $titlePatch + "`n" + $js
    [IO.File]::WriteAllText($main,$js,(New-Object Text.UTF8Encoding($false)))
    Step 'Rebuilding ASAR without full extraction'
    Run node.exe @($helper,'rewrite',"$root\resources\app.asar",$work,$app)
    $sqlite = "$app\node_modules\better-sqlite3"
    if (Test-Path "$root\resources\static") { Copy-Item "$root\resources\static" "$stage\resources" -Recurse }
    Step 'Restoring original executable icons'
    Copy-OriginalIcons "$root\SimToolkitPro.exe" "$stage\electron.exe"
    Step 'Testing SQLite compatibility' 
    $testFile = "$work\sqlite-test.js"
    @'
const D = require(process.argv[2]);
const d = new D(':memory:');
if (d.prepare('SELECT 1 AS n').get().n !== 1 || process.versions.modules !== '148') process.exit(1);
d.close();
console.log('SQLite ABI 148: OK');
'@ | Set-Content $testFile -Encoding ASCII
    $previousRunAsNode = $env:ELECTRON_RUN_AS_NODE
    $env:ELECTRON_RUN_AS_NODE = '1'
    $p = $null
    try {
        $p = Start-Process -FilePath "$stage\electron.exe" -ArgumentList "`"$testFile`" `"$sqlite`"" -WorkingDirectory $work -NoNewWindow -Wait -PassThru
        if ($p.ExitCode -ne 0) { throw "SQLite test failed ($($p.ExitCode))" }
    } finally {
        if ($null -ne $p) { $p.Dispose() }
        $env:ELECTRON_RUN_AS_NODE = $previousRunAsNode
    }
    Assert-StageClosed
    Rename-Item "$stage\electron.exe" 'SimToolkitPro.exe'
    Step 'Checking processes and backing up original installation'
    Assert-Closed
    Assert-StageClosed
    Move-DirectoryWithRetry $root $backup
    Step 'Installing patched application'
    try { Move-DirectoryWithRetry $stage $root } catch {
        $installFailure = $_
        Write-Warning 'Installation failed. Restoring original installation.'
        try { Move-DirectoryWithRetry $backup $root } catch {
            throw "Installation and rollback failed. Do not delete $backup or $stage. Error: $_"
        }
        Write-Host 'Original installation restored successfully.'
        $originalRestoredAfterFailure = $true
        throw $installFailure
    }
    $completed = $true
    Write-Host 'Patch installed. Original installation retained at:' $backup
} catch {
    if ((Test-Path $stage) -and (Test-Path "$root\resources\app.asar") -and !(Test-Path $backup)) {
        try { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction Stop }
        catch { Write-Warning "Staging cleanup failed: $_" }
    }
    if ($originalRestoredAfterFailure) {
        Write-Host ''
        Write-Host 'Patch installation could not be completed.' -ForegroundColor Yellow
        Write-Host ("Reason: {0}" -f $_.Exception.Message)
        Write-Host ("Diagnostic error ID: {0}" -f $_.FullyQualifiedErrorId)
        Write-Host 'Your original SimToolkitPro installation has been restored.' -ForegroundColor Green
        Write-Host 'Close any applications or windows accessing the installation or staging folders, then retry.' -ForegroundColor Yellow
        exit 1
    }
    throw
} finally {
    Pop-Location
    $env:Path = $oldPath
    if ($completed) { Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue }
    else { Write-Host "Diagnostic files retained: $work" }
}

} finally {
    Stop-Transcript | Out-Null
    Write-Host "Log: $log"
}
