// ============================================================================
// Config — Global Constants & Settings
// ============================================================================
// All magic numbers, colors, and tunable values live here.
// Change once, applies everywhere.
// ============================================================================

static class Config {

  // ─────────────────────────────────────────────────────────────────────────
  // GRID BOUNDS
  // ─────────────────────────────────────────────────────────────────────────
  static final int MIN_GRID = 2;
  static final int MAX_GRID = 5;   // MVP cap (5×5 = 33M states)

  // ─────────────────────────────────────────────────────────────────────────
  // COLORS — The Palette
  // ─────────────────────────────────────────────────────────────────────────
  // Philosophy: black canvas, white/gray UI, accent colors for meaning

  static final int BG             = 0xFF000000;  // pure black
  static final int BG_PANEL       = 0xFF0A0A0A;  // panel background
  static final int BG_WIDGET      = 0xFF141414;  // widget background
  static final int BG_HOVER       = 0xFF1E1E1E;  // hover state

  static final int FG             = 0xFFFFFFFF;  // pure white
  static final int FG_DIM         = 0xFFAAAAAA;  // dimmed text
  static final int FG_MUTED       = 0xFF666666;  // muted/disabled

  static final int STROKE         = 0xFF333333;  // subtle borders
  static final int STROKE_FOCUS   = 0xFF555555;  // focused element

  static final int ACCENT         = 0xFF8CB4FF;  // primary accent (soft blue)
  static final int ACCENT_WARN    = 0xFFFFB86C;  // warning (amber)
  static final int ACCENT_OK      = 0xFF50FA7B;  // success (green)
  static final int ACCENT_ERR     = 0xFFFF5555;  // error (red)

  static final int CELL_ALIVE     = 0xFFFFFFFF;  // alive cell
  static final int CELL_DEAD      = 0xFF0A0A0A;  // dead cell
  static final int CELL_GRID      = 0xFF222222;  // grid lines

  // ─────────────────────────────────────────────────────────────────────────
  // TYPOGRAPHY
  // ─────────────────────────────────────────────────────────────────────────
  static final String FONT_NAME   = "Monospaced";  // system monospace
  static final int FONT_SIZE_S    = 10;
  static final int FONT_SIZE_M    = 12;
  static final int FONT_SIZE_L    = 14;
  static final int FONT_SIZE_XL   = 18;

  // ─────────────────────────────────────────────────────────────────────────
  // LAYOUT
  // ─────────────────────────────────────────────────────────────────────────
  static final int PAD            = 12;           // standard padding
  static final int PAD_S          = 6;            // tight padding
  static final int RADIUS         = 4;            // corner radius
  static final int ROW_HEIGHT     = 20;           // list row height

  // ─────────────────────────────────────────────────────────────────────────
  // WINDOWS
  // ─────────────────────────────────────────────────────────────────────────
  static final int CHROME_HEIGHT  = 24;           // custom title bar height
  static final int BTN_SIZE       = 16;           // title bar button size

  // ─────────────────────────────────────────────────────────────────────────
  // ANALYSIS
  // ─────────────────────────────────────────────────────────────────────────
  static final int LOOP_HIST_MAX    = 256;        // cycle length buckets
  static final int BRANCH_HIST_MAX  = 512;        // branch depth buckets
  static final int TOP_LIST_SIZE    = 100;        // top N entries

  // ─────────────────────────────────────────────────────────────────────────
  // PATHS
  // ─────────────────────────────────────────────────────────────────────────
  static String dataPath() {
    return "data/";  // relative to sketch
  }
}
