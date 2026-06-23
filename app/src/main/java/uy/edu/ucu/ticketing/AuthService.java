package uy.edu.ucu.ticketing;

import com.sun.net.httpserver.HttpExchange;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.*;

final class AuthService {
    record AuthUser(int id, String name, String email, Set<String> roles) {
        boolean hasRole(String role) { return roles.contains(role); }
    }

    Map<String, Object> login(String email, String password) {
        Map<String, Object> user = Database.one(
                "SELECT id, nombre_completo, mail, password_hash FROM usuario WHERE mail = LOWER(?) AND activo = TRUE",
                email == null ? "" : email.trim()
        ).orElseThrow(() -> new ApiException(401, "Credenciales invalidas"));

        if (!PasswordUtil.verifyPassword(password == null ? "" : password, String.valueOf(user.get("password_hash")))) {
            throw new ApiException(401, "Credenciales invalidas");
        }

        int userId = ((Number) user.get("id")).intValue();
        String rawToken = PasswordUtil.randomToken();
        String tokenHash = PasswordUtil.sha256Hex(rawToken);
        Database.update("INSERT INTO sesion(usuario_id, token_hash, vence_en) VALUES (?, ?, DATE_ADD(NOW(6), INTERVAL 12 HOUR))",
                userId, tokenHash);

        Set<String> roles = loadRoles(userId);
        LinkedHashMap<String, Object> result = new LinkedHashMap<>();
        result.put("token", rawToken);
        result.put("user", Map.of(
                "id", userId,
                "name", user.get("nombre_completo"),
                "email", user.get("mail"),
                "roles", roles
        ));
        return result;
    }

    AuthUser require(HttpExchange exchange) {
        String auth = exchange.getRequestHeaders().getFirst("Authorization");
        if (auth == null || !auth.startsWith("Bearer ")) {
            throw new ApiException(401, "Debe iniciar sesion");
        }
        String rawToken = auth.substring(7).trim();
        if (rawToken.isEmpty()) throw new ApiException(401, "Token invalido");
        String hash = PasswordUtil.sha256Hex(rawToken);

        Map<String, Object> row = Database.one("""
                SELECT u.id, u.nombre_completo, u.mail
                FROM sesion s
                JOIN usuario u ON u.id = s.usuario_id
                WHERE s.token_hash = ? AND s.revocada_en IS NULL AND s.vence_en > NOW(6) AND u.activo = TRUE
                """, hash).orElseThrow(() -> new ApiException(401, "Sesion vencida o invalida"));

        int id = ((Number) row.get("id")).intValue();
        return new AuthUser(id, String.valueOf(row.get("nombre_completo")), String.valueOf(row.get("mail")), loadRoles(id));
    }

    AuthUser requireRole(HttpExchange exchange, String role) {
        AuthUser user = require(exchange);
        if (!user.hasRole(role)) throw new ApiException(403, "No tiene permisos para esta operacion");
        return user;
    }

    void logout(HttpExchange exchange) {
        String auth = exchange.getRequestHeaders().getFirst("Authorization");
        if (auth != null && auth.startsWith("Bearer ")) {
            Database.update("UPDATE sesion SET revocada_en = NOW(6) WHERE token_hash = ? AND revocada_en IS NULL",
                    PasswordUtil.sha256Hex(auth.substring(7).trim()));
        }
    }

    private Set<String> loadRoles(int userId) {
        List<Map<String, Object>> rows = Database.query("SELECT rol FROM usuario_rol WHERE usuario_id = ? ORDER BY rol", userId);
        LinkedHashSet<String> roles = new LinkedHashSet<>();
        for (Map<String, Object> row : rows) roles.add(String.valueOf(row.get("rol")));
        return Collections.unmodifiableSet(roles);
    }
}
