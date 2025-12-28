// ============================================================================
// LifeEngine — Game of Life Rules
// ============================================================================
// Pure computation. No UI, no I/O.
// Handles:
// - State transitions (nextState)
// - Different boundary modes (bounded, toroidal, custom)
// - Bit-parallel neighbor counting
//
// This is the mathematical heart of lifeSpace.
// ============================================================================

static class LifeEngine {

  // ─────────────────────────────────────────────────────────────────────────
  // BOUNDARY MODES
  // ─────────────────────────────────────────────────────────────────────────
  static final int MODE_BOUNDED  = 0;  // Edges are dead (current default)
  static final int MODE_TOROIDAL = 1;  // Wrap around (donut topology)
  static final int MODE_CUSTOM   = 2;  // Reserved for future rules

  // ─────────────────────────────────────────────────────────────────────────
  // CONFIGURATION
  // ─────────────────────────────────────────────────────────────────────────
  final int w;              // grid width
  final int h;              // grid height
  final int bits;           // total cells (w * h)
  final int mode;           // boundary mode

  final long boardMask;     // mask for all valid bits
  final long totalStates;   // 2^bits

  // Precomputed masks for bounded mode
  final long notLeftMask;   // cells not in leftmost column
  final long notRightMask;  // cells not in rightmost column

  // ─────────────────────────────────────────────────────────────────────────
  // CONSTRUCTOR
  // ─────────────────────────────────────────────────────────────────────────

