// ============================================================================
// Widgets — Reusable UI Components
// ============================================================================
// All widgets render themselves given a PApplet context.
// Widgets don't own state - they're given data to display.
//
// Usage:
//   ScrollList list = new ScrollList();
//   list.setBounds(x, y, w, h);
//   list.setItems(labels, values);
//   int clicked = list.draw(this);  // returns clicked value or -1
// ============================================================================


// ─────────────────────────────────────────────────────────────────────────────
// SCROLL LIST
// ─────────────────────────────────────────────────────────────────────────────

static class ScrollList {
  int x, y, w, h;

  ArrayList<String> labels = new ArrayList<String>();
  ArrayList<Integer> values = new ArrayList<Integer>();

  float scroll = 0;
  int rowHeight = Config.ROW_HEIGHT;

  void setBounds(int x, int y, int w, int h) {
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
  }

  void clear() {
    labels.clear();
    values.clear();
    scroll = 0;
  }

  void addItem(String label, int value) {
    labels.add(label);
    values.add(value);
  }

  boolean contains(int mx, int my) {
    return mx >= x && mx <= x + w && my >= y && my <= y + h;
  }

  void scroll(float delta) {
    float maxScroll = Math.max(0, labels.size() * rowHeight - h + Config.PAD_S * 2);
    scroll += delta * rowHeight * 2;
    scroll = Math.max(0, Math.min(scroll, maxScroll));
  }

  /**
   * Draw the list and return clicked value, or -1 if no click.
   */
  int draw(PApplet p, int mx, int my, boolean clicked) {
    int result = -1;

    // Background
    p.stroke(Config.STROKE);
    p.fill(Config.BG_WIDGET);
    p.rect(x, y, w, h, Config.RADIUS);

    // Clip to bounds
    p.clip(x, y, w, h);

    int startRow = Math.max(0, (int) (scroll / rowHeight));
    int visibleRows = h / rowHeight + 2;
    int endRow = Math.min(labels.size(), startRow + visibleRows);

    int yOffset = y + Config.PAD_S - (int) (scroll % rowHeight);

    p.textFont(p.createFont(Config.FONT_NAME, Config.FONT_SIZE_M));

    for (int i = startRow; i < endRow; i++) {
      int ry = yOffset + (i - startRow) * rowHeight;
      if (ry + rowHeight < y || ry > y + h) continue;

      boolean hover = (mx >= x && mx <= x + w && my >= ry && my <= ry + rowHeight);

      if (hover) {
        p.noStroke();
        p.fill(Config.BG_HOVER);
        p.rect(x + 2, ry, w - 4, rowHeight, Config.RADIUS);

        if (clicked) {
          result = values.get(i);
        }
      }

      p.fill(Config.FG_DIM);
      p.textAlign(PApplet.LEFT, PApplet.CENTER);
      p.text(labels.get(i), x + Config.PAD_S, ry + rowHeight / 2);
    }

    p.noClip();

    return result;
  }

  /**
   * Return the label at click position, or null.
   */
  String clickedLabel(int mx, int my) {
    if (!contains(mx, my)) return null;

    int localY = my - y - Config.PAD_S + (int) scroll;
    int idx = localY / rowHeight;
    if (idx < 0 || idx >= labels.size()) return null;
    return labels.get(idx);
  }
}


// ─────────────────────────────────────────────────────────────────────────────
// BUTTON
// ─────────────────────────────────────────────────────────────────────────────

static class Button {
  int x, y, w, h;
  String label;
  boolean enabled = true;

  Button(String label) {
    this.label = label;
  }

  void setBounds(int x, int y, int w, int h) {
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
  }

  boolean contains(int mx, int my) {
    return mx >= x && mx <= x + w && my >= y && my <= y + h;
  }

  /**
   * Draw button and return true if clicked.
   */
  boolean draw(PApplet p, int mx, int my, boolean clicked) {
    boolean hover = contains(mx, my) && enabled;
    boolean wasClicked = hover && clicked;

    // Background
    p.stroke(hover ? Config.STROKE_FOCUS : Config.STROKE);
    p.fill(hover ? Config.BG_HOVER : Config.BG_WIDGET);
    p.rect(x, y, w, h, Config.RADIUS);

    // Label
    p.fill(enabled ? (hover ? Config.FG : Config.FG_DIM) : Config.FG_MUTED);
    p.textFont(p.createFont(Config.FONT_NAME, Config.FONT_SIZE_M));
    p.textAlign(PApplet.CENTER, PApplet.CENTER);
    p.text(label, x + w / 2, y + h / 2);

    return wasClicked;
  }
}


