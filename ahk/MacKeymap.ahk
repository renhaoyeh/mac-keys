#Requires AutoHotkey v2.0
#NoTrayIcon
#SingleInstance Off
;@Ahk2Exe-AddResource paused.ico, 160
#Include Engine.ahk
#Include Settings.ahk

AppDir := A_IsCompiled ? A_ScriptDir : RegExReplace(A_LineFile, '\\[^\\]+$')
DataDir := A_AppData '\MacKeymap-AHK'
RunnerMode := A_IsCompiled && Normalize(A_ScriptFullPath) = Normalize(A_Startup '\MacKeys.exe')
RunnerExePath := A_ScriptFullPath
SettingsMode := false
argIndex := 1
while argIndex <= A_Args.Length {
    if A_Args[argIndex] = '--settings'
        SettingsMode := true
    else if A_Args[argIndex] = '--data-dir' && argIndex < A_Args.Length {
        DataDir := A_Args[argIndex + 1]
        argIndex += 1
    }
    argIndex += 1
}
if SettingsMode
    RunnerMode := false
NormalLaunchMode := !RunnerMode && !SettingsMode
DirCreate DataDir
ControllerPropertyKey := 'MacKeysController:' Normalize(DataDir)
SettingsPropertyKey := 'MacKeysSettings:' Normalize(DataDir)
ConfigPath := DataDir '\config.json'
SnapshotPath := DataDir '\active.json'
PidPath := DataDir '\worker.pid'
WorkerExe := A_IsCompiled ? DataDir '\worker-' FileGetTime(A_ScriptFullPath, 'M') '.exe' : A_AhkPath
Config := DefaultConfig()
try {
    if FileExist(ConfigPath)
        Config := JSON.parse(FileRead(ConfigPath, 'UTF-8'), true)
    else if FileExist(A_AppData '\MacKeymap\config\config.json') {
        Config := JSON.parse(FileRead(A_AppData '\MacKeymap\config\config.json', 'UTF-8'), true)
        ; Import is a copy; trying this version never overwrites the original config.
        Config['paused'] := JSON.true
    }
    ValidateConfig(Config)
} catch as e {
    MsgBox '無法讀取設定，原檔未修改。`n`n' e.Message, 'MacKeys', 'Iconx'
    ExitApp 1
}
if !RunnerMode
    Config['paused'] := KnownWorker() ? JSON.false : JSON.true
SavedJson := JSON.stringify(Config)
if RunnerMode {
    try {
        ApplyConfig('launch')
    }
    catch as e {
        MsgBox e.Message, '無法啟用改鍵', 'Iconx'
        ExitApp 1
    }
    if ControllerWindow() != A_ScriptHwnd
        ExitApp
} else {
    A_IconHidden := true
    if hwnd := ExistingSettingsWindow() {
        DetectHiddenWindows true
        PostMessage 0x8002, NormalLaunchMode ? 1 : 0, 0, , 'ahk_id ' hwnd
        ExitApp
    }
    DllCall('SetPropW', 'Ptr', A_ScriptHwnd, 'WStr', SettingsPropertyKey, 'Ptr', 1, 'Int')
    OnExit(ClearSettingsProperty)
    OnMessage(0x8002, HandleSettingsHandoff)
    if NormalLaunchMode {
        try ApplyConfig('ensure', true)
        catch as e
            TrayTip e.Message, '無法啟用改鍵'
    }
    ShowSettings()
}

KnownWorker() {
    global PidPath
    if !FileExist(PidPath)
        return 0
    pid := Trim(FileRead(PidPath))
    if !RegExMatch(pid, '^\d+$') || !ProcessExist(pid)
        return 0
    ; Verify executable AND command line before stopping a saved PID.
    for process in ComObjGet('winmgmts:').ExecQuery('SELECT ExecutablePath, CommandLine FROM Win32_Process WHERE ProcessId=' pid) {
        if !InStr(process.CommandLine, '"' SnapshotPath '"')
            continue
        path := Normalize(process.ExecutablePath)
        if A_IsCompiled {
            SplitPath path, &name, &directory
            if directory = Normalize(DataDir) && RegExMatch(name, '^worker-\d{14}\.exe$')
                return Integer(pid)
        } else if path = Normalize(A_AhkPath) && InStr(process.CommandLine, '"' AppDir '\Worker.ahk"') {
            return Integer(pid)
        }
    }
    return 0
}

StopWorker() {
    if pid := KnownWorker() {
        try ProcessClose pid
        catch as e {
            if ProcessExist(pid)
                throw Error('無法停止改鍵程序。' '`n' e.Message)
        }
        ProcessWaitClose pid, 3
        if ProcessExist(pid)
            throw Error('改鍵程序仍在執行，MacKeys 保持開啟。')
    }
}

