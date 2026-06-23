package uy.edu.ucu.ticketing;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;

import java.io.*;
import java.math.BigDecimal;
import java.net.InetSocketAddress;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.sql.*;
import java.time.LocalDateTime;
import java.time.format.DateTimeParseException;
import java.util.*;
import java.util.concurrent.Executors;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

final class ApiServer {
    private final HttpServer server;
    private final AuthService auth = new AuthService();
    private final List<Route> routes = new ArrayList<>();

    ApiServer(int port) {
        try {
            server = HttpServer.create(new InetSocketAddress(port), 0);
        } catch (IOException e) {
            throw new IllegalStateException("No se pudo iniciar el servidor", e);
        }
        server.setExecutor(Executors.newVirtualThreadPerTaskExecutor());
        registerRoutes();
        server.createContext("/", this::dispatch);
    }

    void start() { server.start(); }

    private void registerRoutes() {
        route("GET", "/api/health", (x, m) -> ok(x, Map.of("status", "ok")));
        route("POST", "/api/auth/register", this::register);
        route("POST", "/api/auth/login", this::login);
        route("POST", "/api/auth/logout", (x, m) -> { auth.logout(x); ok(x, Map.of("message", "Sesion cerrada")); });
        route("GET", "/api/me", this::me);

        route("GET", "/api/catalogs", this::catalogs);
        route("GET", "/api/events", this::events);
        route("GET", "/api/rankings/events", this::eventRankings);
        route("GET", "/api/rankings/buyers", this::buyerRankings);

        route("POST", "/api/sales", this::createSale);
        route("POST", "/api/sales/(\\d+)/confirm", this::confirmSale);
        route("POST", "/api/sales/(\\d+)/pay", this::paySale);
        route("POST", "/api/sales/(\\d+)/cancel", this::cancelSale);
        route("GET", "/api/me/purchases", this::myPurchases);
        route("GET", "/api/me/tickets", this::myTickets);
        route("GET", "/api/me/transfers", this::myTransfers);

        route("POST", "/api/transfers", this::createTransfer);
        route("POST", "/api/transfers/(\\d+)/accept", this::acceptTransfer);
        route("POST", "/api/transfers/(\\d+)/reject", this::rejectTransfer);
        route("POST", "/api/tickets/(\\d+)/qr", this::generateQr);

        route("GET", "/api/admin/stadiums", this::adminStadiums);
        route("GET", "/api/admin/officials", this::adminOfficials);
        route("GET", "/api/admin/users", this::adminUsers);
        route("POST", "/api/admin/stadiums", this::createStadium);
        route("POST", "/api/admin/stadiums/(\\d+)/sectors", this::createSector);
        route("POST", "/api/admin/events", this::createEvent);
        route("POST", "/api/admin/events/(\\d+)/sectors", this::enableSector);
        route("POST", "/api/admin/events/(\\d+)/finalize", this::finalizeEvent);
        route("POST", "/api/admin/officials/promote", this::promoteOfficial);
        route("POST", "/api/admin/users/(\\d+)/verification", this::verifyUser);
        route("POST", "/api/admin/assignments", this::createAssignment);
        route("POST", "/api/admin/devices", this::createDevice);
        route("GET", "/api/admin/compliance", this::compliance);

        route("GET", "/api/official/assignments", this::officialAssignments);
        route("POST", "/api/validation", this::validateTicket);
    }

    private void dispatch(HttpExchange exchange) {
        try {
            addCommonHeaders(exchange);
            if ("OPTIONS".equalsIgnoreCase(exchange.getRequestMethod())) {
                exchange.sendResponseHeaders(204, -1);
                return;
            }
            String path = exchange.getRequestURI().getPath();
            if (!path.startsWith("/api/")) {
                serveStatic(exchange, path);
                return;
            }
            for (Route route : routes) {
                Matcher matcher = route.pattern.matcher(path);
                if (route.method.equalsIgnoreCase(exchange.getRequestMethod()) && matcher.matches()) {
                    route.handler.handle(exchange, matcher);
                    return;
                }
            }
            json(exchange, 404, Map.of("error", "Ruta no encontrada"));
        } catch (ApiException ex) {
            safeJson(exchange, ex.status, Map.of("error", ex.getMessage()));
        } catch (Exception ex) {
            ex.printStackTrace();
            safeJson(exchange, 500, Map.of("error", "Error interno del servidor"));
        } finally {
            exchange.close();
        }
    }

