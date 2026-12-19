$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$Engine = Join-Path $ProjectRoot "..\..\executables\godot.exe"
$TestRoot = Join-Path $env:TEMP ("blood_moon_regression_" + [guid]::NewGuid().ToString("N"))
$Processes = New-Object System.Collections.ArrayList
New-Item -ItemType Directory -Force -Path $TestRoot | Out-Null

function New-TestProcess {
    param([string]$Name, [string[]]$Arguments, [string]$SharedDirectory = "")
    if ([string]::IsNullOrEmpty($SharedDirectory)) {
        $SharedDirectory = $Name
    }
    $AppData = Join-Path $TestRoot $SharedDirectory
    New-Item -ItemType Directory -Force -Path $AppData | Out-Null
    $EngineLog = Join-Path $TestRoot ($Name + ".engine.log")
    $Stdout = Join-Path $TestRoot ($Name + ".stdout.log")
    $Stderr = Join-Path $TestRoot ($Name + ".stderr.log")
    $OldAppData = $env:APPDATA
    try {
        $env:APPDATA = $AppData
        $AllArguments = @("--headless", "--path", ".") + $Arguments + @("--log-file", $EngineLog)
        $Process = Start-Process -FilePath $Engine -WorkingDirectory $ProjectRoot -ArgumentList $AllArguments -RedirectStandardOutput $Stdout -RedirectStandardError $Stderr -PassThru
    } finally {
        $env:APPDATA = $OldAppData
    }
    [void]$Processes.Add($Process)
    return @{ Process = $Process; EngineLog = $EngineLog; Stdout = $Stdout; Stderr = $Stderr; Name = $Name }
}

function Wait-TestProcess {
    param([hashtable]$Info, [int]$ExpectedCode, [string]$SuccessMarker = "")
    $Info.Process | Wait-Process -Timeout 60
    if (-not $Info.Process.HasExited) {
        throw "$($Info.Name) timed out"
    }
    $Info.Process.WaitForExit()
    $Info.Process.Refresh()
    $Code = $Info.Process.ExitCode
    $LogText = @($Info.Stdout, $Info.Stderr, $Info.EngineLog) | Where-Object { Test-Path $_ } | ForEach-Object { [IO.File]::ReadAllText($_) }
    $JoinedLog = $LogText -join "`n"
    if ([string]::IsNullOrWhiteSpace([string]$Code) -and $ExpectedCode -eq 0 -and $Info.Process.HasExited -and $SuccessMarker.Length -gt 0) {
        $JoinedLog = $LogText -join "`n"
        if ($JoinedLog.Contains($SuccessMarker) -and -not $JoinedLog.Contains("ERROR:")) {
            Write-Output "PASS: $($Info.Name) completed with verified success marker"
            return
        }
    }
    if ($Code -ne $ExpectedCode) {
        $Details = @($Info.Stdout, $Info.Stderr, $Info.EngineLog) | Where-Object { Test-Path $_ } | ForEach-Object { [IO.File]::ReadAllText($_) }
        throw "$($Info.Name) exited $Code, expected $ExpectedCode`n$($Details -join "`n")"
    }
    Write-Output "PASS: $($Info.Name) exited $Code"
}

try {
    Wait-TestProcess (New-TestProcess "unit" @("-s", "tests\run_tests.gd")) 0
    Wait-TestProcess (New-TestProcess "simulation" @("tests\simulation_integration.tscn")) 0
    Wait-TestProcess (New-TestProcess "skin_preview" @("tests\skin_preview_tests.tscn")) 0
    Wait-TestProcess (New-TestProcess "battle_records" @("tests\battle_records_tests.tscn")) 0
    Wait-TestProcess (New-TestProcess "progression" @("tests\progression_tests.tscn")) 0

    $First = New-TestProcess "instance_first" @() "instance_shared"
    Start-Sleep -Seconds 1
    Wait-TestProcess (New-TestProcess "instance_second" @("--quit-after", "60") "instance_shared") 23
    Stop-Process -Id $First.Process.Id -Force
    $First.Process | Wait-Process -Timeout 10
    Start-Sleep -Seconds 11
    Wait-TestProcess (New-TestProcess "instance_stale_recovery" @("--quit-after", "3") "instance_shared") 0

    $LanHost = New-TestProcess "lan_host" @("tests\lan_integration.tscn", "--", "--role=host")
    Start-Sleep -Milliseconds 700
    Wait-TestProcess (New-TestProcess "lan_client" @("tests\lan_integration.tscn", "--", "--role=client")) 0
    Wait-TestProcess $LanHost 0 "HOST CHECKS: 0 failures"

    Write-Output "ALL WINDOWS TESTS PASSED"
    Write-Output "Logs: $TestRoot"
} finally {
    foreach ($Process in $Processes) {
        if ($Process -ne $null -and -not $Process.HasExited) {
            Stop-Process -Id $Process.Id -Force
        }
    }
}