OriginalIsRunning() {
    file := A_AppData '\MacKeymap\mapping.pid'
    if !FileExist(file)
        return false
    pid := Trim(FileRead(file))
    if !RegExMatch(pid, '^\d+$') || !ProcessExist(pid)
        return false
    for process in ComObjGet('winmgmts:').ExecQuery('SELECT CommandLine FROM Win32_Process WHERE ProcessId=' pid)
        if InStr(process.CommandLine, A_AppData '\MacKeymap\mapping.ahk')
            return true
    return false
}

ApplyConfig(action := 'save', reloadSaved := false) {
    global Config, SavedJson, ConfigPath
    previousCritical := A_IsCritical
    Critical true
    try {
        lock := AcquireApplyLock()
        if reloadSaved {
            if !RunnerMode
                draft := Config
            if FileExist(ConfigPath) {
                Config := JSON.parse(FileRead(ConfigPath, 'UTF-8'), true)
                ValidateConfig(Config)
                SavedJson := JSON.stringify(Config)
            } else
                Config := JSON.parse(SavedJson, true)
        }
        if action = 'ensure' && !ControllerWindow()
            SetupControllerTray()
        if action = 'ensure' && KnownWorker()
            return
        if action = 'ensure'
            action := 'start'
        if action = 'toggle'
            action := KnownWorker() ? 'stop' : 'start'
        if (action = 'launch' || action = 'start') && !ControllerWindow()
            SetupControllerTray()
        ApplyConfigLocked(action)
        if IsSet(draft)
            draft['paused'] := Config['paused']
    } finally {
        if IsSet(draft)
            Config := draft
        if IsSet(lock)
            lock.Close()
        Critical previousCritical
    }
}

HandleSettingsHandoff(wParam, lParam, msg, hwnd) {
    if wParam {
        try ApplyConfig('ensure', true)
        catch as e
            TrayTip e.Message, '無法啟用改鍵'
    }
    ShowSettings()
}

SetupControllerTray() {
    global ControllerMenuLabel, ControllerPropertyKey
    if hwnd := ControllerWindow() {
        if hwnd != A_ScriptHwnd
            return false
    } else if !DllCall('SetPropW', 'Ptr', A_ScriptHwnd, 'WStr', ControllerPropertyKey, 'Ptr', 1, 'Int')
        throw Error('無法註冊系統匣控制器。')
    if !IsSet(ControllerMenuLabel)
        OnExit(ClearControllerProperty)
    A_TrayMenu.Delete()
    ControllerMenuLabel := ''
    SyncControllerTray()
    A_TrayMenu.Add('開啟設定', OpenSettings)
    if A_IsCompiled
        A_TrayMenu.Add('登入時啟動', ToggleStartupRunner)
    SyncStartupMenu()
    A_TrayMenu.Add('結束 MacKeys', ExitRunner)
    A_IconHidden := false
    SetTimer SyncControllerTrayTimer, 500
    Persistent
    return true
}

ExistingSettingsWindow() {
    global SettingsPropertyKey
    wasDetecting := A_DetectHiddenWindows
    DetectHiddenWindows true
    try {
        for hwnd in WinGetList('ahk_class AutoHotkey')
            if hwnd != A_ScriptHwnd && DllCall('GetPropW', 'Ptr', hwnd, 'WStr', SettingsPropertyKey, 'Ptr')
                return hwnd
    } finally DetectHiddenWindows wasDetecting
    return 0
}

SyncControllerTray(*) {
    global ControllerMenuLabel, AppDir, RunnerExePath
    static lastActive := -1
    active := KnownWorker() > 0
    if lastActive != active {
        if active
            TraySetIcon('*')
        else if A_IsCompiled
            TraySetIcon(RunnerExePath, -160)
        else
            TraySetIcon(AppDir '\paused.ico')
        lastActive := active
    }
    label := active ? '停用改鍵' : '啟用改鍵'
    if !IsSet(ControllerMenuLabel) || ControllerMenuLabel = ''
        A_TrayMenu.Add(label, RunnerToggle)
    else if ControllerMenuLabel != label
        A_TrayMenu.Rename(ControllerMenuLabel, label)
    ControllerMenuLabel := label
}

SyncControllerTrayTimer(*) {
    SyncControllerTray()
    SyncStartupMenu()
}

SyncStartupMenu() {
    if !A_IsCompiled
        return
    if StartupCopyInstalled()
        A_TrayMenu.Check('登入時啟動')
    else
        A_TrayMenu.Uncheck('登入時啟動')
}