    private void register(HttpExchange exchange, Matcher ignored) {
        Map<String, Object> body = body(exchange);
        String passwordHash = PasswordUtil.hashPassword(str(body, "password"));
        List<?> phones = list(body, "phones");
        int userId = Database.withConnection(con -> {
            try (CallableStatement cs = con.prepareCall("{CALL sp_registrar_usuario_general(?,?,?,?,?,?,?,?,?,?,?,?,?)}")) {
                cs.setString(1, str(body, "name"));
                cs.setString(2, str(body, "email"));
                cs.setString(3, passwordHash);
                cs.setInt(4, integer(body, "documentCountryId"));
                cs.setInt(5, integer(body, "documentTypeId"));
                cs.setString(6, str(body, "documentNumber"));
                cs.setInt(7, integer(body, "addressCountryId"));
                cs.setString(8, str(body, "locality"));
                cs.setString(9, str(body, "street"));
                cs.setString(10, str(body, "streetNumber"));
                cs.setString(11, str(body, "postalCode"));
                cs.setString(12, Json.stringify(phones));
                cs.registerOutParameter(13, Types.INTEGER);
                cs.execute();
                return cs.getInt(13);
            }
        });
        json(exchange, 201, Map.of("id", userId, "message", "Usuario registrado"));
    }

    private void login(HttpExchange exchange, Matcher ignored) {
        Map<String, Object> body = body(exchange);
        ok(exchange, auth.login(str(body, "email"), str(body, "password")));
    }

    private void me(HttpExchange exchange, Matcher ignored) {
        AuthService.AuthUser user = auth.require(exchange);
        ok(exchange, Map.of("id", user.id(), "name", user.name(), "email", user.email(), "roles", user.roles()));
    }

    private void catalogs(HttpExchange exchange, Matcher ignored) {
        LinkedHashMap<String, Object> result = new LinkedHashMap<>();
        result.put("countries", Database.query("SELECT id, nombre, es_sede FROM pais ORDER BY nombre"));
        result.put("documentTypes", Database.query("SELECT id, nombre FROM tipo_documento ORDER BY nombre"));
        result.put("teams", Database.query("SELECT id, nombre FROM equipo ORDER BY nombre"));
        result.put("stadiums", Database.query("SELECT e.id, e.nombre, e.pais_id, p.nombre AS pais FROM estadio e JOIN pais p ON p.id=e.pais_id WHERE e.activo=TRUE ORDER BY p.nombre,e.nombre"));
        result.put("sectors", Database.query("SELECT s.id, s.estadio_id, s.nombre, s.capacidad_maxima, s.costo FROM sector s WHERE s.activo=TRUE ORDER BY s.estadio_id,s.nombre"));
        result.put("eventSectors", Database.query("""
                SELECT es.id, es.evento_id, es.sector_id, s.nombre AS sector,
                       CONCAT(el.nombre, ' vs ', ev.nombre) AS evento
                FROM evento_sector es
                JOIN sector s ON s.id=es.sector_id
                JOIN evento e ON e.id=es.evento_id
                JOIN equipo el ON el.id=e.equipo_local_id
                JOIN equipo ev ON ev.id=e.equipo_visitante_id
                WHERE es.habilitado=TRUE ORDER BY e.fecha_hora_inicio,s.nombre
                """));
        ok(exchange, result);
    }

    private void events(HttpExchange exchange, Matcher ignored) {
        ok(exchange, Database.query("""
                SELECT evento_id, fecha_hora_inicio, fecha_hora_fin, estadio, pais, equipo_local,
                       equipo_visitante, evento_sector_id, sector, costo, capacidad_maxima,
                       entradas_emitidas, disponibles
                FROM v_eventos_disponibles
                WHERE estado='programado' AND fecha_hora_inicio > NOW() AND disponibles > 0
                ORDER BY fecha_hora_inicio, evento_id, sector
                """));
    }

    private void eventRankings(HttpExchange exchange, Matcher ignored) {
        auth.require(exchange);
        ok(exchange, Database.query("SELECT * FROM v_ranking_eventos ORDER BY posicion, evento_id"));
    }

