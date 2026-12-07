param(
  [Parameter(Mandatory=$true)][string]$Port,
  [Parameter(Mandatory=$true)][string]$Cmd,
  [int]$Timeout = 40,
  [int]$Baud = 115200,
  [string]$Marker = "__QODONE__"
)

# Envia un comando al shell del initramfs (consola USB serie) y espera al
# marcador de fin.   uso: -Port COM8 -Cmd "cat /pmOS_init.log"

$ErrorActionPreference = "Stop"

$sp = New-Object System.IO.Ports.SerialPort $Port, $Baud, "None", 8, "One"
$sp.ReadTimeout = 500
$sp.Handshake = "None"
try { $sp.Open() } catch { Write-Output "ERROR al abrir $Port : $($_.Exception.Message)"; exit 1 }

# Se despierta el getty con un ENTER
$sp.Write("`r`n")
Start-Sleep -Milliseconds 700
$sp.Write(($Cmd -replace '\\n', "`n") + "`r`n")

$buf = ""
$deadline = (Get-Date).AddSeconds($Timeout)
while ((Get-Date) -lt $deadline) {
  try {
    $chunk = $sp.ReadExisting()
    if ($chunk) { $buf += $chunk }
    # busybox ash (con edicion de linea) pregunta la posicion del cursor con
    # ESC[6n y ESPERA la respuesta: hay que responder como un terminal real.
    if ($buf -match "\x1b\[6n") {
      $sp.Write("`x1b[1;1R")
      $buf = $buf -replace "\x1b\[6n", ""
    }
    if ($buf -match [regex]::Escape($Marker)) { break }
  } catch { }
  Start-Sleep -Milliseconds 250
}
$sp.Close()

$out = $buf -replace [regex]::Escape($Marker), ""
$out = $out -replace "`r", ""
Write-Output $out
