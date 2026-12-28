package dev.calradia.strategy;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Модель стратегической карты без зависимостей от Minecraft.
 * Поселения — узлы графа, дороги — рёбра, лорды — армии, которые ходят по дорогам.
 * Этот класс можно тестировать обычным JUnit без запуска игры.
 */
public final class StrategicMap {
    public record Settlement(String name, int x, int z) {}

    public static final class Lord {
        public final String name;
        public String location;
        public String destination;
        public int daysToArrive;

        public Lord(String name, String location) {
            this.name = name;
            this.location = location;
        }
    }

    private final Map<String, Settlement> settlements = new HashMap<>();
    private final Map<String, List<String>> roads = new HashMap<>();
    private final List<Lord> lords = new ArrayList<>();

    public void addSettlement(Settlement s) {
        settlements.put(s.name(), s);
        roads.computeIfAbsent(s.name(), k -> new ArrayList<>());
    }

    public void addRoad(String a, String b) {
        if (!settlements.containsKey(a) || !settlements.containsKey(b)) {
            throw new IllegalArgumentException("Неизвестное поселение: " + a + " или " + b);
        }
        roads.get(a).add(b);
        roads.get(b).add(a);
    }

    public List<String> neighbours(String name) {
        return List.copyOf(roads.getOrDefault(name, List.of()));
    }

    public Lord addLord(String name, String start) {
        if (!settlements.containsKey(start)) {
            throw new IllegalArgumentException("Нет поселения " + start);
        }
        Lord lord = new Lord(name, start);
        lords.add(lord);
        return lord;
    }

    /** Отправляет лорда в соседнее поселение; расстояние считается в днях по евклидовой метрике. */
    public void march(Lord lord, String destination) {
        if (!roads.getOrDefault(lord.location, List.of()).contains(destination)) {
            throw new IllegalArgumentException(lord.location + " не соединён с " + destination);
        }
        Settlement from = settlements.get(lord.location);
        Settlement to = settlements.get(destination);
        double dist = Math.hypot(to.x() - from.x(), to.z() - from.z());
        lord.destination = destination;
        lord.daysToArrive = Math.max(1, (int) Math.ceil(dist / 100.0));
    }

    /** Один игровой день: лорды продвигаются, прибывшие становятся в пункте назначения. */
    public void tick() {
        for (Lord lord : lords) {
            if (lord.destination == null) continue;
            lord.daysToArrive--;
            if (lord.daysToArrive <= 0) {
                lord.location = lord.destination;
                lord.destination = null;
            }
        }
    }

    public List<Lord> lords() {
        return List.copyOf(lords);
    }
}