    private void buyerRankings(HttpExchange exchange, Matcher ignored) {
        auth.require(exchange);
        ok(exchange, Database.query("SELECT * FROM v_ranking_compradores ORDER BY posicion, usuario_id"));
    }

    private void createSale(HttpExchange exchange, Matcher ignored) {
        AuthService.AuthUser user = auth.requireRole(exchange, "USUARIO_GENERAL");
        List<?> items = list(body(exchange), "eventSectorIds");
        int saleId = Database.withConnection(con -> {
            try (CallableStatement cs = con.prepareCall("{CALL sp_realizar_venta(?,?,?)}")) {
                cs.setInt(1, user.id());
                cs.setString(2, Json.stringify(items));
                cs.registerOutParameter(3, Types.INTEGER);
                cs.execute();
                return cs.getInt(3);
            }
        });
        json(exchange, 201, Map.of("saleId", saleId, "message", "Venta creada en estado pendiente"));
    }

    private void confirmSale(HttpExchange exchange, Matcher matcher) {
        AuthService.AuthUser user = auth.requireRole(exchange, "USUARIO_GENERAL");
        callNoOut("{CALL sp_confirmar_venta(?,?)}", integer(matcher.group(1)), user.id());
        ok(exchange, Map.of("message", "Venta confirmada"));
    }

    private void paySale(HttpExchange exchange, Matcher matcher) {
        AuthService.AuthUser user = auth.requireRole(exchange, "USUARIO_GENERAL");
        callNoOut("{CALL sp_pagar_venta(?,?)}", integer(matcher.group(1)), user.id());
        ok(exchange, Map.of("message", "Pago simulado correctamente; venta marcada como paga"));
    }

    private void cancelSale(HttpExchange exchange, Matcher matcher) {
        AuthService.AuthUser user = auth.requireRole(exchange, "USUARIO_GENERAL");
        callNoOut("{CALL sp_cancelar_venta(?,?)}", integer(matcher.group(1)), user.id());
        ok(exchange, Map.of("message", "Venta cancelada y aforo liberado"));
    }

    private void myPurchases(HttpExchange exchange, Matcher ignored) {
        AuthService.AuthUser user = auth.requireRole(exchange, "USUARIO_GENERAL");
        ok(exchange, Database.query("""
                SELECT v.id, v.fecha, v.estado, v.subtotal, v.monto_comision, v.monto_total,
                       tc.porcentaje AS porcentaje_comision, COUNT(en.id) AS cantidad_entradas
                FROM venta v
                JOIN tasa_comision tc ON tc.id=v.tasa_comision_id
                LEFT JOIN entrada en ON en.venta_id=v.id
                WHERE v.usuario_id=?
                GROUP BY v.id,v.fecha,v.estado,v.subtotal,v.monto_comision,v.monto_total,tc.porcentaje
                ORDER BY v.fecha DESC
                """, user.id()));
    }

    private void myTickets(HttpExchange exchange, Matcher ignored) {
        AuthService.AuthUser user = auth.requireRole(exchange, "USUARIO_GENERAL");
        ok(exchange, Database.query("""
                SELECT entrada_id, codigo_publico, estado, precio_unitario, venta_id, estado_venta,
                       evento_id, evento, fecha_hora_inicio, estadio, sector, evento_sector_id,
                       transferencias_aceptadas
                FROM v_entradas_detalle
                WHERE propietario_actual_id=?
                ORDER BY fecha_hora_inicio, entrada_id
                """, user.id()));
    }

    private void myTransfers(HttpExchange exchange, Matcher ignored) {
        AuthService.AuthUser user = auth.requireRole(exchange, "USUARIO_GENERAL");
        ok(exchange, Database.query("""
                SELECT t.id, t.entrada_id, t.fecha_solicitud, t.fecha_respuesta, t.estado,
                       CASE WHEN t.usuario_origen_id=? THEN 'enviada' ELSE 'recibida' END AS direccion,
                       uo.mail AS origen_mail, ud.mail AS destino_mail,
                       CONCAT(el.nombre, ' vs ', ev.nombre) AS evento, s.nombre AS sector
                FROM transferencia t
                JOIN usuario uo ON uo.id=t.usuario_origen_id
                JOIN usuario ud ON ud.id=t.usuario_destino_id
                JOIN entrada en ON en.id=t.entrada_id
                JOIN evento_sector es ON es.id=en.evento_sector_id
                JOIN evento e ON e.id=es.evento_id
                JOIN equipo el ON el.id=e.equipo_local_id
                JOIN equipo ev ON ev.id=e.equipo_visitante_id
                JOIN sector s ON s.id=es.sector_id
                WHERE t.usuario_origen_id=? OR t.usuario_destino_id=?
                ORDER BY t.fecha_solicitud DESC
                """, user.id(), user.id(), user.id()));
    }

