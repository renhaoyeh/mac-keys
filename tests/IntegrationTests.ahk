#Requires AutoHotkey v2.0
if A_Args.Length != 3 || A_Args[1] != '--settings' || A_Args[2] != '--data-dir' || !InStr(A_Args[3], A_Temp '\mackeymap-test-')
    ExitApp 2
#Include %A_ScriptDir%\..\ahk
#Include MacKeymap.ahk

fixturePid := 0
startupTestDir := ''
OnExit(CleanupFixture)
try {
    startupTestDir := A_Args[3] '\startup-copy-test'
    DirCreate startupTestDir
    sourceFixture := A_Args[3] '\startup-source.exe'
    FileAppend 'fixture payload', sourceFixture
    copiedFixture := InstallStartupCopy(sourceFixture, startupTestDir)
    AssertUI(copiedFixture = startupTestDir '\MacKeys.exe' && FileRead(copiedFixture) = 'fixture payload', 'startup copy installs into an injected isolated folder')
    AssertUI(StartupCopyInstalled(startupTestDir), 'startup status detects an installed regular file')
    AssertUI(InstallStartupCopy(sourceFixture, startupTestDir) = copiedFixture, 'identical startup copy is a no-op')
    detachedFixture := A_Args[3] '\startup-detached.exe'
    AssertUI(RemoveStartupCopy(startupTestDir, detachedFixture) && !StartupCopyInstalled(startupTestDir) && FileRead(detachedFixture) = 'fixture payload', 'startup removal moves the exact entry to an isolated detached path')
    InstallStartupCopy(detachedFixture, startupTestDir)
    AssertUI(StartupCopyInstalled(startupTestDir), 'detached startup copy can be reinstalled')
    AssertUI(RemoveStartupCopy(startupTestDir) && !StartupCopyInstalled(startupTestDir) && FileExist(detachedFixture), 'removing a reinstalled copy preserves the tracked detached executable')
    InstallStartupCopy(detachedFixture, startupTestDir)
    FileDelete copiedFixture
    DirCreate startupTestDir '\MacKeys.exe'
    AssertUI(!StartupCopyInstalled(startupTestDir), 'startup status ignores a directory with the executable name')
    DirDelete startupTestDir '\MacKeys.exe'
    AssertUI(!StartupCopyInstalled(startupTestDir), 'startup status clears after the executable is removed')
    FileDelete sourceFixture
    AssertUI(RoleControls.Length = 6 && ProfileList.Value = 1 && IsSet(StatusText) && FeatureControls.Count = 3, 'settings controls, feature checkboxes, and mapping status loaded')
    Run('"' A_AhkPath '" /force "' A_ScriptDir '\PickerFixture.ahk"', , , &fixturePid)
    WinWait('MacKeys picker fixture', , 5)
    AssertUI(DllCall('IsWindow', 'Ptr', WinExist('MacKeys picker fixture'), 'Int'), 'picker fixture window started')
    runningApps := RunningWindowApps(), seenPaths := Map(), foundFixture := false
    for app in runningApps {
        ; Other MacKeys instances may be open in the user's desktop session.
        AssertUI(!seenPaths.Has(Normalize(app['path'])), 'picker deduplicates executable paths')
        seenPaths[Normalize(app['path'])] := true
        if app['title'] = 'MacKeys picker fixture' && Normalize(app['path']) = Normalize(A_AhkPath)
            foundFixture := true
    }
    AssertUI(foundFixture, 'picker discovers another process window title and full executable path')
    ExclusionDraft := 'C:\Tools\blocked.exe`r`nD:\Other\blocked.exe`r`nmanual.exe'
    RefreshExclusions()
    AssertUI(ExclusionList.GetCount() = 3 && ExclusionList.GetText(1, 1) = 'blocked.exe' && ExclusionList.GetText(2, 1) = 'blocked.exe' && ExclusionList.GetText(3, 1) = 'manual.exe', 'exclusion projection shows basenames and preserves duplicates')
    ShowExclusionDetail(ExclusionList, 2)
    AssertUI(ExclusionDetail.Value = 'D:\Other\blocked.exe', 'selection reveals exact stored path for duplicate basename')
    AssertUI(AppendExclusionPath(ExclusionDraft, 'c:/tools/BLOCKED.exe') = ExclusionDraft, 'picker append uses exclusion matching')
    ExclusionDraft := AppendExclusionPath(ExclusionDraft, 'C:\Tools\allowed.exe')
    AssertUI(InStr(ExclusionDraft, 'allowed.exe'), 'picker appends a new full path')
    Config['profiles'][1]['exclusions'] := ExclusionDraft
    CaptureProfile()
    Config['active'] := 1
    LoadProfile()
    AssertUI(ExclusionDraft = Config['profiles'][2]['exclusions'], 'profile switch loads its exclusion draft')
    Config['active'] := 0
    LoadProfile()
    AssertUI(ExclusionDraft = 'C:\Tools\blocked.exe`r`nD:\Other\blocked.exe`r`nmanual.exe`r`nC:\Tools\allowed.exe', 'profile switch restores draft and exact stored values')
    ExclusionDraft := ''
    RefreshExclusions()
    CaptureProfile()
    SavedJson := JSON.stringify(Config)
    AssertUI(DllCall('IsWindowVisible', 'Ptr', SettingsWindow.Hwnd), 'settings remains visible until explicitly closed')
    Config['profiles'][1]['name'] := 'First-run draft'
    LaunchTestInstance('')
    AssertUI(KnownWorker() > 0 && Config['profiles'][1]['name'] = 'First-run draft' && ControllerWindow() = A_ScriptHwnd && !A_IconHidden, 'first normal launch enables mapping, keeps the settings draft, and exposes its manual tray controller')
    Config := DefaultConfig()
    ApplyConfig('stop')
    AssertUI(!KnownWorker(), 'first-run launch fixture stopped cleanly')
    Config := DefaultConfig(), Config['active'] := 1
    ApplyConfig()
    AssertUI(!KnownWorker() && Flag(JSON.parse(FileRead(ConfigPath), true)['paused']), 'save and apply leave a stopped mapping stopped')
    Config['paused'] := JSON.false
    r := NewRule('RAlt+F12', 'AHK 測試成功'), r['builtin_id'] := JSON.null, r['action'] := 'Text'
    Config['profiles'][2]['overrides'].Push(r)
    LoadProfile()
    CaptureProfile()
    ApplyConfig('start')
    AssertUI(KnownWorker() > 0, 'worker started and verified')
    AssertUI(!Flag(JSON.parse(FileRead(ConfigPath), true)['paused']), 'saved enabled config')
    savedName := Config['profiles'][2]['name']
    Config['profiles'][2]['name'] := 'Unapplied draft'
    RunnerToggle()
    AssertUI(!KnownWorker() && Config['profiles'][2]['name'] = 'Unapplied draft', 'manual tray pause preserves the open settings draft')
    AssertUI(JSON.parse(FileRead(ConfigPath), true)['profiles'][2]['name'] = savedName, 'manual tray pause does not save the draft')
    Config['profiles'][2]['name'] := savedName
    RunnerToggle()
    pid := KnownWorker()
    ApplyConfig()
    AssertUI(!ProcessExist(pid) && KnownWorker() > 0, 'old worker replaced')
    bad := NewRule('Hyper+C', 'LCtrl+C'), bad['builtin_id'] := JSON.null
    Config['profiles'][2]['overrides'].Push(bad)
    rejected := false, pid := KnownWorker(), before := FileRead(ConfigPath)
    try ApplyConfig()
    catch
        rejected := true
    AssertUI(rejected && KnownWorker() = pid && FileRead(ConfigPath) = before, 'failed apply preserves worker and config')
    Config['profiles'][2]['overrides'].Pop()
    ; Exercise the startup controller in this isolated process and adopt the active worker.
    AssertUI(DllCall('SetPropW', 'Ptr', A_ScriptHwnd, 'WStr', ControllerPropertyKey, 'Ptr', 1, 'Int'), 'test registers isolated controller window property')
    SetupControllerTray()
    priorWorker := KnownWorker()
    ApplyConfig('launch')
    AssertUI(ControllerWindow() = A_ScriptHwnd && KnownWorker() > 0 && KnownWorker() != priorWorker && !ProcessExist(priorWorker), 'controller startup finds its hidden window and replaces an existing worker')
    workerBeforeSettings := KnownWorker()
    OpenSettings()
    OpenSettings()
    AssertUI(KnownWorker() = workerBeforeSettings && DllCall('IsWindowVisible', 'Ptr', SettingsWindow.Hwnd, 'Int'), 'direct tray settings open reuses the existing window without toggling mapping')
    menuItems := NativeTrayMenuItems()
    AssertUI(!A_IconHidden && menuItems.Length = 3 && menuItems[1] = '停用改鍵' && menuItems[2] = '開啟設定' && menuItems[3] = '結束 MacKeys', 'native controller tray has exactly the active toggle and exit items')
    UpdateMappingStatus()
    wasRunnerMode := RunnerMode
    RunnerMode := true
    RunnerToggle()
    AssertUI(!KnownWorker() && Flag(JSON.parse(FileRead(ConfigPath), true)['paused']), 'pause persisted and worker stopped')
    AssertUI(A_IconFile = AppDir '\paused.ico', 'paused controller shows the muted tray icon')
    UpdateMappingStatus()
    menuItems := NativeTrayMenuItems()
    AssertUI(StatusText.Text = '已暫停改鍵' && menuItems.Length = 3 && menuItems[1] = '啟用改鍵' && menuItems[2] = '開啟設定' && menuItems[3] = '結束 MacKeys', 'settings and native controller menu offer resume while paused')
    ; A normal launch enables saved mappings even when this settings window is already open.
    RunnerMode := false
    Config['profiles'][2]['name'] := 'Unsaved draft'
    normalPid := LaunchTestInstance('')
    AssertUI(KnownWorker() > 0 && Config['profiles'][2]['name'] = 'Unsaved draft', 'normal launch enables saved mappings and preserves the existing unsaved settings draft')
    activePid := KnownWorker()
    LaunchTestInstance('')
    AssertUI(KnownWorker() = activePid, 'repeated normal launch preserves the verified active worker')
    RunnerToggle()
    AssertUI(!KnownWorker() && Flag(JSON.parse(FileRead(ConfigPath), true)['paused']), 'mapping paused again for settings-only launch check')
    LaunchTestInstance('--settings')
    AssertUI(!KnownWorker() && Flag(JSON.parse(FileRead(ConfigPath), true)['paused']), 'explicit settings launch does not enable paused mapping')
    Config['profiles'][2]['name'] := savedName
    RunnerMode := true
    ; Simulate settings saving newer mappings while the startup controller remains alive.
    latest := JSON.parse(FileRead(ConfigPath, 'UTF-8'), true)
    changedRule := NewRule('RAlt+F11', 'latest startup config'), changedRule['builtin_id'] := JSON.null, changedRule['action'] := 'Text'
    latest['profiles'][2]['overrides'].Push(changedRule)
    FileDelete ConfigPath
    FileAppend JSON.stringify(latest, 8), ConfigPath, 'UTF-8'
    RunnerToggle()
    AssertUI(KnownWorker() > 0 && !Flag(JSON.parse(FileRead(ConfigPath), true)['paused']), 'tray resume persisted and worker started')
    AssertUI(A_IconFile = '', 'resumed controller restores the default tray icon')
    resumed := JSON.parse(FileRead(ConfigPath, 'UTF-8'), true)
    AssertUI(resumed['profiles'][2]['overrides'][resumed['profiles'][2]['overrides'].Length]['value'] = 'latest startup config', 'controller resume reloads latest saved mappings')
    UpdateMappingStatus()
    menuItems := NativeTrayMenuItems()
    AssertUI(StatusText.Text = '改鍵已啟用' && menuItems.Length = 3 && menuItems[1] = '停用改鍵' && menuItems[2] = '開啟設定' && menuItems[3] = '結束 MacKeys', 'settings and native menu reflect resumed mapping')
    RunnerMode := wasRunnerMode
    ApplyConfig()
    Sleep 600
    menuItems := NativeTrayMenuItems()
    AssertUI(KnownWorker() > 0 && menuItems[1] = '停用改鍵', 'settings Save and Apply keeps controller state synchronized')
    StopRunnerMapping()
    SyncControllerTray()
    menuItems := NativeTrayMenuItems()
    AssertUI(!KnownWorker() && menuItems.Length = 3 && menuItems[1] = '啟用改鍵' && menuItems[2] = '開啟設定' && menuItems[3] = '結束 MacKeys', 'Exit action stop step leaves tray available to resume')
    HideSettings()
    AssertUI(!DllCall('IsWindowVisible', 'Ptr', SettingsWindow.Hwnd, 'Int'), 'confirmed settings close hides settings while retaining the manual tray owner')
    Run('"' A_AhkPath '" /ErrorStdOut "' AppDir '\MacKeymap.ahk" --settings --data-dir "' DataDir '"', AppDir, , &reopenPid)
    Sleep 500
    AssertUI(DllCall('IsWindowVisible', 'Ptr', SettingsWindow.Hwnd, 'Int'), 'second same-data-dir launch hands off and reopens the hidden settings window')
    Run('"' A_AhkPath '" /ErrorStdOut "' AppDir '\MacKeymap.ahk" --settings --data-dir "' DataDir '"', AppDir, , &reopenPid)
    Sleep 500
    AssertUI(DllCall('IsWindow', 'Ptr', SettingsWindow.Hwnd, 'Int') && DllCall('IsWindowVisible', 'Ptr', SettingsWindow.Hwnd, 'Int'), 'repeated settings-mode launch reuses the existing window')
    StatusText.Text := '測試完成'
    FileAppend 'PASS: GUI load, settings handoff, native tray menu, save/apply, worker replacement, tray pause/resume`n', DataDir '\integration.result'
    ExitApp 0
} catch as e {
    FileAppend 'FAIL: ' e.Message '`n' e.Stack '`n', DataDir '\integration.result'
    ExitApp 1
}
CleanupFixture(*) {
    global fixturePid
    try {
        if pid := KnownWorker()
            ProcessClose(pid)
    }
    if fixturePid && ProcessExist(fixturePid)
        ProcessClose(fixturePid)
}
AssertUI(condition, message) {
    if !condition
        throw Error(message)
}
LaunchTestInstance(mode) {
    global AppDir, DataDir, A_AhkPath
    command := '"' A_AhkPath '" /ErrorStdOut "' AppDir '\MacKeymap.ahk"'
    if mode != ''
        command .= ' ' mode
    command .= ' --data-dir "' DataDir '"'
    Run command, AppDir, , &pid
    ProcessWaitClose pid, 8
    if ProcessExist(pid)
        throw Error('test launch process did not exit after handing off settings')
    return pid
}
NativeTrayMenuItems() {
    menu := A_TrayMenu.Handle
    count := DllCall('GetMenuItemCount', 'Ptr', menu, 'Int')
    labels := []
    loop count {
        menuBuffer := Buffer(512, 0)
        DllCall('GetMenuStringW', 'Ptr', menu, 'UInt', A_Index - 1, 'Ptr', menuBuffer, 'Int', 256, 'UInt', 0x400, 'Int')
        labels.Push(StrGet(menuBuffer, 'UTF-16'))
    }
    return labels
}
