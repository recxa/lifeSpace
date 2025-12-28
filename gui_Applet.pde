// ============================================================================
// BaseApplet — Base Class for All Windows
// ============================================================================
// Every window in lifeSpace extends this class.
// Provides:
// - Borderless window setup
// - Custom chrome (title bar with close/minimize/fullscreen)
// - Consistent styling
// - Lifecycle hooks
//
// To create a new window:
// 1. Extend BaseApplet
// 2. Override windowTitle(), windowWidth(), windowHeight()
// 3. Override drawContent() for your window's content
// 4. Optionally override onMousePressed(), onKeyPressed(), etc.
// ============================================================================

abstract class BaseApplet extends PApplet {

  // ─────────────────────────────────────────────────────────────────────────
  // WINDOW STATE
  // ─────────────────────────────────────────────────────────────────────────
  protected boolean closeRequested = false;
  protected boolean isDragging = false;
  protected int dragOffsetX, dragOffsetY;

  // Cached fonts (created once per window)
  protected PFont fontSmall;
  protected PFont fontMedium;
  protected PFont fontLarge;

  // ─────────────────────────────────────────────────────────────────────────
  // ABSTRACT METHODS — Subclasses must implement
  // ─────────────────────────────────────────────────────────────────────────

  /** Window title shown in custom chrome */
  abstract String windowTitle();

  /** Window width */
  abstract int windowWidth();

  /** Window height */
  abstract int windowHeight();

  /** Draw your window content here. Origin is below chrome. */
  abstract void drawContent();

  // ─────────────────────────────────────────────────────────────────────────
  // OPTIONAL OVERRIDES
  // ─────────────────────────────────────────────────────────────────────────

  /** Called once after window setup, before first draw */
  void onSetup() {}

  /** Handle mouse press (coordinates relative to content area) */
  void onMousePressed(int mx, int my) {}

  /** Handle mouse release */
  void onMouseReleased(int mx, int my) {}

  /** Handle key press */
  void onKeyPressed(char key, int keyCode) {}

  /** Handle scroll wheel */
  void onMouseWheel(float delta) {}

  // ─────────────────────────────────────────────────────────────────────────
  // PROCESSING LIFECYCLE
  // ─────────────────────────────────────────────────────────────────────────

  public void settings() {
    size(windowWidth(), windowHeight());
  }

  public void setup() {
    // Attempt borderless (Processing 4+ on some platforms)
    // Note: true borderless requires platform-specific tricks
    getSurface().setTitle(windowTitle());
    getSurface().setResizable(false);

    // Cache fonts
    fontSmall  = createFont(Config.FONT_NAME, Config.FONT_SIZE_S);
    fontMedium = createFont(Config.FONT_NAME, Config.FONT_SIZE_M);
    fontLarge  = createFont(Config.FONT_NAME, Config.FONT_SIZE_L);

    // Subclass setup
    onSetup();
  }

  public void draw() {
    // Check for close request
    if (closeRequested) {
      Core.onWindowClosed(this);
      getSurface().setVisible(false);
      dispose();
      return;
    }

    // Black background
    background(Config.BG);

    // Draw custom chrome
    drawChrome();

    // Translate to content area and draw
    pushMatrix();
    translate(0, Config.CHROME_HEIGHT);
    drawContent();
    popMatrix();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // CUSTOM CHROME
  // ─────────────────────────────────────────────────────────────────────────

  void drawChrome() {
    int h = Config.CHROME_HEIGHT;
    int w = width;

    // Chrome background
    noStroke();
    fill(Config.BG_PANEL);
    rect(0, 0, w, h);

    // Subtle bottom border
    stroke(Config.STROKE);
    line(0, h - 1, w, h - 1);

    // Title
    noStroke();
    fill(Config.FG_DIM);
    textFont(fontMedium);
    textAlign(LEFT, CENTER);
    text(windowTitle(), Config.PAD, h / 2);

    // Buttons (right side): [_] [□] [×]
    int btnSize = Config.BTN_SIZE;
    int btnY = (h - btnSize) / 2;
    int btnPad = 6;

    int closeX = w - btnPad - btnSize;
    int maxX   = closeX - btnPad - btnSize;
    int minX   = maxX - btnPad - btnSize;

    // Close button
    drawChromeButton(closeX, btnY, btnSize, "×", isOverButton(closeX, btnY, btnSize));

    // Maximize button (placeholder)
    drawChromeButton(maxX, btnY, btnSize, "□", isOverButton(maxX, btnY, btnSize));

    // Minimize button (placeholder)
    drawChromeButton(minX, btnY, btnSize, "−", isOverButton(minX, btnY, btnSize));
  }

  void drawChromeButton(int x, int y, int size, String icon, boolean hover) {
    noStroke();
    fill(hover ? Config.BG_HOVER : Config.BG_WIDGET);
    rect(x, y, size, size, 3);

    fill(hover ? Config.FG : Config.FG_DIM);
    textFont(fontMedium);
    textAlign(CENTER, CENTER);
    text(icon, x + size/2, y + size/2);
  }

  boolean isOverButton(int bx, int by, int size) {
    return mouseX >= bx && mouseX <= bx + size && mouseY >= by && mouseY <= by + size;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // INPUT HANDLING
  // ─────────────────────────────────────────────────────────────────────────

  public void mousePressed() {
    int h = Config.CHROME_HEIGHT;

    // Check chrome buttons
    int btnSize = Config.BTN_SIZE;
    int btnY = (h - btnSize) / 2;
    int btnPad = 6;

    int closeX = width - btnPad - btnSize;
    int maxX   = closeX - btnPad - btnSize;
    int minX   = maxX - btnPad - btnSize;

    if (isOverButton(closeX, btnY, btnSize)) {
      requestClose();
      return;
    }
    // TODO: Implement maximize/minimize when needed

    // Dragging chrome area
    if (mouseY < h && mouseX < minX) {
      isDragging = true;
      // Note: Getting window position requires platform-specific code
      // For now, dragging is a placeholder
      dragOffsetX = mouseX;
      dragOffsetY = mouseY;
      return;
    }

    // Pass to content area
    if (mouseY >= h) {
      onMousePressed(mouseX, mouseY - h);
    }
  }

  public void mouseReleased() {
    isDragging = false;

    if (mouseY >= Config.CHROME_HEIGHT) {
      onMouseReleased(mouseX, mouseY - Config.CHROME_HEIGHT);
    }
  }

  public void mouseDragged() {
    if (isDragging) {
      // Placeholder: window dragging requires native calls
      // Could use PSurface.setLocation() in Processing 4
    }
  }

  public void keyPressed() {
    onKeyPressed(key, keyCode);
  }

  public void mouseWheel(processing.event.MouseEvent event) {
    onMouseWheel(event.getCount());
  }

  // ─────────────────────────────────────────────────────────────────────────
  // UTILITY
  // ─────────────────────────────────────────────────────────────────────────

  /** Request this window to close. */
  void requestClose() {
    closeRequested = true;
  }

  /** Get content area height (total height minus chrome). */
  int contentHeight() {
    return height - Config.CHROME_HEIGHT;
  }
}