    private void createTransfer(HttpExchange exchange, Matcher ignored) {
        AuthService.AuthUser user = auth.requireRole(exchange, "USUARIO_GENERAL");
        Map<String, Object> body = body(exchange);
        int transferId = Database.withConnection(con -> {
            try (CallableStatement cs = con.prepareCall("{CALL sp_transferir_entrada(?,?,?,?)}")) {
                cs.setInt(1, integer(body, "ticketId"));
                cs.setInt(2, user.id());
                cs.setString(3, str(body, "destinationEmail"));
                cs.registerOutParameter(4, Types.INTEGER);
                cs.execute();
                return cs.getInt(4);
            }
        });
        json(exchange, 201, Map.of("transferId", transferId, "message", "Transferencia pendiente de aceptacion"));
    }

    private void acceptTransfer(HttpExchange exchange, Matcher matcher) {
        AuthService.AuthUser user = auth.requireRole(exchange, "USUARIO_GENERAL");
        callNoOut("{CALL sp_aceptar_transferencia(?,?)}", integer(matcher.group(1)), user.id());
        ok(exchange, Map.of("message", "Transferencia aceptada"));
    }

    private void rejectTransfer(HttpExchange exchange, Matcher matcher) {
        AuthService.AuthUser user = auth.requireRole(exchange, "USUARIO_GENERAL");
        callNoOut("{CALL sp_rechazar_transferencia(?,?)}", integer(matcher.group(1)), user.id());
        ok(exchange, Map.of("message", "Transferencia rechazada"));
    }

    private void generateQr(HttpExchange exchange, Matcher matcher) {
        AuthService.AuthUser user = auth.requireRole(exchange, "USUARIO_GENERAL");
        String token = Database.withConnection(con -> {
            try (CallableStatement cs = con.prepareCall("{CALL sp_generar_token_qr(?,?,?)}")) {
                cs.setInt(1, integer(matcher.group(1)));
                cs.setInt(2, user.id());
                cs.registerOutParameter(3, Types.VARCHAR);
                cs.execute();
                return cs.getString(3);
            }
        });
        ok(exchange, Map.of("token", token, "expiresInSeconds", 30));
    }

    private void adminStadiums(HttpExchange exchange, Matcher ignored) {
        AuthService.AuthUser admin = auth.requireRole(exchange, "ADMINISTRADOR");
        ok(exchange, Database.query("""
                SELECT est.id, est.nombre, est.pais_id, p.nombre AS pais
                FROM estadio est JOIN pais p ON p.id=est.pais_id
                JOIN administrador a ON a.pais_id=est.pais_id
                WHERE a.usuario_id=? AND est.activo=TRUE ORDER BY est.nombre
                """, admin.id()));
    }

    private void adminOfficials(HttpExchange exchange, Matcher ignored) {
        auth.requireRole(exchange, "ADMINISTRADOR");
        ok(exchange, Database.query("""
                SELECT f.usuario_id AS id, u.nombre_completo, u.mail, f.numero_legajo
                FROM funcionario f JOIN usuario u ON u.id=f.usuario_id
                WHERE u.activo=TRUE ORDER BY u.nombre_completo
                """));
    }

    private void adminUsers(HttpExchange exchange, Matcher ignored) {
        auth.requireRole(exchange, "ADMINISTRADOR");
        ok(exchange, Database.query("""
                SELECT u.id, u.nombre_completo, u.mail, ug.fecha_registro, ug.estado_verificacion
                FROM usuario_general ug JOIN usuario u ON u.id=ug.usuario_id
                WHERE u.activo=TRUE ORDER BY u.nombre_completo
                """));
    }

    private void createStadium(HttpExchange exchange, Matcher ignored) {
        AuthService.AuthUser admin = auth.requireRole(exchange, "ADMINISTRADOR");
        Map<String, Object> body = body(exchange);
        int id = callOutInt("{CALL sp_crear_estadio(?,?,?,?)}", 4,
                admin.id(), str(body, "name"), integer(body, "countryId"));
        json(exchange, 201, Map.of("id", id, "message", "Estadio creado"));
    }

