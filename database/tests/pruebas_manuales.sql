USE ticketing;

-- Este archivo NO se ejecuta automáticamente. Contiene pruebas para correr de a una.
-- Varias sentencias deben fallar y se encuentran comentadas para no cortar el script.

-- 1) Venta válida de tres entradas.
CALL sp_realizar_venta(3, JSON_ARRAY(1, 1, 2), @venta_prueba);
SELECT @venta_prueba AS venta_creada;
CALL sp_confirmar_venta(@venta_prueba, 3);
CALL sp_pagar_venta(@venta_prueba, 3);

-- 2) Debe fallar: más de cinco entradas.
-- CALL sp_realizar_venta(3, JSON_ARRAY(1,1,1,1,1,1), @venta_invalida);

-- 3) Debe fallar: sector inexistente, sin dejar venta parcial.
-- CALL sp_realizar_venta(3, JSON_ARRAY(9999), @venta_invalida);

-- 4) Transferencia válida. Cambiar @entrada_transferible por una entrada activa y paga de Pedro.
SET @entrada_transferible = (
    SELECT en.id FROM entrada en
    JOIN venta v ON v.id = en.venta_id
    WHERE en.propietario_actual_id = 3 AND en.estado = 'activa' AND v.estado = 'paga'
    LIMIT 1
);
CALL sp_transferir_entrada(@entrada_transferible, 3, 'maria@ucu.edu.uy', @transferencia_prueba);
SELECT @transferencia_prueba AS transferencia_pendiente;
CALL sp_aceptar_transferencia(@transferencia_prueba, 4);

-- 5) QR dinámico para una entrada activa de Pedro.
SET @entrada_qr = (
    SELECT en.id FROM entrada en
    JOIN venta v ON v.id = en.venta_id
    WHERE en.propietario_actual_id = 3 AND en.estado = 'activa' AND v.estado = 'paga'
    LIMIT 1
);
CALL sp_generar_token_qr(@entrada_qr, 3, @token_qr);
SELECT @token_qr AS token_valido_por_30_segundos;
CALL sp_validar_entrada(@token_qr, 2, 'DEV-SCAN-001', @validacion);
SELECT @validacion AS validacion_creada;

-- 6) Debe fallar: reutilización del mismo token/entrada.
-- CALL sp_validar_entrada(@token_qr, 2, 'DEV-SCAN-001', @segunda_validacion);

-- 7) Debe fallar: reactivar entrada consumida.
-- UPDATE entrada SET estado = 'activa' WHERE id = @entrada_qr;
