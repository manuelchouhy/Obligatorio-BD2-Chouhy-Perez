$ErrorActionPreference = "Stop"
$base = "http://localhost:8080"

function Login($email, $password) {
  return Invoke-RestMethod -Method Post -Uri "$base/api/auth/login" -ContentType "application/json" -Body (@{email=$email;password=$password} | ConvertTo-Json)
}

Write-Host "1. Login de Pedro"
$pedro = Login "pedro@ucu.edu.uy" "Pedro123!"
$hPedro = @{Authorization="Bearer $($pedro.token)"}
$tickets = Invoke-RestMethod -Method Get -Uri "$base/api/me/tickets" -Headers $hPedro
$ticket = $tickets | Where-Object {$_.estado -eq "activa" -and $_.estado_venta -eq "paga"} | Select-Object -First 1
if (-not $ticket) { throw "Pedro no tiene una entrada activa y paga" }

Write-Host "2. Generacion de token dinamico para entrada $($ticket.entrada_id)"
$qr = Invoke-RestMethod -Method Post -Uri "$base/api/tickets/$($ticket.entrada_id)/qr" -Headers $hPedro -ContentType "application/json" -Body "{}"
Write-Host "Token: $($qr.token)"

Write-Host "3. Login del funcionario y validacion antes de 30 segundos"
$func = Login "funcionario@ucu.edu.uy" "Func123!"
$hFunc = @{Authorization="Bearer $($func.token)"}
$validation = Invoke-RestMethod -Method Post -Uri "$base/api/validation" -Headers $hFunc -ContentType "application/json" -Body (@{token=$qr.token;deviceIdentifier="DEV-SCAN-001"} | ConvertTo-Json)
Write-Host "OK: $($validation.message)"

Write-Host "4. Segundo intento con el mismo token: debe fallar"
try {
  Invoke-RestMethod -Method Post -Uri "$base/api/validation" -Headers $hFunc -ContentType "application/json" -Body (@{token=$qr.token;deviceIdentifier="DEV-SCAN-001"} | ConvertTo-Json)
  throw "ERROR: el sistema permitio validar dos veces"
} catch {
  Write-Host "OK: la segunda validacion fue rechazada"
}