    private void createSector(HttpExchange exchange, Matcher matcher) {
        AuthService.AuthUser admin = auth.requireRole(exchange, "ADMINISTRADOR");
        Map<String, Object> body = body(exchange);
        int id = Database.withConnection(con -> {
            try (CallableStatement cs = con.prepareCall("{CALL sp_crear_sector(?,?,?,?,?,?)}")) {
                cs.setInt(1, admin.id());
                cs.setInt(2, integer(matcher.group(1)));
                cs.setString(3, str(body, "name"));
                cs.setInt(4, integer(body, "capacity"));
                cs.setBigDecimal(5, decimal(body, "cost"));
                cs.registerOutParameter(6, Types.INTEGER);
                cs.execute();
                return cs.getInt(6);
            }
        });
        json(exchange, 201, Map.of("id", id, "message", "Sector creado"));
    }

    private void createEvent(HttpExchange exchange, Matcher ignored) {
        AuthService.AuthUser admin = auth.requireRole(exchange, "ADMINISTRADOR");
        Map<String, Object> body = body(exchange);
        Timestamp start = timestamp(str(body, "start"));
        Timestamp end = timestamp(str(body, "end"));
        int id = Database.withConnection(con -> {
            try (CallableStatement cs = con.prepareCall("{CALL sp_crear_evento(?,?,?,?,?,?,?)}")) {
                cs.setInt(1, admin.id());
                cs.setInt(2, integer(body, "stadiumId"));
                cs.setInt(3, integer(body, "localTeamId"));
                cs.setInt(4, integer(body, "visitorTeamId"));
                cs.setTimestamp(5, start);
                cs.setTimestamp(6, end);
                cs.registerOutParameter(7, Types.INTEGER);
                cs.execute();
                return cs.getInt(7);
            }
        });
        json(exchange, 201, Map.of("id", id, "message", "Evento creado"));
    }

    private void enableSector(HttpExchange exchange, Matcher matcher) {
        AuthService.AuthUser admin = auth.requireRole(exchange, "ADMINISTRADOR");
        Map<String, Object> body = body(exchange);
        int id = callOutInt("{CALL sp_habilitar_sector(?,?,?,?)}", 4,
                admin.id(), integer(matcher.group(1)), integer(body, "sectorId"));
        json(exchange, 201, Map.of("id", id, "message", "Sector habilitado para el evento"));
    }

    private void finalizeEvent(HttpExchange exchange, Matcher matcher) {
        AuthService.AuthUser admin = auth.requireRole(exchange, "ADMINISTRADOR");
        callNoOut("{CALL sp_finalizar_evento(?,?)}", admin.id(), integer(matcher.group(1)));
        ok(exchange, Map.of("message", "Evento finalizado; todos los sectores asignados registran validaciones"));
    }

    private void promoteOfficial(HttpExchange exchange, Matcher ignored) {
        AuthService.AuthUser admin = auth.requireRole(exchange, "ADMINISTRADOR");
        Map<String, Object> body = body(exchange);
        callNoOut("{CALL sp_convertir_funcionario(?,?,?)}", admin.id(), integer(body, "userId"), str(body, "employeeNumber"));
        ok(exchange, Map.of("message", "Rol de funcionario asignado"));
    }

    private void verifyUser(HttpExchange exchange, Matcher matcher) {
        AuthService.AuthUser admin = auth.requireRole(exchange, "ADMINISTRADOR");
        Map<String, Object> body = body(exchange);
        callNoOut("{CALL sp_actualizar_verificacion_usuario(?,?,?)}",
                admin.id(), integer(matcher.group(1)), str(body, "status"));
        ok(exchange, Map.of("message", "Estado de verificacion actualizado"));
    }

    private void createAssignment(HttpExchange exchange, Matcher ignored) {
        AuthService.AuthUser admin = auth.requireRole(exchange, "ADMINISTRADOR");
        Map<String, Object> body = body(exchange);
        callNoOut("{CALL sp_asignar_funcionario(?,?,?)}", admin.id(), integer(body, "officialId"), integer(body, "eventSectorId"));
        json(exchange, 201, Map.of("message", "Funcionario asignado al sector del evento"));
    }