// ─────────────────────────────────────────────────────────────────────────────
// HISTOGRAM
// ─────────────────────────────────────────────────────────────────────────────

static class Histogram {
  int x, y, w, h;
  String title;
  String binLabel;
  long[] data;
  int maxBins;

  Histogram(String title, String binLabel, int maxBins) {
    this.title = title;
    this.binLabel = binLabel;
    this.maxBins = maxBins;
  }

  void setBounds(int x, int y, int w, int h) {
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
  }

  void setData(long[] data) {
    this.data = data;
  }

  void draw(PApplet p, int mx, int my) {
    // Background
    p.stroke(Config.STROKE);
    p.fill(Config.BG_WIDGET);
    p.rect(x, y, w, h, Config.RADIUS);

    // Title
    p.fill(Config.FG_DIM);
    p.textFont(p.createFont(Config.FONT_NAME, Config.FONT_SIZE_M));
    p.textAlign(PApplet.LEFT, PApplet.TOP);
    p.text(title, x + Config.PAD_S, y + Config.PAD_S);

    if (data == null) {
      p.fill(Config.FG_MUTED);
      p.text("waiting for data...", x + Config.PAD_S, y + 30);
      return;
    }

    // Find max value (skip bin 0)
    long maxVal = 1;
    int bins = Math.min(data.length, maxBins);
    for (int i = 1; i < bins; i++) {
      if (data[i] > maxVal) maxVal = data[i];
    }

    // Plot area
    int plotX = x + Config.PAD_S;
    int plotY = y + 28;
    int plotW = w - Config.PAD_S * 2;
    int plotH = h - 44;

    // Plot frame
    p.stroke(Config.STROKE);
    p.noFill();
    p.rect(plotX, plotY, plotW, plotH);

    // Bars
    int hoveredBin = -1;
    float barW = Math.max(1, plotW / (float) (bins - 1));

    p.noStroke();
    for (int i = 1; i < bins; i++) {
      float bx = plotX + (i - 1) * (plotW / (float) (bins - 1));
      float v = data[i] / (float) maxVal;
      float bh = v * plotH;

      // Hover detection
      if (mx >= bx && mx <= bx + barW && my >= plotY && my <= plotY + plotH) {
        hoveredBin = i;
        p.fill(Config.FG & 0x20FFFFFF);  // semi-transparent white
        p.rect(bx, plotY, barW, plotH);
      }

      // Bar
      p.fill(Config.ACCENT);
      p.rect(bx, plotY + plotH - bh, barW, bh);
    }

    // Tooltip
    if (hoveredBin != -1) {
      String tip = binLabel + ": " + hoveredBin + " (" + data[hoveredBin] + ")";
      p.textFont(p.createFont(Config.FONT_NAME, Config.FONT_SIZE_S));
      float tw = p.textWidth(tip) + 12;
      int tx = (int) Math.min(Math.max(mx + 10, x + 4), x + w - tw - 4);
      int ty = Math.max(my - 22, y + 20);

      p.stroke(Config.STROKE);
      p.fill(Config.BG_PANEL);
      p.rect(tx, ty, tw, 18, Config.RADIUS);
      p.fill(Config.FG);
      p.textAlign(PApplet.LEFT, PApplet.CENTER);
      p.text(tip, tx + 6, ty + 9);
    }

    // Footer
    p.fill(Config.FG_MUTED);
    p.textFont(p.createFont(Config.FONT_NAME, Config.FONT_SIZE_S));
    p.textAlign(PApplet.LEFT, PApplet.BOTTOM);
    String footer = "bins 1.." + (bins - 1);
    if (data.length > maxBins) footer += " (+overflow)";
    p.text(footer, x + Config.PAD_S, y + h - 4);
  }
}


// ─────────────────────────────────────────────────────────────────────────────
// TOP LIST (for basins/funnels display)
// ─────────────────────────────────────────────────────────────────────────────

static class TopList {
  int x, y, w, h;
  String title;
  TopEntry[] entries;

  TopList(String title) {
    this.title = title;
  }

