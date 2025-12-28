// ============================================================================
// BaseViz — Base Class for Visualization Modules
// ============================================================================
// Every visualization in lifeSpace extends this class.
// Visualizations are self-contained rendering units that can be:
// - Embedded in windows
// - Displayed as standalone windows
//
// To create a new visualization:
// 1. Extend BaseViz
// 2. Override vizName(), preferredWidth(), preferredHeight()
// 3. Override drawViz() for your rendering
// 4. Optionally override onMousePressed(), onKeyPressed(), etc.
//
// Visualizations receive a bounding box and render within it.
// They don't manage their own window - that's BaseApplet's job.
// ============================================================================

static abstract class BaseViz {

  // ─────────────────────────────────────────────────────────────────────────
  // BOUNDS
  // ─────────────────────────────────────────────────────────────────────────
  protected int x, y, w, h;

  // ─────────────────────────────────────────────────────────────────────────
  // ABSTRACT METHODS
  // ─────────────────────────────────────────────────────────────────────────

  /** Human-readable name for this visualization */
  abstract String vizName();

  /** Preferred width (hint for window sizing) */
  abstract int preferredWidth();

  /** Preferred height (hint for window sizing) */
  abstract int preferredHeight();

  /** Draw the visualization within bounds (x, y, w, h) */
  abstract void drawViz(PApplet p);

  // ─────────────────────────────────────────────────────────────────────────
  // BOUNDS MANAGEMENT
  // ─────────────────────────────────────────────────────────────────────────

  void setBounds(int x, int y, int w, int h) {
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
  }

  int getX() { return x; }
  int getY() { return y; }
  int getWidth() { return w; }
  int getHeight() { return h; }

  // ─────────────────────────────────────────────────────────────────────────
  // OPTIONAL OVERRIDES
  // ─────────────────────────────────────────────────────────────────────────

  /** Called when viz is first attached or bounds change */
  void onResize() {}

  /** Handle mouse press within viz bounds (coordinates are viz-relative) */
  void onMousePressed(int mx, int my) {}

  /** Handle mouse release */
  void onMouseReleased(int mx, int my) {}

  /** Handle mouse drag */
  void onMouseDragged(int mx, int my) {}

  /** Handle scroll wheel */
  void onMouseWheel(float delta) {}

  /** Handle key press */
  void onKeyPressed(char key, int keyCode) {}

  /** Called each frame before draw (for animations, updates) */
  void update() {}

  // ─────────────────────────────────────────────────────────────────────────
  // UTILITY
  // ─────────────────────────────────────────────────────────────────────────

  /** Check if point is within viz bounds */
  boolean contains(int px, int py) {
    return px >= x && px <= x + w && py >= y && py <= y + h;
  }

  /** Convert screen X to viz-relative X */
  int localX(int screenX) {
    return screenX - x;
  }

  /** Convert screen Y to viz-relative Y */
  int localY(int screenY) {
    return screenY - y;
  }
}


// ─────────────────────────────────────────────────────────────────────────────
// VizWindow — Wrapper to display a BaseViz as a standalone window
// ─────────────────────────────────────────────────────────────────────────────

class VizWindow extends BaseApplet {
  BaseViz viz;

  VizWindow(BaseViz viz) {
    this.viz = viz;
  }

  String windowTitle() {
    return viz.vizName();
  }

  int windowWidth() {
    return viz.preferredWidth();
  }

  int windowHeight() {
    return viz.preferredHeight() + Config.CHROME_HEIGHT;
  }

  void onSetup() {
    viz.setBounds(0, 0, width, contentHeight());
    viz.onResize();
  }

  void drawContent() {
    viz.update();
    viz.drawViz(this);
  }

  void onMousePressed(int mx, int my) {
    if (viz.contains(mx, my)) {
      viz.onMousePressed(viz.localX(mx), viz.localY(my));
    }
  }

  void onMouseReleased(int mx, int my) {
    viz.onMouseReleased(viz.localX(mx), viz.localY(my));
  }

  void onMouseWheel(float delta) {
    viz.onMouseWheel(delta);
  }

  void onKeyPressed(char key, int keyCode) {
    viz.onKeyPressed(key, keyCode);
  }
}
