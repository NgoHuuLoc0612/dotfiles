# windows-setup.ps1
# Run as Administrator in PowerShell
# Installs: Memurai (Redis), VS Code, JetBrains Mono Nerd Font, .wslconfig
#
# Usage: powershell -ExecutionPolicy Bypass -File windows-setup.ps1

#Requires -RunAsAdministrator

$ErrorActionPreference = "Stop"

function Info    { Write-Host "[INFO] $args" -ForegroundColor Cyan }
function Success { Write-Host "[OK]   $args" -ForegroundColor Green }
function Warn    { Write-Host "[WARN] $args" -ForegroundColor Yellow }
function Header  { Write-Host "`n══ $args ══`n" -ForegroundColor Blue }

# ── Winget check ───────────────────────────────────────────────
function Ensure-Winget {
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        Warn "winget not found. Install App Installer from Microsoft Store."
        Start-Process "ms-windows-store://pdp/?ProductId=9NBLGGH4NNS1"
        Read-Host "Press Enter after installing winget"
    }
}

# ─────────────────────────────────────────────────────────────
#  1. Winget packages
# ─────────────────────────────────────────────────────────────
Header "Winget packages"
Ensure-Winget

$packages = @(
    @{ Id = "Microsoft.VisualStudioCode"; Name = "VS Code" },
    @{ Id = "Git.Git";                    Name = "Git for Windows" },
    @{ Id = "Microsoft.WindowsTerminal";  Name = "Windows Terminal" },
    @{ Id = "Microsoft.PowerShell";       Name = "PowerShell 7" },
    @{ Id = "Schniz.fnm";                 Name = "fnm (Node version manager)" },
    @{ Id = "sharkdp.bat";                Name = "bat" },
    @{ Id = "BurntSushi.ripgrep.MSVC";    Name = "ripgrep" },
    @{ Id = "junegunn.fzf";               Name = "fzf" }
)

foreach ($pkg in $packages) {
    $installed = winget list --id $pkg.Id 2>$null | Select-String $pkg.Id
    if ($installed) {
        Success "$($pkg.Name) already installed"
    } else {
        Info "Installing $($pkg.Name)..."
        winget install --id $pkg.Id --silent --accept-package-agreements --accept-source-agreements
        Success "$($pkg.Name) installed"
    }
}

# ─────────────────────────────────────────────────────────────
#  2. Memurai (Redis for Windows)
# ─────────────────────────────────────────────────────────────
Header "Memurai (Redis for Windows)"

