$base = "http://localhost:8080"
$ErrorActionPreference = "Stop"

function CallApi {
    param([string]$method, [string]$path, $body, [hashtable]$hdrs = @{})
    $allHeaders = $hdrs + @{"Content-Type"="application/json"}
    $p = @{Method=$method; Uri=("$base" + $path); Headers=$allHeaders}
    if ($null -ne $body) { $p["Body"] = ($body | ConvertTo-Json -Compress) }
    return (Invoke-RestMethod @p)
}

$rPedro = CallApi "POST" "/api/auth/login" @{email="pedro@ucu.edu.uy"; password="Pedro123!"}
$hPedro = @{Authorization=("Bearer " + $rPedro.token)}
$rFunc  = CallApi "POST" "/api/auth/login" @{email="funcionario@ucu.edu.uy"; password="Func123!"}
$hFunc  = @{Authorization=("Bearer " + $rFunc.token)}
$rAdmin = CallApi "POST" "/api/auth/login" @{email="admin@ucu.edu.uy"; password="Admin123!"}
$hAdmin = @{Authorization=("Bearer " + $rAdmin.token)}

Write-Host "=== PRUEBA 23: Validar con dispositivo inexistente (debe fallar) ==="
$pTickets = CallApi "GET" "/api/me/tickets" $null $hPedro
$ticket = $pTickets | Where-Object { $_.estado -eq "activa" -and $_.estado_venta -eq "paga" } | Select-Object -First 1
Write-Host "Ticket activo de Pedro: id=$($ticket.entrada_id)"

$seg = "qr"
$ticketPath = "/api/tickets/" + $ticket.entrada_id + "/" + $seg
$qrObj = CallApi "POST" $ticketPath @{} $hPedro
$myTok = [string]$qrObj.token
Write-Host ("Token generado: " + $myTok.Substring(0,20) + "...")

try {
    CallApi "POST" "/api/validation" @{token=$myTok; deviceIdentifier="DISPOSITIVO-FALSO"} $hFunc
    Write-Host "  ERROR: debio rechazar"
} catch {
    Write-Host "  OK: Rechazado correctamente - dispositivo no autorizado"
}

Write-Host ""
Write-Host "=== PRUEBA 24: Cumplimiento de funcionarios ==="
$compliance = CallApi "GET" "/api/admin/compliance" $null $hAdmin
foreach ($c in $compliance) {
    Write-Host ("  " + $c.funcionario + " | Sector " + $c.sector + " | Validaciones=" + $c.validaciones_realizadas + " | " + $c.estado_cumplimiento)
}

Write-Host ""
Write-Host "=== PRUEBA 25: Asignaciones del funcionario ==="
$assignments = CallApi "GET" "/api/official/assignments" $null $hFunc
foreach ($a in $assignments) {
    Write-Host ("  Sector " + $a.sector + " | Validaciones=" + $a.validaciones_realizadas + " | " + $a.estado_cumplimiento)
}

Write-Host ""
Write-Host "=== PRUEBA 26: Validar correctamente con DEV-SCAN-001 ==="
$validOk = CallApi "POST" "/api/validation" @{token=$myTok; deviceIdentifier="DEV-SCAN-001"} $hFunc
Write-Host $validOk.message
Write-Host ("Validation ID: " + $validOk.validationId)

Write-Host ""
Write-Host "=== PRUEBA 27: Segundo intento mismo token (debe fallar) ==="
try {
    CallApi "POST" "/api/validation" @{token=$myTok; deviceIdentifier="DEV-SCAN-001"} $hFunc
    Write-Host "  ERROR: debio rechazar la segunda validacion"
} catch {
    Write-Host "  OK: Rechazado - token ya consumido"
}

Write-Host ""
Write-Host "=== RESUMEN: Estado de entradas de Pedro ==="
$final = CallApi "GET" "/api/me/tickets" $null $hPedro
foreach ($t in $final) {
    Write-Host ("  Entrada " + $t.entrada_id + ": " + $t.estado + " | venta=" + $t.estado_venta)
}
