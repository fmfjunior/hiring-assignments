<#
.SYNOPSIS
  Install, start or remove a GitHub Actions self-hosted runner on this machine, so the pipeline's
  "deploy-local" job can deploy to the local kind cluster from sre/infra.

.DESCRIPTION
  Get a token from GitHub: repo Settings > Actions > Runners > New self-hosted runner (copy the
  value after --token). Tokens expire after one hour.

    .\self-hosted-runner.ps1 -Token <registration token>          # install, register and start
    .\self-hosted-runner.ps1 -Start                               # start again later (e.g. after a reboot)
    .\self-hosted-runner.ps1 -Remove -Token <removal token>       # unregister and delete

  The runner runs as your user, in its own window. Close the window to stop it.
  Security: this repo is public. Keep "Require approval for all outside collaborators" enabled
  for fork pull requests, and remove the runner when you no longer need it.
#>
[CmdletBinding(DefaultParameterSetName = "Install")]
param(
    [Parameter(ParameterSetName = "Install", Mandatory)]
    [Parameter(ParameterSetName = "Remove", Mandatory)]
    [string] $Token,

    [Parameter(ParameterSetName = "Start", Mandatory)]
    [switch] $Start,

    [Parameter(ParameterSetName = "Remove", Mandatory)]
    [switch] $Remove,

    [string] $RunnerDir = (Join-Path $env:USERPROFILE "actions-runner-sre"),
    [string] $Label = "kind-sre"
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Get-RepoUrl {
    # git@github.com:owner/repo.git or https://github.com/owner/repo.git  ->  https://github.com/owner/repo
    $remote = git -C $PSScriptRoot remote get-url origin
    if ($remote -notmatch "github\.com[:/](?<path>[^/]+/[^/]+?)(\.git)?$") { throw "origin is not a GitHub repo: $remote" }
    "https://github.com/$($Matches.path)"
}

function Install-RunnerPackage {
    if (Test-Path (Join-Path $RunnerDir "config.cmd")) { Write-Host "Runner already downloaded in $RunnerDir"; return }

    $release = Invoke-RestMethod "https://api.github.com/repos/actions/runner/releases/latest"
    $version = $release.tag_name.TrimStart("v")
    $asset = "actions-runner-win-x64-$version.zip"
    # The release notes carry the checksum of every package between these markers.
    if ($release.body -notmatch "<!-- BEGIN SHA win-x64 -->(?<sha>[0-9a-f]{64})<!-- END SHA win-x64 -->") { throw "No win-x64 checksum in release notes" }
    $expected = $Matches.sha

    New-Item -ItemType Directory -Force $RunnerDir | Out-Null
    $zip = Join-Path $RunnerDir $asset
    Write-Host "Downloading runner $version"
    Invoke-WebRequest "https://github.com/actions/runner/releases/download/v$version/$asset" -OutFile $zip -UseBasicParsing

    $actual = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
    if ($actual -ne $expected) { Remove-Item $zip; throw "Checksum mismatch for $asset" }
    Expand-Archive $zip -DestinationPath $RunnerDir -Force
    Remove-Item $zip
}

function Set-RunnerPath {
    # The runner reads .env at startup. Put Git's bash first, so `shell: bash` steps use Git Bash
    # rather than WSL's C:\Windows\System32\bash.exe, and include the PATH that has docker, kubectl and helm.
    $gitBin = Join-Path (Split-Path (Split-Path (Get-Command git).Source)) "bin"
    $path = @($gitBin, [Environment]::GetEnvironmentVariable("Path", "Machine"), [Environment]::GetEnvironmentVariable("Path", "User")) -join ";"
    Set-Content -Path (Join-Path $RunnerDir ".env") -Value "PATH=$path" -Encoding ascii
}

function Start-Runner {
    Start-Process -FilePath (Join-Path $RunnerDir "run.cmd") -WorkingDirectory $RunnerDir
    Write-Host "Runner started in a new window. Close that window to stop it."
}

switch ($PSCmdlet.ParameterSetName) {
    "Install" {
        Install-RunnerPackage
        Set-RunnerPath
        & (Join-Path $RunnerDir "config.cmd") --unattended --replace `
            --url (Get-RepoUrl) --token $Token `
            --name "$env:COMPUTERNAME-$Label" --labels $Label --work _work
        if ($LASTEXITCODE -ne 0) { throw "Runner registration failed" }
        Start-Runner
    }
    "Start" { Start-Runner }
    "Remove" {
        & (Join-Path $RunnerDir "config.cmd") remove --token $Token
        if ($LASTEXITCODE -ne 0) { throw "Runner removal failed" }
        Remove-Item -Recurse -Force $RunnerDir
        Write-Host "Runner removed."
    }
}
