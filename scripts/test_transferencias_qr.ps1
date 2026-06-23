$base = "http://localhost:8080"
$pass = 0; $fail = 0

function CallApi {
    param([string]$method, [string]$path, $body, [hashtable]$hdrs = @{})
    $h = $hdrs + @{"Content-Type"="application/json"}
    $p = @{Method=$method; Uri=("$base"+$path); Headers=$h}
    if ($null -ne $body) { $p["Body"] = ($body | ConvertTo-Json -Compress) }
    try { return @{ok=$true; data=(Invoke-RestMethod @p)} }
    catch {
        $msg = $_.Exception.Message
        try { $msg = ($_.ErrorDetails.Message | ConvertFrom-Json).error } catch {}
        return @{ok=$false; error=$msg}
    }
}

function Check($label, $result, $expectOk=$true) {
    if ($result.ok -eq $expectOk) { Write-Host "  PASS  $label" -ForegroundColor Green; $script:pass++ }
    else {
        $d = if ($result.ok) { "debia fallar pero OK" } else { $result.error }
        Write-Host "  FAIL  $label -- $d" -ForegroundColor Red; $script:fail++
    }
}

# Logins
$pedro = (CallApi "POST" "/api/auth/login" @{email="pedro@ucu.edu.uy"; password="Pedro123!"}).data
$maria = (CallApi "POST" "/api/auth/login" @{email="maria@ucu.edu.uy"; password="Maria123!"}).data
$func  = (CallApi "POST" "/api/auth/login" @{email="funcionario@ucu.edu.uy"; password="Func123!"}).data
$hP = @{Authorization="Bearer "+$pedro.token}
$hM = @{Authorization="Bearer "+$maria.token}
$hF = @{Authorization="Bearer "+$func.token}

# Comprar 1 entrada y pagarla para usar en transferencias/QR
$sale = CallApi "POST" "/api/sales" @{eventSectorIds=@(2)} $hP
$sid  = $sale.data.saleId
CallApi "POST" "/api/sales/$sid/confirm" @{} $hP | Out-Null
CallApi "POST" "/api/sales/$sid/pay"     @{} $hP | Out-Null

# Obtener entrada activa de Pedro
$tickets = (CallApi "GET" "/api/me/tickets" $null $hP).data
$t = $tickets | Where-Object { $_.estado -eq "activa" -and $_.estado_venta -eq "paga" } | Select-Object -First 1
$tid = $t.entrada_id

Write-Host "=== 6. TRANSFERENCIAS ===" -ForegroundColor Cyan

# Solicitar transferencia de entrada no paga (debe fallar)
$saleNoPago = CallApi "POST" "/api/sales" @{eventSectorIds=@(3)} $hP
Check "Transferir venta no paga (falla)" (CallApi "POST" "/api/transfers" @{ticketId=$saleNoPago.data.saleId; destinationEmail="maria@ucu.edu.uy"} $hP) $false

# Transferencia válida Pedro->Maria
$tr1 = CallApi "POST" "/api/transfers" @{ticketId=$tid; destinationEmail="maria@ucu.edu.uy"} $hP
Check "Solicitar transferencia" $tr1
$trid = $tr1.data.transferId

# Intentar segunda transferencia pendiente de la misma entrada (debe fallar - unicidad)
Check "Segunda transferencia pendiente misma entrada (falla)" (CallApi "POST" "/api/transfers" @{ticketId=$tid; destinationEmail="maria@ucu.edu.uy"} $hP) $false

# Aceptar con usuario incorrecto (Pedro intenta aceptar la suya propia — falla)
Check "Aceptar con usuario incorrecto (falla)" (CallApi "POST" "/api/transfers/$trid/accept" @{} $hP) $false

# Aceptar correctamente
Check "Aceptar transferencia (Maria)" (CallApi "POST" "/api/transfers/$trid/accept" @{} $hM)

# Verificar cambio de propietario
$mTickets = (CallApi "GET" "/api/me/tickets" $null $hM).data
$moved = $mTickets | Where-Object { $_.entrada_id -eq $tid }
if ($moved) { Check "Entrada ahora en Maria" @{ok=$true} }
else { Check "Entrada ahora en Maria" @{ok=$false; error="no aparece en Maria"} }

# Transferencia de vuelta Maria->Pedro (aceptada 2)
$tr2 = CallApi "POST" "/api/transfers" @{ticketId=$tid; destinationEmail="pedro@ucu.edu.uy"} $hM
Check "Transfer 2: Maria->Pedro" $tr2
CallApi "POST" "/api/transfers/$($tr2.data.transferId)/accept" @{} $hP | Out-Null

