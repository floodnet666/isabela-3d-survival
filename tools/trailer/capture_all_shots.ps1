param(
    [string[]]$Only = @()
)

$ErrorActionPreference = "Stop"
$godot = "D:\Godot\Godot_v4.7.2-stable_win64_console.exe"
if (-not (Test-Path $godot)) {
    throw "Godot binary not found at $godot"
}

if (Test-Path "override.cfg") {
    throw "Pre-existing override.cfg detected; aborting to avoid overwriting user config."
}

New-Item -ItemType Directory -Force -Path "builds\trailer_clips" | Out-Null

$allShots = @(
    "shot_01", "shot_02", "shot_03", "shot_04", "shot_05", "shot_06",
    "shot_07", "shot_08", "shot_09", "shot_10", "shot_11"
)

if ($Only.Count -gt 0) {
    $parsed = @()
    foreach ($entry in $Only) {
        foreach ($part in ($entry -split ",")) {
            $trimmed = $part.Trim()
            if (-not [string]::IsNullOrWhiteSpace($trimmed)) {
                $parsed += $trimmed
            }
        }
    }
    foreach ($item in $parsed) {
        if ($allShots -notcontains $item) {
            throw "Unknown shot '$item'. Valid: $($allShots -join ', ')"
        }
    }
    $shots = $parsed
} else {
    $shots = $allShots
}

$overrideContent = @"
[display]

window/size/viewport_width=1920
window/size/viewport_height=1080
window/size/mode=3
window/size/borderless=true

[editor]

movie_writer/mjpeg_quality=0.95
"@

try {
    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText("$PWD\override.cfg", $overrideContent, $utf8NoBom)
    foreach ($shot in $shots) {
        $outAvi = "builds\trailer_clips\$shot.avi"
        if (Test-Path $outAvi) {
            Remove-Item -Force $outAvi
        }
        Write-Host "=== Capturing $shot -> $outAvi ==="
        & $godot --path . --fixed-fps 60 --disable-vsync --write-movie $outAvi "res://tools/trailer/trailer_shot_runner.tscn" -- "--shot=$shot"
        if ($LASTEXITCODE -ne 0) {
            throw "Godot exited with code $LASTEXITCODE for $shot"
        }
        if (-not (Test-Path $outAvi)) {
            throw "Expected AVI not created: $outAvi"
        }
        $szMb = [math]::Round((Get-Item $outAvi).Length / 1MB, 2)
        Write-Host "Captured $shot ($szMb MB)"
    }
} finally {
    Remove-Item -Force "override.cfg" -ErrorAction SilentlyContinue
}