$MemuraiService = Get-Service -Name "Memurai" -ErrorAction SilentlyContinue
if ($MemuraiService) {
    Success "Memurai already installed (Status: $($MemuraiService.Status))"
} else {
    $MemuraiVersion = "4.1.0"  # Update as needed
    $MemuraiUrl = "https://www.memurai.com/downloads/memurai-${MemuraiVersion}.msi"
    $MemuraiMsi = "$env:TEMP\memurai.msi"

    Info "Downloading Memurai ${MemuraiVersion}..."
    try {
        Invoke-WebRequest -Uri $MemuraiUrl -OutFile $MemuraiMsi -UseBasicParsing
        Info "Installing Memurai..."
        Start-Process msiexec.exe -ArgumentList "/i `"$MemuraiMsi`" /quiet /norestart" -Wait
        Remove-Item $MemuraiMsi -Force -ErrorAction SilentlyContinue
        Success "Memurai installed"
    } catch {
        Warn "Memurai auto-download failed. Download manually from: https://www.memurai.com/get-memurai"
        Warn "Or use: winget install Janea.Memurai"
    }

    # Attempt winget fallback
    try {
        winget install --id Janea.Memurai --silent --accept-package-agreements 2>$null
    } catch {}
}

# Configure Memurai to bind on all interfaces (for WSL2 access)
$MemuraiConfig = "C:\Program Files\Memurai\memurai.conf"
if (Test-Path $MemuraiConfig) {
    $config = Get-Content $MemuraiConfig
    if ($config -notmatch "^bind 0.0.0.0") {
        $config = $config -replace "^bind 127.0.0.1", "bind 0.0.0.0"
        $config | Set-Content $MemuraiConfig
        Info "Memurai config updated to bind 0.0.0.0"
        # Restart service
        Restart-Service -Name "Memurai" -ErrorAction SilentlyContinue
    }
}

# Firewall rule for Memurai (WSL2 access)
$fwRule = Get-NetFirewallRule -DisplayName "Memurai Redis WSL2" -ErrorAction SilentlyContinue
if (-not $fwRule) {
    New-NetFirewallRule -DisplayName "Memurai Redis WSL2" `
        -Direction Inbound -Protocol TCP -LocalPort 6379 `
        -Action Allow -Profile Any | Out-Null
    Success "Firewall rule created for Memurai port 6379"
}

# ─────────────────────────────────────────────────────────────
#  3. JetBrains Mono Nerd Font
# ─────────────────────────────────────────────────────────────
Header "JetBrainsMono Nerd Font"

$FontsDir = "$env:LOCALAPPDATA\Microsoft\Windows\Fonts"
$SystemFontsDir = "C:\Windows\Fonts"
$FontAlreadyInstalled = Get-ChildItem $SystemFontsDir -Filter "JetBrainsMono*" -ErrorAction SilentlyContinue

if ($FontAlreadyInstalled) {
    Success "JetBrainsMono Nerd Font already installed"
} else {
    $JBM_VER = "3.2.1"
    $JBM_ZIP = "$env:TEMP\JetBrainsMono.zip"
    $JBM_DIR = "$env:TEMP\JetBrainsMono"

    Info "Downloading JetBrainsMono Nerd Font v${JBM_VER}..."
    Invoke-WebRequest -Uri "https://github.com/ryanoasis/nerd-fonts/releases/download/v${JBM_VER}/JetBrainsMono.zip" `
        -OutFile $JBM_ZIP -UseBasicParsing

    Expand-Archive -Path $JBM_ZIP -DestinationPath $JBM_DIR -Force

    # Install fonts
    $fonts = Get-ChildItem "$JBM_DIR\*.ttf" | Where-Object { $_.Name -notmatch "WindowsCompatible" }
    foreach ($font in $fonts) {
        $dest = Join-Path $SystemFontsDir $font.Name
        if (-not (Test-Path $dest)) {
            Copy-Item $font.FullName -Destination $SystemFontsDir
        }
    }

    # Register fonts in registry
    $regPath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts"
    foreach ($font in $fonts) {
        $fontName = [System.IO.Path]::GetFileNameWithoutExtension($font.Name) + " (TrueType)"
        Set-ItemProperty -Path $regPath -Name $fontName -Value $font.Name -ErrorAction SilentlyContinue
    }

    Remove-Item $JBM_ZIP, $JBM_DIR -Recurse -Force -ErrorAction SilentlyContinue
    Success "JetBrainsMono Nerd Font installed"
}

# ─────────────────────────────────────────────────────────────
#  4. .wslconfig
# ─────────────────────────────────────────────────────────────
Header "WSL2 .wslconfig"

$WslConfig = "$env:USERPROFILE\.wslconfig"
if (-not (Test-Path $WslConfig)) {
    $TotalRAM = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
    $WslRAM   = [math]::Max(4, [math]::Round($TotalRAM * 0.5))
    $WslSwap  = [math]::Round($WslRAM * 0.5)

    @"
[wsl2]
memory=${WslRAM}GB
swap=${WslSwap}GB
processors=4
localhostForwarding=true
networkingMode=mirrored
dnsTunneling=true
firewall=false
autoProxy=true

[experimental]
autoMemoryReclaim=gradual
sparseVhd=true
"@ | Set-Content $WslConfig

    Success ".wslconfig created at $WslConfig (${WslRAM}GB RAM, ${WslSwap}GB swap)"
} else {
    Success ".wslconfig already exists at $WslConfig"
}

# ─────────────────────────────────────────────────────────────
#  5. Windows Terminal profile for WSL2
# ─────────────────────────────────────────────────────────────
Header "Windows Terminal settings"

$WTSettingsDir = "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState"
$WTSettings = "$WTSettingsDir\settings.json"

if (Test-Path $WTSettings) {
    Info "Windows Terminal settings.json found — manual font update recommended"
    Info "Set: 'fontFace': 'JetBrainsMono Nerd Font' in your profile"
} else {
    Warn "Windows Terminal settings not found at $WTSettings"
}

# ─────────────────────────────────────────────────────────────
#  6. VS Code extensions
# ─────────────────────────────────────────────────────────────
Header "VS Code extensions"

$code = Get-Command code -ErrorAction SilentlyContinue
if ($code) {
    $extensions = @(
        "EliverLara.andromeda",
        "ms-vscode-remote.remote-wsl",
        "ms-vscode-remote.remote-ssh",
        "eamodio.gitlens",
        "esbenp.prettier-vscode",
        "dbaeumer.vscode-eslint",
        "ms-python.python",
        "charliermarsh.ruff",
        "ms-vscode.cpptools",
        "bradlc.vscode-tailwindcss",
        "ritwickdey.liveserver",
        "cweijan.vscode-postgresql-client2",
        "usernamehw.errorlens",
        "gruntfuggly.todo-tree"
    )
    foreach ($ext in $extensions) {
        code --install-extension $ext --force 2>$null
    }
    Success "VS Code extensions installed"
} else {
    Warn "VS Code not in PATH — install extensions manually after restart"
}

# ─────────────────────────────────────────────────────────────
#  DONE
# ─────────────────────────────────────────────────────────────
Header "Windows setup complete!"

Write-Host ""
Success "Memurai (Redis): port 6379"
Success "Fonts installed: JetBrainsMono Nerd Font"
Success ".wslconfig: $WslConfig"
Write-Host ""
Warn "Restart WSL to apply .wslconfig: wsl --shutdown"
Warn "Then restart Windows Terminal and set font to 'JetBrainsMono Nerd Font'"
Write-Host ""
Info "Next: Open WSL2 and run: bash scripts/bootstrap.sh"