    private void createDevice(HttpExchange exchange, Matcher ignored) {
        AuthService.AuthUser admin = auth.requireRole(exchange, "ADMINISTRADOR");
        Map<String, Object> body = body(exchange);
        int id = callOutInt("{CALL sp_registrar_dispositivo(?,?,?,?)}", 4,
                admin.id(), integer(body, "officialId"), str(body, "identifier"));
        json(exchange, 201, Map.of("id", id, "message", "Dispositivo registrado"));
    }

    private void compliance(HttpExchange exchange, Matcher ignored) {
        auth.requireRole(exchange, "ADMINISTRADOR");
        String eventId = query(exchange.getRequestURI()).get("eventId");
        if (eventId == null || eventId.isBlank()) {
            ok(exchange, Database.query("SELECT * FROM v_cumplimiento_funcionario_sector ORDER BY evento_id, funcionario_id, sector"));
        } else {
            ok(exchange, Database.query("SELECT * FROM v_cumplimiento_funcionario_sector WHERE evento_id=? ORDER BY funcionario_id, sector", integer(eventId)));
        }
    }

    private void officialAssignments(HttpExchange exchange, Matcher ignored) {
        AuthService.AuthUser official = auth.requireRole(exchange, "FUNCIONARIO");
        ok(exchange, Database.query("""
                SELECT af.id, es.id AS evento_sector_id, e.id AS evento_id,
                       CONCAT(el.nombre, ' vs ', ev.nombre) AS evento,
                       e.fecha_hora_inicio, est.nombre AS estadio, s.nombre AS sector,
                       COALESCE(c.validaciones_realizadas,0) AS validaciones_realizadas,
                       COALESCE(c.estado_cumplimiento,'pendiente') AS estado_cumplimiento
                FROM asignacion_funcionario af
                JOIN evento_sector es ON es.id=af.evento_sector_id
                JOIN evento e ON e.id=es.evento_id
                JOIN equipo el ON el.id=e.equipo_local_id
                JOIN equipo ev ON ev.id=e.equipo_visitante_id
                JOIN estadio est ON est.id=e.estadio_id
                JOIN sector s ON s.id=es.sector_id
                LEFT JOIN v_cumplimiento_funcionario_sector c
                  ON c.funcionario_id=af.funcionario_id AND c.evento_sector_id=af.evento_sector_id
                WHERE af.funcionario_id=? ORDER BY e.fecha_hora_inicio,s.nombre
                """, official.id()));
    }

    private void validateTicket(HttpExchange exchange, Matcher ignored) {
        AuthService.AuthUser official = auth.requireRole(exchange, "FUNCIONARIO");
        Map<String, Object> body = body(exchange);
        long validationId = Database.withConnection(con -> {
            try (CallableStatement cs = con.prepareCall("{CALL sp_validar_entrada(?,?,?,?)}")) {
                cs.setString(1, str(body, "token"));
                cs.setInt(2, official.id());
                cs.setString(3, str(body, "deviceIdentifier"));
                cs.registerOutParameter(4, Types.BIGINT);
                cs.execute();
                return cs.getLong(4);
            }
        });
        ok(exchange, Map.of("validationId", validationId, "message", "Entrada validada y consumida de forma irreversible"));
    }

    private void callNoOut(String sql, Object... args) {
        Database.withConnection(con -> {
            try (CallableStatement cs = con.prepareCall(sql)) {
                Database.bind(cs, args);
                cs.execute();
                return null;
            }
        });
    }

    private int callOutInt(String sql, int outIndex, Object... args) {
        return Database.withConnection(con -> {
            try (CallableStatement cs = con.prepareCall(sql)) {
                for (int i = 0; i < args.length; i++) cs.setObject(i + 1, args[i]);
                cs.registerOutParameter(outIndex, Types.INTEGER);
                cs.execute();
                return cs.getInt(outIndex);
            }
        });
    }

    private void route(String method, String regex, Handler handler) {
        routes.add(new Route(method, Pattern.compile("^" + regex + "$"), handler));
    }

