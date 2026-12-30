package orbit;

import java.awt.Dimension;

/** The only two sizes of a card. Both have the same width, so cards line up in columns. */
enum WidgetSize {
    WIDE(168), SQUARE(320);

    static final int WIDTH=320;
    final int height;
    WidgetSize(int height){this.height=height;}
    Dimension size(){return new Dimension(WIDTH,height);}
}