# Transfer 3: Pedro->Maria (aceptada 3)
$tr3 = CallApi "POST" "/api/transfers" @{ticketId=$tid; destinationEmail="maria@ucu.edu.uy"} $hP
Check "Transfer 3: Pedro->Maria" $tr3
CallApi "POST" "/api/transfers/$($tr3.data.transferId)/accept" @{} $hM | Out-Null

# 4a transferencia — debe fallar por limite 3
Check "4a transferencia (limite 3, falla)" (CallApi "POST" "/api/transfers" @{ticketId=$tid; destinationEmail="pedro@ucu.edu.uy"} $hM) $false

# Transferir a si mismo (debe fallar)
Check "Transferir a si mismo (falla)" (CallApi "POST" "/api/transfers" @{ticketId=$tid; destinationEmail="maria@ucu.edu.uy"} $hM) $false

Write-Host ""
Write-Host "=== 7. QR Y VALIDACION ===" -ForegroundColor Cyan

# Reloguear Pedro (tiene entradas activas)
$pedro2 = (CallApi "POST" "/api/auth/login" @{email="pedro@ucu.edu.uy"; password="Pedro123!"}).data
$hP2 = @{Authorization="Bearer "+$pedro2.token}

$pTickets = (CallApi "GET" "/api/me/tickets" $null $hP2).data
$at = $pTickets | Where-Object { $_.estado -eq "activa" -and $_.estado_venta -eq "paga" } | Select-Object -First 1

if (-not $at) {
    # Comprar nueva entrada
    $ns = CallApi "POST" "/api/sales" @{eventSectorIds=@(4)} $hP2
    CallApi "POST" "/api/sales/$($ns.data.saleId)/confirm" @{} $hP2 | Out-Null
    CallApi "POST" "/api/sales/$($ns.data.saleId)/pay" @{} $hP2 | Out-Null
    $pTickets = (CallApi "GET" "/api/me/tickets" $null $hP2).data
    $at = $pTickets | Where-Object { $_.estado -eq "activa" -and $_.estado_venta -eq "paga" } | Select-Object -First 1
}

$atid = $at.entrada_id
$seg = "qr"
$qrPath = "/api/tickets/$atid/$seg"

# Generar QR
$qr1 = CallApi "POST" $qrPath @{} $hP2
Check "Generar token QR" $qr1
$tok1 = $qr1.data.token

# Generar segundo QR (invalida el primero)
$qr2 = CallApi "POST" $qrPath @{} $hP2
Check "Regenerar QR (invalida anterior)" $qr2
$tok2 = $qr2.data.token

# Validar con token anterior (tok1 ya expirado)
Check "Token anterior invalidado (falla)" (CallApi "POST" "/api/validation" @{token=$tok1; deviceIdentifier="DEV-SCAN-001"} $hF) $false

# Validar con dispositivo falso
Check "Dispositivo inexistente (falla)" (CallApi "POST" "/api/validation" @{token=$tok2; deviceIdentifier="FAKE-DEV"} $hF) $false

# Validar correctamente
$val = CallApi "POST" "/api/validation" @{token=$tok2; deviceIdentifier="DEV-SCAN-001"} $hF
Check "Validacion exitosa" $val

# Reutilizar token (ya consumido)
Check "Reutilizar token consumido (falla)" (CallApi "POST" "/api/validation" @{token=$tok2; deviceIdentifier="DEV-SCAN-001"} $hF) $false

# Verificar entrada consumida
$afterTick = (CallApi "GET" "/api/me/tickets" $null $hP2).data
$consumed = $afterTick | Where-Object { $_.entrada_id -eq $atid }
if ($consumed -and $consumed.estado -eq "consumida") { Check "Entrada marcada consumida" @{ok=$true} }
else { Check "Entrada marcada consumida" @{ok=$false; error="estado=$($consumed.estado)"} }

# Generar QR para entrada consumida (debe fallar)
Check "QR sobre entrada consumida (falla)" (CallApi "POST" $qrPath @{} $hP2) $false

Write-Host ""
Write-Host "=== 8. LOGOUT Y TOKEN REVOCADO ===" -ForegroundColor Cyan
Check "Logout" (CallApi "POST" "/api/auth/logout" @{} $hP2)
Check "Token revocado post-logout (falla)" (CallApi "GET" "/api/me/tickets" $null $hP2) $false

Write-Host ""
Write-Host "=== RESULTADO FINAL ===" -ForegroundColor Yellow
Write-Host "PASS: $pass  |  FAIL: $fail" -ForegroundColor $(if ($fail -eq 0) { "Green" } else { "Red" })