  void setBounds(int x, int y, int w, int h) {
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
  }

  void setEntries(TopEntry[] entries) {
    this.entries = entries;
  }

  void draw(PApplet p) {
    // Background
    p.stroke(Config.STROKE);
    p.fill(Config.BG_WIDGET);
    p.rect(x, y, w, h, Config.RADIUS);

    // Title
    p.fill(Config.FG_DIM);
    p.textFont(p.createFont(Config.FONT_NAME, Config.FONT_SIZE_M));
    p.textAlign(PApplet.LEFT, PApplet.TOP);
    p.text(title, x + Config.PAD_S, y + Config.PAD_S);

    if (entries == null) {
      p.fill(Config.FG_MUTED);
      p.text("waiting for data...", x + Config.PAD_S, y + 30);
      return;
    }

    // List entries
    int yy = y + 30;
    p.textFont(p.createFont(Config.FONT_NAME, Config.FONT_SIZE_S));
    p.fill(Config.FG_DIM);

    for (int i = 0; i < entries.length && entries[i] != null; i++) {
      String line = (i + 1) + ". " + entries[i].label + "  |  " + formatLong(entries[i].value);
      p.text(line, x + Config.PAD_S, yy);
      yy += 16;
      if (yy > y + h - 12) break;
    }
  }

  /** Format long with thousands separators */
  String formatLong(long n) {
    String s = Long.toString(n);
    StringBuilder out = new StringBuilder();
    int len = s.length();
    for (int i = 0; i < len; i++) {
      out.append(s.charAt(i));
      int rem = len - i - 1;
      if (rem > 0 && rem % 3 == 0) out.append(",");
    }
    return out.toString();
  }
}


// ─────────────────────────────────────────────────────────────────────────────
// NUMBER INPUT
// ─────────────────────────────────────────────────────────────────────────────

static class NumberInput {
  int x, y, w, h;
  String label;
  int value;
  int minVal, maxVal;

  NumberInput(String label, int value, int minVal, int maxVal) {
    this.label = label;
    this.value = value;
    this.minVal = minVal;
    this.maxVal = maxVal;
  }

  void setBounds(int x, int y, int w, int h) {
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
  }

  void setValue(int v) {
    value = Math.max(minVal, Math.min(maxVal, v));
  }

  int getValue() {
    return value;
  }

  /**
   * Draw and handle +/- clicks. Returns true if value changed.
   */
  boolean draw(PApplet p, int mx, int my, boolean clicked) {
    int btnW = 24;
    boolean changed = false;

    // Background
    p.stroke(Config.STROKE);
    p.fill(Config.BG_WIDGET);
    p.rect(x, y, w, h, Config.RADIUS);

    // Label
    p.fill(Config.FG_DIM);
    p.textFont(p.createFont(Config.FONT_NAME, Config.FONT_SIZE_S));
    p.textAlign(PApplet.LEFT, PApplet.CENTER);
    p.text(label, x + Config.PAD_S, y + h / 2);

    // Value display
    int valX = x + w / 2;
    p.fill(Config.FG);
    p.textAlign(PApplet.CENTER, PApplet.CENTER);
    p.text(String.valueOf(value), valX, y + h / 2);

    // Minus button
    int minusX = x + w - btnW * 2 - 4;
    boolean minusHover = mx >= minusX && mx <= minusX + btnW && my >= y && my <= y + h;
    p.fill(minusHover ? Config.BG_HOVER : Config.BG_PANEL);
    p.rect(minusX, y + 2, btnW, h - 4, Config.RADIUS);
    p.fill(Config.FG_DIM);
    p.text("-", minusX + btnW / 2, y + h / 2);

    if (minusHover && clicked && value > minVal) {
      value--;
      changed = true;
    }

    // Plus button
    int plusX = x + w - btnW - 2;
    boolean plusHover = mx >= plusX && mx <= plusX + btnW && my >= y && my <= y + h;
    p.fill(plusHover ? Config.BG_HOVER : Config.BG_PANEL);
    p.rect(plusX, y + 2, btnW, h - 4, Config.RADIUS);
    p.fill(Config.FG_DIM);
    p.text("+", plusX + btnW / 2, y + h / 2);

    if (plusHover && clicked && value < maxVal) {
      value++;
      changed = true;
    }

    return changed;
  }
}