StartupCopyInstalled(targetDir := A_Startup) {
    path := targetDir '\MacKeys.exe'
    attrs := FileExist(path)
    return !!attrs && !InStr(attrs, 'D')
}

OpenSettings(*) {
    global RunnerMode, DataDir, RunnerExePath
    if !RunnerMode {
        ShowSettings()
        return
    }
    command := '"' RunnerExePath '" --settings --data-dir "' DataDir '"'
    try Run command, RegExReplace(RunnerExePath, '\\[^\\]+$')
    catch as e
        TrayTip e.Message, '無法開啟設定'
}

ControllerWindow() {
    global ControllerPropertyKey
    wasDetecting := A_DetectHiddenWindows
    DetectHiddenWindows true
    try {
        for hwnd in WinGetList('ahk_class AutoHotkey')
            if DllCall('GetPropW', 'Ptr', hwnd, 'WStr', ControllerPropertyKey, 'Ptr')
                return hwnd
    } finally DetectHiddenWindows wasDetecting
    return 0
}

ClearControllerProperty(*) {
    global ControllerPropertyKey
    DllCall('RemovePropW', 'Ptr', A_ScriptHwnd, 'WStr', ControllerPropertyKey, 'Ptr')
}

ClearSettingsProperty(*) {
    global SettingsPropertyKey
    DllCall('RemovePropW', 'Ptr', A_ScriptHwnd, 'WStr', SettingsPropertyKey, 'Ptr')
}

RunnerToggle(*) {
    try {
        ; The controller derives the direction from the current worker under the apply lock.
        ApplyConfig('toggle', true)
    } catch as e
        TrayTip e.Message, '無法切換改鍵狀態'
    SyncControllerTray()
}

ExitRunner(*) {
    try StopRunnerMapping()
    catch as e {
        TrayTip e.Message, '無法結束 MacKeys'
        return
    }
    ExitApp()
}

StopRunnerMapping() => ApplyConfig('stop', true)

AcquireApplyLock() {
    global DataDir
    lockPath := DataDir '\apply.lock'
    started := A_TickCount
    loop {
        try return FileOpen(lockPath, 'a-rwd')
        catch as e {
            if !(e is OSError) || e.Number != 32 || A_TickCount - started >= 10000
                throw e
            Sleep 25
        }
    }
}

ApplyConfigLocked(action) {
    global Config, SavedJson
    workerPid := KnownWorker()
    Config['paused'] := action = 'stop' || (action = 'save' && !workerPid) ? JSON.true : JSON.false
    ValidateConfig(Config)
    BuildContexts(Config['profiles'][Config['active'] + 1])
    if !Flag(Config['paused']) && OriginalIsRunning()
        throw Error('舊版仍在執行改鍵，請先停用舊版，避免按鍵衝突。')
    if Flag(Config['paused']) {
        previous := FileExist(ConfigPath) ? FileRead(ConfigPath, 'UTF-8') : ''
        WriteAtomic(ConfigPath, JSON.stringify(Config, 8))
        try StopWorker()
        catch as e {
            if previous != ''
                WriteAtomic(ConfigPath, previous)
            throw e
        }
    } else {
        if A_IsCompiled && !FileExist(WorkerExe)
            FileInstall 'build\Worker.exe', WorkerExe
        previous := FileExist(SnapshotPath) ? FileRead(SnapshotPath, 'UTF-8') : ''
        WriteAtomic(SnapshotPath, JSON.stringify(Config, 8))
        ready := DataDir '\ready-' A_TickCount
        pid := 0
        try {
            command := '"' WorkerExe '" ' (A_IsCompiled ? '' : '/ErrorStdOut "' AppDir '\Worker.ahk" ') '"' SnapshotPath '" "' ready '"'
            Run command, AppDir, , &pid
            start := A_TickCount
            while !FileExist(ready) {
                if FileExist(ready '.error')
                    throw Error(FileRead(ready '.error', 'UTF-8'))
                if !ProcessExist(pid) || A_TickCount - start > 5000
                    throw Error('改鍵程序未能啟動，舊映射繼續使用。')
                Sleep 25
            }
            WriteAtomic(ConfigPath, JSON.stringify(Config, 8))
            StopWorker()
            WriteAtomic(PidPath, pid)
            DetectHiddenWindows true
            PostMessage 0x8001, ControllerWindow() ? 1 : 0, 0, , 'ahk_pid ' pid
        } catch as e {
            if pid && ProcessExist(pid)
                ProcessClose pid
            if previous != ''
                WriteAtomic(SnapshotPath, previous)
            throw e
        } finally {
            for file in [ready, ready '.error']
                if FileExist(file)
                    FileDelete file
        }
        if A_IsCompiled
            PruneWorkerBinaries(WorkerExe)
    }
    SavedJson := JSON.stringify(Config)
    UpdateMappingStatus()
}