  /**
   * Create a new LifeEngine.
   * @param w     Grid width (2-5 for MVP)
   * @param h     Grid height (2-5 for MVP)
   * @param mode  Boundary mode (MODE_BOUNDED, MODE_TOROIDAL, etc.)
   */
  LifeEngine(int w, int h, int mode) {
    this.w = w;
    this.h = h;
    this.bits = w * h;
    this.mode = mode;

    // Validate MVP bounds
    if (bits > 25) {
      println("[LifeEngine] Warning: bits=" + bits + " exceeds MVP limit of 25");
    }

    this.boardMask = (1L << bits) - 1L;
    this.totalStates = 1L << bits;

    // Precompute column masks for bounded mode
    long leftCol = 0L, rightCol = 0L;
    for (int row = 0; row < h; row++) {
      leftCol  |= (1L << (row * w));
      rightCol |= (1L << (row * w + (w - 1)));
    }
    this.notLeftMask  = (~leftCol) & boardMask;
    this.notRightMask = (~rightCol) & boardMask;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // STATE TRANSITION
  // ─────────────────────────────────────────────────────────────────────────

  /**
   * Compute the next state for a given state.
   * Uses bit-parallel computation for all cells simultaneously.
   *
   * @param state  Current state as integer (each bit = one cell)
   * @return       Next state
   */
  int nextState(int state) {
    if (mode == MODE_TOROIDAL) {
      return nextStateToroidal(state);
    }
    return nextStateBounded(state);
  }

  /**
   * Bounded mode: edges are always dead.
   * Cells at boundary have fewer neighbors.
   */
  int nextStateBounded(int state) {
    long x = ((long) state) & boardMask;

    // Shift to get neighbors
    long n  = (x << w) & boardMask;                    // north
    long s  = (x >> w);                                 // south
    long wB = ((x & notRightMask) << 1) & boardMask;   // west
    long eB = ((x & notLeftMask) >> 1);                 // east
    long nw = ((x & notRightMask) << (w + 1)) & boardMask;
    long ne = ((x & notLeftMask) << (w - 1)) & boardMask;
    long sw = ((x & notRightMask) >> (w - 1));
    long se = ((x & notLeftMask) >> (w + 1));

    // Sum neighbors using bit-parallel addition
    return applyLifeRules(x, n, s, wB, eB, nw, ne, sw, se);
  }

  /**
   * Toroidal mode: edges wrap around.
   * Top connects to bottom, left connects to right.
   */
  int nextStateToroidal(int state) {
    long x = ((long) state) & boardMask;

    // For toroidal, we need to handle wrap-around
    // Row wrap: shift by w, then fix overflow
    // Col wrap: shift by 1, but left col connects to right col

    long n = ((x << w) | (x >> (bits - w))) & boardMask;
    long s = ((x >> w) | (x << (bits - w))) & boardMask;

    // Column wrap is trickier - need per-row handling
    // For each row, rightmost bit wraps to leftmost
    long wB = wrapLeft(x);
    long eB = wrapRight(x);

    long nw = wrapLeft(n);
    long ne = wrapRight(n);
    long sw = wrapLeft(s);
    long se = wrapRight(s);

    return applyLifeRules(x, n, s, wB, eB, nw, ne, sw, se);
  }

  /** Wrap cells left (west neighbor in toroidal mode) */
  long wrapLeft(long x) {
    long normal = (x << 1) & boardMask;
    // For each row, if bit is in rightmost col, it wraps to leftmost of same row
    long wrapped = 0L;
    for (int row = 0; row < h; row++) {
      int rightIdx = row * w + (w - 1);
      int leftIdx = row * w;
      if ((x & (1L << rightIdx)) != 0) {
        // Clear the normal shift result for leftmost (it would be wrong)
        // Actually, normal shift already doesn't include this
      }
      // Right column bits shift into left column
      if ((x & (1L << (row * w + w - 1))) != 0) {
        wrapped |= (1L << (row * w));
      }
    }
    // Clear bits that shifted out of their row
    for (int row = 0; row < h; row++) {
      // The leftmost bit of each row came from rightmost of previous row - wrong
      // Clear it
      normal &= ~(1L << (row * w));
    }
    return (normal | wrapped) & boardMask;
  }

  /** Wrap cells right (east neighbor in toroidal mode) */
  long wrapRight(long x) {
    long normal = (x >> 1);
    long wrapped = 0L;
    for (int row = 0; row < h; row++) {
      // Left column bits wrap to right column
      if ((x & (1L << (row * w))) != 0) {
        wrapped |= (1L << (row * w + w - 1));
      }
    }
    // Clear bits that shifted into wrong row
    for (int row = 0; row < h; row++) {
      // The rightmost bit of each row came from leftmost of next row - wrong
      if (row < h - 1) {
        normal &= ~(1L << (row * w + w - 1));
      }
    }
    return (normal | wrapped) & boardMask;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // LIFE RULES (bit-parallel)
  // ─────────────────────────────────────────────────────────────────────────

  /**
   * Apply Conway's Life rules using bit-parallel arithmetic.
   * Counts neighbors for all cells simultaneously, then applies rules:
   * - Birth: dead cell with exactly 3 neighbors becomes alive
   * - Survival: alive cell with 2 or 3 neighbors stays alive
   * - Death: all other cells die
   */
  int applyLifeRules(long x, long n, long s, long wB, long eB,
                     long nw, long ne, long sw, long se) {
    // Pair-wise sums (2-bit results)
    long s0 = n ^ s;    long c0 = n & s;
    long s1 = eB ^ wB;  long c1 = eB & wB;
    long s2 = ne ^ nw;  long c2 = ne & nw;
    long s3 = se ^ sw;  long c3 = se & sw;

    // Add pairs to get 3-bit sums
    long[] t = add2bit(s0, c0, s1, c1);
    long[] u = add2bit(s2, c2, s3, c3);

    // Final 4-bit sum
    long[] v = add3bit(t[0], t[1], t[2], u[0], u[1], u[2]);

    long v0 = v[0], v1 = v[1], v2 = v[2], v3 = v[3];

    // Apply rules:
    // count == 2: binary 0010 → v3=0, v2=0, v1=1, v0=0
    // count == 3: binary 0011 → v3=0, v2=0, v1=1, v0=1

    long nv0 = (~v0) & boardMask;
    long nv2 = (~v2) & boardMask;
    long nv3 = (~v3) & boardMask;

    long eq2 = nv0 & v1 & nv2 & nv3;  // count == 2
    long eq3 = v0 & v1 & nv2 & nv3;   // count == 3

    // Birth (was dead, now 3) or Survival (was alive, now 2 or 3)
    long next = (eq3 | (x & eq2)) & boardMask;
    return (int) next;
  }

  /** Add two 2-bit numbers, return 3-bit result [bit0, bit1, bit2] */
  long[] add2bit(long a0, long a1, long b0, long b1) {
    long bit0 = a0 ^ b0;
    long c0 = a0 & b0;
    long bit1 = a1 ^ b1 ^ c0;
    long bit2 = maj(a1, b1, c0);
    return new long[] { bit0, bit1, bit2 };
  }

  /** Add two 3-bit numbers, return 4-bit result [bit0, bit1, bit2, bit3] */
  long[] add3bit(long a0, long a1, long a2, long b0, long b1, long b2) {
    long bit0 = a0 ^ b0;
    long carry = a0 & b0;

    long bit1 = a1 ^ b1 ^ carry;
    carry = maj(a1, b1, carry);

    long bit2 = a2 ^ b2 ^ carry;
    carry = maj(a2, b2, carry);

    long bit3 = carry;
    return new long[] { bit0, bit1, bit2, bit3 };
  }

  /** Majority function: returns 1 if 2+ inputs are 1 */
  long maj(long a, long b, long c) {
    return (a & b) | (a & c) | (b & c);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // UTILITY
  // ─────────────────────────────────────────────────────────────────────────

  /**
   * Check if a state is a fixed point (maps to itself).
   */
  boolean isFixedPoint(int state) {
    return nextState(state) == state;
  }

  /**
   * Get the population (number of alive cells) in a state.
   */
  int population(int state) {
    return Integer.bitCount(state);
  }

  /**
   * Check if a cell at (row, col) is alive in the given state.
   */
  boolean cellAlive(int state, int row, int col) {
    int idx = row * w + col;
    return ((state >> idx) & 1) == 1;
  }

  /**
   * Set a cell at (row, col) to alive or dead.
   */
  int setCell(int state, int row, int col, boolean alive) {
    int idx = row * w + col;
    if (alive) {
      return state | (1 << idx);
    } else {
      return state & ~(1 << idx);
    }
  }

  /**
   * Return string representation for debugging.
   */
  String stateToString(int state) {
    StringBuilder sb = new StringBuilder();
    for (int r = 0; r < h; r++) {
      for (int c = 0; c < w; c++) {
        sb.append(cellAlive(state, r, c) ? "█" : "·");
      }
      if (r < h - 1) sb.append("\n");
    }
    return sb.toString();
  }
}
