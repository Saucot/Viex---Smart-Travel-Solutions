[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-Status {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('INFO', 'PASS', 'WARNING', 'FAIL')]
        [string]$Level,

        [Parameter(Mandatory = $true)]
        [string]$Message
    )

    Write-Host "[$Level] $Message"
}

$documentedFlutterVersion = '3.47.5'
$documentedDartVersion = '3.13.4'
$repositoryRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$mobileDirectory = Join-Path $repositoryRoot 'Mobile'
$resultCode = 0
$locationPushed = $false

Write-Host '========================================'
Write-Host 'VIEX Mobile Verification'
Write-Host '========================================'
Write-Status -Level INFO -Message "Repository root: $repositoryRoot"

if (-not (Test-Path -LiteralPath $mobileDirectory -PathType Container)) {
    Write-Status -Level FAIL -Message "Mobile directory was not found: $mobileDirectory"
    exit 1
}

if (-not (Test-Path -LiteralPath (Join-Path $mobileDirectory 'pubspec.yaml') -PathType Leaf)) {
    Write-Status -Level FAIL -Message 'Mobile/pubspec.yaml was not found.'
    exit 1
}

Write-Status -Level INFO -Message 'Mobile directory found.'

$flutterCommand = Get-Command flutter -ErrorAction SilentlyContinue
if ($null -eq $flutterCommand) {
    Write-Status -Level FAIL -Message 'Flutter is not available on PATH.'
    exit 1
}

Write-Status -Level PASS -Message 'Flutter is available on PATH.'

try {
    Push-Location -LiteralPath $mobileDirectory
    $locationPushed = $true

    Write-Status -Level INFO -Message "Documented baseline: Flutter $documentedFlutterVersion stable; Dart $documentedDartVersion."
    Write-Status -Level INFO -Message 'Detected Flutter version:'

    $flutterVersionOutput = @(& flutter --version 2>&1)
    $flutterVersionExitCode = $LASTEXITCODE
    foreach ($line in $flutterVersionOutput) {
        Write-Host $line
    }

    if ($flutterVersionExitCode -ne 0) {
        Write-Status -Level FAIL -Message "flutter --version returned exit code $flutterVersionExitCode."
        $resultCode = $flutterVersionExitCode
    }
    else {
        $flutterVersionText = $flutterVersionOutput -join "`n"
        if ($flutterVersionText -notmatch "Flutter\s+$([regex]::Escape($documentedFlutterVersion))\b") {
            Write-Status -Level WARNING -Message "Detected Flutter differs from the documented baseline $documentedFlutterVersion."
        }
        if ($flutterVersionText -notmatch "Dart\s+$([regex]::Escape($documentedDartVersion))\b") {
            Write-Status -Level WARNING -Message "Detected Dart differs from the documented baseline $documentedDartVersion."
        }

        Write-Host ''
        Write-Host 'Informative checks'
        Write-Host '----------------------------------------'

        $informativeChecks = @(
            [pscustomobject]@{ Label = 'flutter doctor -v'; Arguments = @('doctor', '-v') },
            [pscustomobject]@{ Label = 'flutter devices'; Arguments = @('devices') }
        )

        foreach ($check in $informativeChecks) {
            Write-Status -Level INFO -Message $check.Label
            $commandArguments = [string[]]$check.Arguments
            & flutter @commandArguments
            $commandExitCode = $LASTEXITCODE

            if ($commandExitCode -eq 0) {
                Write-Status -Level INFO -Message "$($check.Label) completed with exit code 0."
            }
            else {
                Write-Status -Level WARNING -Message "$($check.Label) returned exit code $commandExitCode; this informative check does not fail the harness."
            }
            Write-Host ''
        }

        Write-Host 'Required checks'
        Write-Host '----------------------------------------'

        $requiredChecks = @(
            [pscustomobject]@{ Step = '1/4'; Label = 'flutter pub get'; Arguments = @('pub', 'get') },
            [pscustomobject]@{ Step = '2/4'; Label = 'flutter analyze'; Arguments = @('analyze') },
            [pscustomobject]@{ Step = '3/4'; Label = 'flutter test'; Arguments = @('test') },
            [pscustomobject]@{ Step = '4/4'; Label = 'flutter build apk --debug'; Arguments = @('build', 'apk', '--debug') }
        )

        foreach ($check in $requiredChecks) {
            Write-Host "[$($check.Step)] $($check.Label)"
            $commandArguments = [string[]]$check.Arguments
            & flutter @commandArguments
            $commandExitCode = $LASTEXITCODE

            if ($commandExitCode -ne 0) {
                Write-Status -Level FAIL -Message "$($check.Label) returned exit code $commandExitCode. Remaining required checks will not run."
                $resultCode = $commandExitCode
                break
            }

            Write-Status -Level PASS -Message "$($check.Label) completed with exit code 0."
            Write-Host ''
        }
    }
}
catch {
    Write-Status -Level FAIL -Message "Unexpected verification error: $($_.Exception.Message)"
    if ($resultCode -eq 0) {
        $resultCode = 1
    }
}
finally {
    if ($locationPushed) {
        Pop-Location
    }
}

Write-Status -Level INFO -Message 'flutter run was not executed; interactive execution remains a manual check that requires an available Android target.'
Write-Host '========================================'
Write-Host 'RESULT'
if ($resultCode -eq 0) {
    Write-Host 'PASS'
}
else {
    Write-Host 'FAIL'
}
Write-Host '========================================'

exit $resultCode
