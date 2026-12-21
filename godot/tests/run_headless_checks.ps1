<#
 Headless validation for the METROPO Godot project (no window, no GPU rendering).
 Usage:  powershell -File godot/tests/run_headless_checks.ps1 [-Godot <path-to-godot-console-exe>]
 Godot is located via -Godot, then $env:METROPO_GODOT, then the default install path below.
 Exit code 0 = every step passed. This does NOT prove the scene renders correctly;
 use tests/perf_baseline.gd (graphical) for that.
#>
param([string]$Godot = $(if ($env:METROPO_GODOT) { $env:METROPO_GODOT } else { "C:\Users\HP\Tools\Godot\4.8\Godot_v4.8-stable_win64_console.exe" }))

$ErrorActionPreference = "Continue"
$project = Resolve-Path (Join-Path $PSScriptRoot "..")
if (-not (Test-Path $Godot)) { Write-Host "Godot not found at $Godot"; exit 2 }
$failed = 0

function Step($name, [scriptblock]$body) {
    Write-Host "`n--- $name"
    $out = & $body 2>&1 | Out-String
    $code = $LASTEXITCODE
    $bad = [regex]::Matches($out, "(?m)^.*(SCRIPT ERROR|ERROR:|Parse Error).*$")
    if ($code -ne 0 -or $bad.Count -gt 0) {
        $script:failed++
        Write-Host "FAILED (exit $code)"; Write-Host $out
    } else {
        Write-Host "ok"
        if ($name -like "validate*" -or $name -like "test_*") { Write-Host $out }
    }
}

Step "import project (rebuild class cache, load all resources)" { & $Godot --headless --path $project --import }
Get-ChildItem -Path (Join-Path $project "scripts"), (Join-Path $project "tests") -Filter *.gd -Recurse | ForEach-Object {
    $res = "res://" + $_.FullName.Substring($project.Path.Length + 1).Replace("\", "/")
    Step "parse $res" { & $Godot --headless --path $project --check-only --script $res }
}
Step "test_network_model.gd (Phase 2: model, loader, validator, conflicts)" { & $Godot --headless --path $project --script res://tests/test_network_model.gd }
Step "test_network_scene.gd (Phase 2: scene consumes network)" { & $Godot --headless --path $project --script res://tests/test_network_scene.gd }
Step "test_sim_core.gd (Phase 3: traffic simulation engine)" { & $Godot --headless --path $project --script res://tests/test_sim_core.gd }
Step "test_controllers.gd (Phase 4: controllers, scenarios, reproducibility)" { & $Godot --headless --path $project --script res://tests/test_controllers.gd }
Step "test_policy.gd (Phase 7: policy inference parity)" { & $Godot --headless --path $project --script res://tests/test_policy.gd }
Step "test_corridor.gd (Phase 8: linked intersections)" { & $Godot --headless --path $project --script res://tests/test_corridor.gd }
Step "test_visual_modes.gd (C-key controller cycling, automated)" { & $Godot --headless --path $project --script res://tests/test_visual_modes.gd }
Step "validate_project.gd (structure + camera checks)" { & $Godot --headless --path $project --script res://tests/validate_project.gd }
Step "run main scene headless for 120 frames" { & $Godot --headless --path $project --quit-after 120 }

Write-Host "`n== headless checks: $failed failed step(s) =="
exit ([int]($failed -gt 0))
