# Matriz de trazabilidad de requisitos

| Requisito de la letra | Implementación |
|---|---|
| Usuario identificado por mail | `usuario.uq_usuario_mail` |
| Documento compuesto por país, tipo y número | Restricción `uq_usuario_documento` sobre los tres campos |
| Dirección compuesta | Columnas de dirección en `usuario` |
| Múltiples teléfonos | Tabla `telefono` 1:N |
| Roles administrador, funcionario y usuario general | `usuario_rol` y tablas de perfil con atributos particulares |
| Administrador restringido a país sede | Procedimientos administrativos y triggers de `evento` comparan el país del administrador con el estadio |
| Fecha de asignación del administrador | `administrador.fecha_asignacion` |
| Número de legajo del funcionario | `funcionario.numero_legajo` único |
| Fecha de registro y verificación del usuario general | `usuario_general` |
| Estadios y sectores | Tablas `estadio` y `sector` |
| Capacidad máxima como límite duro | `sp_realizar_venta` bloquea `evento_sector` y controla aforo dentro de una transacción |
| Precio por sector | `sector.costo`; cada entrada copia `precio_unitario` para preservar el histórico |
| Evento con equipos, estadio y horario exacto | `evento` con inicio y fin, local y visitante |
| Impedir superposición real | Triggers con comparación de intervalos `[inicio, fin)` |
| Administrador da de alta evento | `evento.administrador_id` y `sp_crear_evento` |
| Sectores habilitados por evento | `evento_sector`; trigger garantiza que pertenecen al estadio del evento |
| Venta con múltiples entradas | `sp_realizar_venta` recibe un arreglo JSON de evento-sectores |
| Máximo cinco entradas por venta | Validación en `sp_realizar_venta` |
| Identificador individual de entrada | PK y `codigo_publico` UUID único |
| Comprador como propietario inicial | Inserción en `entrada.propietario_actual_id` |
| Estados de venta | Pendiente → confirmada → paga mediante procedimientos y API; cancelación no paga libera el aforo |
| Comisión del 5% variable en el tiempo | `tasa_comision`, precio histórico en `venta` y triggers anti-superposición de vigencias |
| Transferencia con aceptación | Procedimientos solicitar, aceptar y rechazar |
| Cambio de propietario al aceptar | Se realiza de forma atómica en `sp_aceptar_transferencia` |
| Historial de cadena de custodia | `transferencia` conserva origen, destino, solicitud, respuesta y estado |
| Máximo tres transferencias | Control transaccional antes de solicitar y aceptar |
| Una sola transferencia pendiente | Índice único mediante columna generada `pendiente_unica` |
| QR dinámico cada 30 segundos | `sp_generar_token_qr`: invalida el anterior, genera token aleatorio y almacena solo su hash con vencimiento |
| Dispositivo autorizado ligado a funcionario | `dispositivo` con identificador único, funcionario y estado activo |
| Validar QR activo | `sp_validar_entrada` verifica hash, vigencia, estado y venta paga |
| Guardar código aceptado y funcionario | `validacion` guarda hash, token, funcionario, dispositivo y hora |
| Consumir irreversiblemente la entrada | Estado `consumida`, trigger que impide reactivarla y validación única por entrada |
| Funcionario asignado al sector | `asignacion_funcionario` referencia directamente `evento_sector`; la validación lo exige |
| Comprobar trabajo en todos los sectores asignados | Vista `v_cumplimiento_funcionario_sector`; `sp_finalizar_evento` rechaza el cierre si falta una validación |
| Registrar usuario desde aplicación | Endpoint y formulario de registro |
| Comprar, transferir y validar | API REST e interfaz web |
| Listar compras del usuario | `/api/me/purchases` |
| Listar transferencias del usuario | `/api/me/transfers` |
| Listar entradas actualmente asignadas | `/api/me/tickets` |
| Eventos con más entradas | `v_ranking_eventos` y pantalla Rankings |
| Mayores compradores | `v_ranking_compradores` y pantalla Rankings |
| Multiusuario | Servidor HTTP con sesiones y transacciones InnoDB |
| SQL en Linux | MySQL 8.4 dentro de contenedor Linux |
| Cliente/servidor | Navegador → servidor Java → MySQL |
| Java o .NET | Java 21 |
| Docker opcional | `docker-compose.yml` y `Dockerfile` |
| Índices opcionales | Índices para eventos, entradas, ventas, transferencias, tokens y sesiones |
| Reportes opcionales | Rankings y cumplimiento por sector |

## Alcance del QR

La lógica completa del QR dinámico está implementada como token seguro con vigencia de 30 segundos. La captura mediante cámara y la representación gráfica del token como matriz QR no son necesarias para demostrar la integridad de la base y estaban indicadas como opcionales en la letra. El funcionario puede pegar el token en la pantalla de validación o usar el script automatizado.
