#Requires AutoHotkey v2.0
if A_Args.Length != 2 || A_Args[1] != '--data-dir' || !InStr(A_Args[2], A_Temp '\mackeymap-test-')
    ExitApp 2
#Include %A_ScriptDir%\..\ahk
#Include MacKeymap.ahk

fixturePid := 0
startupTestDir := ''
OnExit(CleanupFixture)
try {
    startupTestDir := A_Args[2] '\startup-copy-test'
    DirCreate startupTestDir
    sourceFixture := A_Args[2] '\startup-source.exe'
    FileAppend 'fixture payload', sourceFixture
    copiedFixture := InstallStartupCopy(sourceFixture, startupTestDir)
    AssertUI(copiedFixture = startupTestDir '\MacKeys.exe' && FileRead(copiedFixture) = 'fixture payload', 'startup copy installs into an injected isolated folder')
    AssertUI(InstallStartupCopy(sourceFixture, startupTestDir) = copiedFixture, 'identical startup copy is a no-op')
    FileDelete sourceFixture
    AssertUI(RoleControls.Length = 6 && ProfileList.Value = 1, 'settings controls loaded')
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
    menuItems := NativeTrayMenuItems()
    AssertUI(!A_IconHidden && menuItems.Length = 2 && menuItems[1] = '停用改鍵' && menuItems[2] = '結束 MacKeys', 'native controller tray has exactly the active toggle and exit items')
    UpdateMappingStatus()
    wasRunnerMode := RunnerMode
    RunnerMode := true
    RunnerToggle()
    AssertUI(!KnownWorker() && Flag(JSON.parse(FileRead(ConfigPath), true)['paused']), 'pause persisted and worker stopped')
    UpdateMappingStatus()
    menuItems := NativeTrayMenuItems()
    AssertUI(MappingButton.Text = '啟用改鍵' && menuItems.Length = 2 && menuItems[1] = '啟用改鍵' && menuItems[2] = '結束 MacKeys', 'settings and native controller menu offer resume while paused')
    ; Simulate settings saving newer mappings while the startup controller remains alive.
    latest := JSON.parse(FileRead(ConfigPath, 'UTF-8'), true)
    changedRule := NewRule('RAlt+F11', 'latest startup config'), changedRule['builtin_id'] := JSON.null, changedRule['action'] := 'Text'
    latest['profiles'][2]['overrides'].Push(changedRule)
    FileDelete ConfigPath
    FileAppend JSON.stringify(latest, 8), ConfigPath, 'UTF-8'
    RunnerToggle()
    AssertUI(KnownWorker() > 0 && !Flag(JSON.parse(FileRead(ConfigPath), true)['paused']), 'tray resume persisted and worker started')
    resumed := JSON.parse(FileRead(ConfigPath, 'UTF-8'), true)
    AssertUI(resumed['profiles'][2]['overrides'][resumed['profiles'][2]['overrides'].Length]['value'] = 'latest startup config', 'controller resume reloads latest saved mappings')
    UpdateMappingStatus()
    menuItems := NativeTrayMenuItems()
    AssertUI(MappingButton.Text = '停用改鍵' && menuItems.Length = 2 && menuItems[1] = '停用改鍵' && menuItems[2] = '結束 MacKeys', 'settings and native menu reflect resumed mapping')
    RunnerMode := wasRunnerMode
    ApplyConfig()
    Sleep 600
    menuItems := NativeTrayMenuItems()
    AssertUI(KnownWorker() > 0 && menuItems[1] = '停用改鍵', 'settings Save and Apply keeps controller state synchronized')
    StopRunnerMapping()
    SyncControllerTray()
    menuItems := NativeTrayMenuItems()
    AssertUI(!KnownWorker() && menuItems.Length = 2 && menuItems[1] = '啟用改鍵' && menuItems[2] = '結束 MacKeys', 'Exit action stop step leaves tray available to resume')
    HideSettings()
    AssertUI(!DllCall('IsWindowVisible', 'Ptr', SettingsWindow.Hwnd, 'Int'), 'confirmed settings close hides settings while retaining the manual tray owner')
    Run('"' A_AhkPath '" /ErrorStdOut "' AppDir '\MacKeymap.ahk" --data-dir "' DataDir '"', AppDir, , &reopenPid)
    Sleep 500
    AssertUI(DllCall('IsWindowVisible', 'Ptr', SettingsWindow.Hwnd, 'Int'), 'second same-data-dir launch hands off and reopens the hidden settings window')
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
