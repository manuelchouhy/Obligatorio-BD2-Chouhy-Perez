USE ticketing;

CREATE OR REPLACE VIEW v_eventos_disponibles AS
SELECT
    e.id AS evento_id,
    e.fecha_hora_inicio,
    e.fecha_hora_fin,
    e.estado,
    est.id AS estadio_id,
    est.nombre AS estadio,
    p.nombre AS pais,
    el.nombre AS equipo_local,
    ev.nombre AS equipo_visitante,
    es.id AS evento_sector_id,
    s.id AS sector_id,
    s.nombre AS sector,
    s.costo,
    s.capacidad_maxima,
    COUNT(en.id) AS entradas_emitidas,
    GREATEST(s.capacidad_maxima - COUNT(en.id), 0) AS disponibles
FROM evento e
JOIN estadio est ON est.id = e.estadio_id
JOIN pais p ON p.id = est.pais_id
JOIN equipo el ON el.id = e.equipo_local_id
JOIN equipo ev ON ev.id = e.equipo_visitante_id
JOIN evento_sector es ON es.evento_id = e.id AND es.habilitado = TRUE
JOIN sector s ON s.id = es.sector_id AND s.activo = TRUE
LEFT JOIN entrada en ON en.evento_sector_id = es.id AND en.estado <> 'anulada'
GROUP BY e.id, e.fecha_hora_inicio, e.fecha_hora_fin, e.estado, est.id, est.nombre,
         p.nombre, el.nombre, ev.nombre, es.id, s.id, s.nombre, s.costo, s.capacidad_maxima;

CREATE OR REPLACE VIEW v_ranking_eventos AS
SELECT
    e.id AS evento_id,
    el.nombre AS equipo_local,
    ev.nombre AS equipo_visitante,
    est.nombre AS estadio,
    e.fecha_hora_inicio,
    COUNT(en.id) AS entradas_vendidas,
    RANK() OVER (ORDER BY COUNT(en.id) DESC) AS posicion
FROM evento e
JOIN equipo el ON el.id = e.equipo_local_id
JOIN equipo ev ON ev.id = e.equipo_visitante_id
JOIN estadio est ON est.id = e.estadio_id
LEFT JOIN evento_sector es ON es.evento_id = e.id
LEFT JOIN entrada en ON en.evento_sector_id = es.id AND en.estado <> 'anulada'
GROUP BY e.id, el.nombre, ev.nombre, est.nombre, e.fecha_hora_inicio;

CREATE OR REPLACE VIEW v_ranking_compradores AS
SELECT
    u.id AS usuario_id,
    u.nombre_completo,
    u.mail,
    COUNT(en.id) AS entradas_compradas,
    COALESCE(SUM(en.precio_unitario), 0) AS subtotal_comprado,
    RANK() OVER (ORDER BY COUNT(en.id) DESC) AS posicion
FROM usuario u
JOIN usuario_rol ur ON ur.usuario_id = u.id AND ur.rol = 'USUARIO_GENERAL'
LEFT JOIN venta v ON v.usuario_id = u.id AND v.estado IN ('confirmada','paga')
LEFT JOIN entrada en ON en.venta_id = v.id AND en.estado <> 'anulada'
GROUP BY u.id, u.nombre_completo, u.mail;

CREATE OR REPLACE VIEW v_cumplimiento_funcionario_sector AS
SELECT
    af.funcionario_id,
    u.nombre_completo AS funcionario,
    e.id AS evento_id,
    CONCAT(el.nombre, ' vs ', ev.nombre) AS evento,
    es.id AS evento_sector_id,
    s.nombre AS sector,
    COUNT(v.id) AS validaciones_realizadas,
    CASE WHEN COUNT(v.id) > 0 THEN 'cumplido' ELSE 'pendiente' END AS estado_cumplimiento
FROM asignacion_funcionario af
JOIN usuario u ON u.id = af.funcionario_id
JOIN evento_sector es ON es.id = af.evento_sector_id
JOIN evento e ON e.id = es.evento_id
JOIN equipo el ON el.id = e.equipo_local_id
JOIN equipo ev ON ev.id = e.equipo_visitante_id
JOIN sector s ON s.id = es.sector_id
LEFT JOIN validacion v ON v.funcionario_id = af.funcionario_id
                         AND v.entrada_id IN (
                             SELECT en.id FROM entrada en WHERE en.evento_sector_id = es.id
                         )
GROUP BY af.funcionario_id, u.nombre_completo, e.id, el.nombre, ev.nombre, es.id, s.nombre;

CREATE OR REPLACE VIEW v_entradas_detalle AS
SELECT
    en.id AS entrada_id,
    en.codigo_publico,
    en.propietario_actual_id,
    u.nombre_completo AS propietario,
    u.mail AS propietario_mail,
    en.estado,
    en.precio_unitario,
    v.id AS venta_id,
    v.estado AS estado_venta,
    e.id AS evento_id,
    CONCAT(el.nombre, ' vs ', ev.nombre) AS evento,
    e.fecha_hora_inicio,
    est.nombre AS estadio,
    s.nombre AS sector,
    es.id AS evento_sector_id,
    (SELECT COUNT(*) FROM transferencia t WHERE t.entrada_id = en.id AND t.estado = 'aceptada') AS transferencias_aceptadas
FROM entrada en
JOIN usuario u ON u.id = en.propietario_actual_id
JOIN venta v ON v.id = en.venta_id
JOIN evento_sector es ON es.id = en.evento_sector_id
JOIN evento e ON e.id = es.evento_id
JOIN equipo el ON el.id = e.equipo_local_id
JOIN equipo ev ON ev.id = e.equipo_visitante_id
JOIN estadio est ON est.id = e.estadio_id
JOIN sector s ON s.id = es.sector_id;