PruneWorkerBinaries(activePath) {
    global DataDir
    try {
        dataDir := Normalize(DataDir)
        ; Avoid traversing a redirected data directory; generated workers belong beside the config.
        if GetFileAttributes(DataDir) & 0x400
            return
        activePath := Normalize(activePath)
        Loop Files DataDir '\worker-*.exe', 'F' {
            path := A_LoopFileFullPath
            SplitPath path, &name, &directory
            if Normalize(directory) != dataDir || !RegExMatch(name, '^worker-\d{14}\.exe$') || Normalize(path) = activePath
                continue
            ; FILE_ATTRIBUTE_REPARSE_POINT; do not follow or remove links/reparse points.
            if GetFileAttributes(path) & 0x400
                continue
            try FileDelete path
            catch as e {
                ; Cleanup is best-effort: locked or otherwise unavailable old workers are retained.
            }
        }
    } catch as e {
        ; Cleanup must never turn a successful worker start into a failed mapping.
    }
}

GetFileAttributes(path) {
    return DllCall('GetFileAttributesW', 'WStr', path, 'UInt')
}

UpdateMappingStatus() {
    active := KnownWorker() > 0
    if IsSet(StatusText)
        StatusText.Text := active ? '改鍵已啟用' : '已暫停改鍵'
}

ToggleStartupRunner(*) {
    global RunnerExePath, DataDir, RunnerMode
    try {
        if StartupCopyInstalled() {
            runningFromStartup := RunnerMode && Normalize(RunnerExePath) = Normalize(A_Startup '\MacKeys.exe')
            detachedPath := DataDir '\MacKeys-startup-disabled.exe'
            if runningFromStartup && FileExist(detachedPath) {
                try FileDelete detachedPath
                catch as e
                    throw Error('無法準備登入時啟動項目移除。' '`n' e.Message)
            }
            RemoveStartupCopy(A_Startup, runningFromStartup ? detachedPath : '')
            if runningFromStartup
                RunnerExePath := detachedPath
        }
        else
            InstallStartupCopy(RunnerExePath, A_Startup)
    }
    catch as e {
        TrayTip e.Message, '無法變更登入時啟動'
        SyncStartupMenu()
        return
    }
    SyncStartupMenu()
}

; Only the exact MacKeys.exe entry is managed. A running Startup image is moved
; to this app's data directory so this controller can keep serving Settings.
RemoveStartupCopy(targetDir, detachedPath := '') {
    target := targetDir '\MacKeys.exe'
    if !StartupCopyInstalled(targetDir)
        return false
    if detachedPath != '' {
        if !DirExist(RegExReplace(detachedPath, '\\[^\\]+$'))
            DirCreate RegExReplace(detachedPath, '\\[^\\]+$')
        try FileMove target, detachedPath, true
        catch as e
            throw Error('無法移除登入時啟動項目。' '`n' e.Message)
    } else {
        try FileDelete target
        catch as e
            throw Error('無法移除登入時啟動項目。' '`n' e.Message)
    }
    return true
}

; targetDir is injectable so verification never writes to the real Startup folder.
InstallStartupCopy(source, targetDir) {
    if !DirExist(targetDir)
        DirCreate targetDir
    target := targetDir '\MacKeys.exe'
    if Normalize(source) = Normalize(target)
        return target
    if FileExist(target) {
        if FilesIdentical(source, target)
            return target
    }
    staging := targetDir '\.MacKeys-' DllCall('GetCurrentProcessId', 'UInt') '-' A_TickCount '.tmp'
    try {
        FileCopy source, staging, true
        FileMove staging, target, true
    } catch as e {
        if FileExist(staging) {
            try FileDelete staging
            catch as cleanupError {
                ; Keep the actionable update error below even if staging cleanup fails.
            }
        }
        throw Error('無法更新 ' target '. 若 MacKeys 正從此位置執行，請先結束該程式後再重試。' '`n' e.Message)
    }
    return target
}

FilesIdentical(first, second) {
    if FileGetSize(first) != FileGetSize(second)
        return false
    a := FileRead(first, 'RAW'), b := FileRead(second, 'RAW')
    if !(a is Buffer) || !(b is Buffer)
        return false
    return DllCall('msvcrt\memcmp', 'Ptr', a, 'Ptr', b, 'UPtr', a.Size, 'CDecl Int') = 0
}
