# Modelo lógico final

## Usuarios y perfiles

- `PAIS(id, nombre, es_sede)`
- `TIPO_DOCUMENTO(id, nombre)`
- `USUARIO(id, nombre_completo, mail, password_hash, pais_documento_id, tipo_documento_id, numero_documento, dirección..., activo, creado_en)`
- `TELEFONO(id, usuario_id, numero)`
- `USUARIO_ROL(usuario_id, rol)`
- `ADMINISTRADOR(usuario_id, pais_id, fecha_asignacion)`
- `FUNCIONARIO(usuario_id, numero_legajo)`
- `USUARIO_GENERAL(usuario_id, fecha_registro, estado_verificacion)`
- `SESION(id, usuario_id, token_hash, creada_en, vence_en, revocada_en)`

La clave candidata del documento es `(pais_documento_id, tipo_documento_id, numero_documento)`.

## Infraestructura y eventos

- `ESTADIO(id, nombre, pais_id, activo)`
- `SECTOR(id, estadio_id, nombre, capacidad_maxima, costo, activo)`
- `EQUIPO(id, nombre)`
- `EVENTO(id, estadio_id, equipo_local_id, equipo_visitante_id, fecha_hora_inicio, fecha_hora_fin, administrador_id, estado)`
- `EVENTO_SECTOR(id, evento_id, sector_id, habilitado)`

`EVENTO_SECTOR` representa el sector concreto habilitado para un evento y es el objeto al cual se asocian entradas y funcionarios.

## Venta y tenencia

- `TASA_COMISION(id, porcentaje, fecha_desde, fecha_hasta)`
- `VENTA(id, usuario_id, fecha, estado, subtotal, monto_comision, monto_total, tasa_comision_id)`
- `ENTRADA(id, codigo_publico, venta_id, evento_sector_id, propietario_actual_id, precio_unitario, estado, creada_en)`

El precio se copia a la entrada para preservar su valor histórico aunque cambie el precio actual del sector.

## Transferencia

- `TRANSFERENCIA(id, entrada_id, usuario_origen_id, usuario_destino_id, fecha_solicitud, fecha_respuesta, estado, pendiente_unica)`

La columna generada `pendiente_unica` permite un índice que impide más de una transferencia pendiente para la misma entrada.

## Seguridad y validación

- `DISPOSITIVO(id, identificador, funcionario_id, activo, creado_en)`
- `ASIGNACION_FUNCIONARIO(id, funcionario_id, evento_sector_id, asignado_en)`
- `TOKEN_QR(id, entrada_id, codigo_hash, generado_en, vence_en, estado)`
- `VALIDACION(id, entrada_id, token_qr_id, funcionario_id, dispositivo_id, codigo_qr_hash_aceptado, fecha_hora)`
- `AUDITORIA(id, usuario_id, accion, entidad, entidad_id, detalle, fecha_hora)`

El token plano se entrega temporalmente al propietario; la base almacena solamente su hash.
