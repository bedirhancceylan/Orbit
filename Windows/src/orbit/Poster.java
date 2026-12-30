package orbit;

import java.time.*;

/** Shared catalogue timestamp. Previews never read the device clock. */
final class Poster {
    private Poster() {}
    static final ZonedDateTime NOW=ZonedDateTime.of(LocalDateTime.of(2026,12,29,14,5,20),ZoneId.of("Europe/Istanbul"));
}
