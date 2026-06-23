package uy.edu.ucu.ticketing;

public final class Main {
    private Main() {}

    public static void main(String[] args) {
        Database.waitUntilReady();
        int port = Integer.parseInt(System.getenv().getOrDefault("PORT", "8080"));
        ApiServer server = new ApiServer(port);
        server.start();
        System.out.println("Ticketing Mundial disponible en http://localhost:" + port);
    }
}
