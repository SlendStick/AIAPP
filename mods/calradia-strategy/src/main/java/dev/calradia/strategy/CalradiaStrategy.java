package dev.calradia.strategy;

import net.fabricmc.api.ModInitializer;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

public class CalradiaStrategy implements ModInitializer {
    public static final String MOD_ID = "calradia-strategy";
    public static final Logger LOGGER = LoggerFactory.getLogger(MOD_ID);

    @Override
    public void onInitialize() {
        LOGGER.info("Calradia Strategy загружен. Стратегическая карта пока в разработке.");
    }
}
