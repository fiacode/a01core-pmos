param(
  [string]$Port = "",
  [int]$Read = 15,
  [string]$Send = "",
  [int]$Baud = 115200
)

# Consola serie USB del initramfs de pmOS (acm.usb0 -> puerto COM en Windows).
#   -Port COM5 -Read 20              : solo escuchar
#   -Send "cat /pmOS_init.log\n"     : envia una linea y sigue leyendo

$ErrorActionPreference = "Stop"

if (-not $Port) {
  Write-Output "=== puertos serie del sistema ==="
  Get-CimInstance Win32_SerialPort -ErrorAction SilentlyContinue |
    Select-Object DeviceID, Name, PNPDeviceID | Format-Table -AutoSize | Out-String | Write-Output
  Write-Output "=== dispositivos con 'COM' en el PnP ==="
  Get-PnpDevice -ErrorAction SilentlyContinue |
    Where-Object { $_.FriendlyName -match "COM|Serial|Serie|USB" -and $_.Status -eq "OK" } |
    Select-Object Status, FriendlyName, InstanceId | Format-Table -AutoSize | Out-String | Write-Output
  exit 0
}

$sp = New-Object System.IO.Ports.SerialPort $Port, $Baud, "None", 8, "One"
$sp.ReadTimeout = 300
$sp.Handshake = "None"
try {
  $sp.Open()
} catch {
  Write-Output "ERROR al abrir $Port : $($_.Exception.Message)"
  exit 1
}

Write-Output "=== $Port abierto a $Baud baudios ==="

if ($Send) {
  Start-Sleep -Milliseconds 400
  $text = $Send -replace '\\n', "`r`n"
  $sp.Write($text)
  Write-Output "--- enviado: $($text.Trim())"
}

$deadline = (Get-Date).AddSeconds($Read)
while ((Get-Date) -lt $deadline) {
  try {
    $line = $sp.ReadLine()
    if ($line -ne $null) { Write-Output $line }
  } catch [System.TimeoutException] {
    # sin datos: seguir
  }
}

$sp.Close()
Write-Output "=== fin de la lectura ==="
