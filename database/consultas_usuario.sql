USE ticketing;

-- Cambiar este valor por el usuario que se desea consultar.
SET @usuario_id = 3;

-- Compras ingresadas por el usuario.
SELECT
    v.id AS venta_id,
    v.fecha,
    v.estado,
    v.subtotal,
    v.monto_comision,
    v.monto_total,
    tc.porcentaje AS tasa_aplicada,
    COUNT(en.id) AS cantidad_entradas
FROM venta v
JOIN tasa_comision tc ON tc.id = v.tasa_comision_id
LEFT JOIN entrada en ON en.venta_id = v.id
WHERE v.usuario_id = @usuario_id
GROUP BY v.id, v.fecha, v.estado, v.subtotal, v.monto_comision, v.monto_total, tc.porcentaje
ORDER BY v.fecha DESC;

-- Transferencias enviadas y recibidas.
SELECT
    t.id,
    t.entrada_id,
    CASE WHEN t.usuario_origen_id = @usuario_id THEN 'enviada' ELSE 'recibida' END AS direccion,
    uo.mail AS origen,
    ud.mail AS destino,
    t.fecha_solicitud,
    t.fecha_respuesta,
    t.estado
FROM transferencia t
JOIN usuario uo ON uo.id = t.usuario_origen_id
JOIN usuario ud ON ud.id = t.usuario_destino_id
WHERE t.usuario_origen_id = @usuario_id OR t.usuario_destino_id = @usuario_id
ORDER BY t.fecha_solicitud DESC;

-- Entradas que el usuario posee actualmente.
SELECT *
FROM v_entradas_detalle
WHERE propietario_actual_id = @usuario_id
ORDER BY fecha_hora_inicio, entrada_id;

-- Estadísticas requeridas.
SELECT * FROM v_ranking_eventos ORDER BY posicion, evento_id;
SELECT * FROM v_ranking_compradores ORDER BY posicion, usuario_id;
