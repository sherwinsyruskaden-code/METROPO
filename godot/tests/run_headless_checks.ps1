<#
 Headless validation for the METROPO Godot project (no window, no GPU rendering).
 Usage:  powershell -File godot/tests/run_headless_checks.ps1 [-Godot <path-to-godot-console-exe>] [-Jobs 4]
 Godot is located via -Godot, then $env:METROPO_GODOT, then the default install path below.
 Steps after the import are independent and run side by side, at most -Jobs at a time.
 Exit code 0 = every step passed. This does NOT prove the scene renders correctly;
 use tests/perf_city.gd (graphical) for that.
#>
param([string]$Godot = $(if ($env:METROPO_GODOT) { $env:METROPO_GODOT } else { "$env:USERPROFILE\Tools\Godot\4.8\Godot_v4.8-stable_win64_console.exe" }),
      [int]$Jobs = 4,
      [int]$TimeoutS = 240)

$ErrorActionPreference = "Continue"
$project = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
if (-not (Test-Path $Godot)) { Write-Host "Godot not found at $Godot"; exit 2 }
$logs = Join-Path ([IO.Path]::GetTempPath()) ("metropo_checks_" + $PID)
New-Item -ItemType Directory -Force $logs | Out-Null
$script:failed = 0
$script:count = 0

function Start-Step($name, [string]$arguments) {
    $script:count++
    $out = Join-Path $logs "$($script:count).out"
    $p = Start-Process -FilePath $Godot -ArgumentList "--headless --path `"$project`" $arguments" -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError "$out.err"
    $null = $p.Handle   # keeps ExitCode readable after the process ends
    return [pscustomobject]@{ Name = $name; Process = $p; Out = $out; Started = (Get-Date) }
}

function Complete-Step($s) {
    if (-not $s.Process.WaitForExit([math]::Max(1, $TimeoutS - ((Get-Date) - $s.Started).TotalSeconds) * 1000)) {   # a hung step must not stall the suite
        & taskkill /T /F /PID $s.Process.Id | Out-Null
        $script:failed++
        Write-Host "`n--- $($s.Name)`nFAILED (no exit after $TimeoutS s)"
        return
    }
    $text = (Get-Content $s.Out, "$($s.Out).err" -ErrorAction SilentlyContinue | Out-String)
    $bad = [regex]::Matches($text, "(?m)^.*(SCRIPT ERROR|ERROR:|Parse Error).*$")
    if ($s.Process.ExitCode -ne 0 -or $bad.Count -gt 0) {
        $script:failed++
        Write-Host "`n--- $($s.Name)`nFAILED (exit $($s.Process.ExitCode))"; Write-Host $text
    } elseif ($s.Name -like "parse*") {
        Write-Host "ok  $($s.Name)"
    } else {
        $summary = [regex]::Match($text, "(?m)^== \d+ checks.*$").Value
        Write-Host "ok  $($s.Name)  $summary"
    }
}

function Invoke-Steps($steps) {
    $running = @()
    foreach ($s in $steps) {
        while ($running.Count -ge $Jobs) {
            $done = @($running | Where-Object { $_.Process.HasExited -or ((Get-Date) - $_.Started).TotalSeconds -gt $TimeoutS })
            foreach ($d in $done) { Complete-Step $d }
            $running = @($running | Where-Object { $done -notcontains $_ })
            if ($done.Count -eq 0) { Start-Sleep -Milliseconds 50 }
        }
        $running += Start-Step $s.Name $s.Args
    }
    foreach ($r in $running) { Complete-Step $r }
}

function New-Step($name, $arguments) { [pscustomobject]@{ Name = $name; Args = $arguments } }
$test = { param($file, $label, $extra) New-Step "$file $extra ($label)" "--script res://tests/$file $(if ($extra) { "-- $extra" })" }
Invoke-Steps @(New-Step "import project (rebuild class cache, load all resources)" "--import")
$steps = @()
$steps += & $test "test_controllers.gd" "Phase 4: controllers, scenarios, reproducibility"
foreach ($part in "legacy", "heavy", "medium", "spillback", "networks") {
    $steps += & $test "test_city.gd" "Phase 14: connected city networks" "--part=$part"
}
foreach ($part in "views", "session", "runner", "camera", "shell", "launch") {
    $steps += & $test "test_app.gd" "Phases 12-14: session, views, camera, HUD" "--part=$part"
}
$steps += & $test "test_sim_core.gd" "Phase 3: traffic simulation engine"
$steps += & $test "test_corridor.gd" "Phase 8: linked intersections"
$steps += & $test "test_visual_modes.gd" "C-key controller cycling, automated"
$steps += & $test "test_policy.gd" "Phase 7: policy inference parity"
$steps += & $test "test_network_model.gd" "Phase 2: model, loader, validator, conflicts"
$steps += & $test "test_network_scene.gd" "Phase 2: scene consumes network"
$steps += & $test "validate_project.gd" "structure + camera checks"
$steps += New-Step "run the app headless for 120 frames" "--quit-after 120 -- --network=grid2x2 --controller=actuated"
$steps += New-Step "run the Phase 1-10 scene headless for 120 frames" "--quit-after 120 res://scenes/main/main.tscn"
Get-ChildItem -Path (Join-Path $project "scripts"), (Join-Path $project "tests"), (Join-Path $project "tools") -Filter *.gd -Recurse | ForEach-Object {
    $res = "res://" + $_.FullName.Substring($project.Length + 1).Replace("\", "/")
    $steps += New-Step "parse $res" "--check-only --script $res"
}
Invoke-Steps $steps
Remove-Item -Recurse -Force $logs

Write-Host "`n== headless checks: $($script:failed) failed step(s) of $($script:count) =="
exit ([int]($script:failed -gt 0))