    private static Map<String, Object> body(HttpExchange exchange) {
        try {
            return Json.object(new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8));
        } catch (IOException e) {
            throw new ApiException(400, "No se pudo leer la solicitud");
        }
    }

    private static String str(Map<String, Object> body, String key) {
        Object value = body.get(key);
        if (value == null || String.valueOf(value).isBlank()) throw new ApiException(400, "Falta el campo " + key);
        return String.valueOf(value).trim();
    }

    @SuppressWarnings("unchecked")
    private static List<?> list(Map<String, Object> body, String key) {
        Object value = body.get(key);
        if (!(value instanceof List<?> list)) throw new ApiException(400, "El campo " + key + " debe ser una lista");
        return list;
    }

    private static int integer(Map<String, Object> body, String key) {
        Object value = body.get(key);
        if (value instanceof Number n) return n.intValue();
        return integer(str(body, key));
    }

    private static int integer(String value) {
        try { return Integer.parseInt(value); }
        catch (NumberFormatException ex) { throw new ApiException(400, "Numero invalido: " + value); }
    }

    private static BigDecimal decimal(Map<String, Object> body, String key) {
        Object value = body.get(key);
        try { return value instanceof BigDecimal d ? d : new BigDecimal(String.valueOf(value)); }
        catch (Exception ex) { throw new ApiException(400, "Importe invalido en " + key); }
    }

    private static Timestamp timestamp(String value) {
        try {
            return Timestamp.valueOf(LocalDateTime.parse(value));
        } catch (DateTimeParseException ex) {
            try { return Timestamp.valueOf(value.replace('T', ' ')); }
            catch (IllegalArgumentException ignored) { throw new ApiException(400, "Fecha invalida. Use YYYY-MM-DDTHH:MM:SS"); }
        }
    }

    private static Map<String, String> query(URI uri) {
        LinkedHashMap<String, String> result = new LinkedHashMap<>();
        String raw = uri.getRawQuery();
        if (raw == null || raw.isBlank()) return result;
        for (String item : raw.split("&")) {
            String[] pair = item.split("=", 2);
            result.put(decode(pair[0]), pair.length == 2 ? decode(pair[1]) : "");
        }
        return result;
    }

    private static String decode(String value) {
        return java.net.URLDecoder.decode(value, StandardCharsets.UTF_8);
    }

    private static void ok(HttpExchange exchange, Object data) { json(exchange, 200, data); }

    private static void json(HttpExchange exchange, int status, Object data) {
        byte[] bytes = Json.stringify(data).getBytes(StandardCharsets.UTF_8);
        exchange.getResponseHeaders().set("Content-Type", "application/json; charset=utf-8");
        try {
            exchange.sendResponseHeaders(status, bytes.length);
            exchange.getResponseBody().write(bytes);
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }

    private static void safeJson(HttpExchange exchange, int status, Object data) {
        try { json(exchange, status, data); } catch (Exception ignored) {}
    }

    private static void addCommonHeaders(HttpExchange exchange) {
        exchange.getResponseHeaders().set("Access-Control-Allow-Origin", "*");
        exchange.getResponseHeaders().set("Access-Control-Allow-Headers", "Content-Type, Authorization");
        exchange.getResponseHeaders().set("Access-Control-Allow-Methods", "GET, POST, PUT, DELETE, OPTIONS");
        exchange.getResponseHeaders().set("Cache-Control", "no-store");
    }

    private static void serveStatic(HttpExchange exchange, String path) {
        String resource = path.equals("/") ? "/public/index.html" : "/public" + path;
        if (resource.contains("..")) throw new ApiException(400, "Ruta invalida");
        try (InputStream in = ApiServer.class.getResourceAsStream(resource)) {
            if (in == null) {
                json(exchange, 404, Map.of("error", "Recurso no encontrado"));
                return;
            }
            byte[] bytes = in.readAllBytes();
            exchange.getResponseHeaders().set("Content-Type", contentType(resource));
            exchange.sendResponseHeaders(200, bytes.length);
            exchange.getResponseBody().write(bytes);
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }

    private static String contentType(String path) {
        if (path.endsWith(".html")) return "text/html; charset=utf-8";
        if (path.endsWith(".js")) return "application/javascript; charset=utf-8";
        if (path.endsWith(".css")) return "text/css; charset=utf-8";
        if (path.endsWith(".svg")) return "image/svg+xml";
        return "application/octet-stream";
    }

    private record Route(String method, Pattern pattern, Handler handler) {}
    @FunctionalInterface private interface Handler { void handle(HttpExchange exchange, Matcher matcher); }
}
