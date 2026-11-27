// ===================================================================================
// Commodore 1351 Proportional Mouse POT Emulation for CH551, CH552, CH554    * v1.6 *
// ===================================================================================
// 2023 by Stefan Wagner:   https://github.com/wagiminator

#include "pot1351.h"
#include "tim2.h"

_Static_assert(PIN_POTX == P14, "PIN_POTX must be P14 (polled in assembly)!");
_Static_assert((PIN_POTY <= P17) && (PIN_POTY != PIN_POTX), "PIN_POTY must be another pin of port 1!");
#if TIM2_CLK != 2
  #error tim2.h must be set to TIM2_CLK 2 (Fsys)!
#endif

// ===================================================================================
// Constants (timer counts at Fsys)
// ===================================================================================
#define POT_MASK_X      (1 << PIN_POTX)       // port 1 bit mask of POTX
#define POT_MASK_Y      (1 << PIN_POTY)       // port 1 bit mask of POTY
#define POT_MASK        (POT_MASK_X | POT_MASK_Y)
#define POT_US          (F_CPU / 1000000)     // timer counts per microsecond
#define POT_LEAD_T      (POT_LEAD  * POT_US)  // TIMER0 lead time before an event
#define POT_GAP_T       (POT_LEAD_T * 3)      // max. gap to wait for the next event
#define POT_NEAR_T      (POT_US / 2)          // events closer than this: same time
#define POT_HOLD_T      (8 * POT_US)          // push-pull after the last charge
#define POT_WIN_T       (24 * POT_US)         // poll POTX: expected start +-
#define POT_MATCH_T     (2 * POT_US)          // max. difference of two periods
#define POT_CHECK_T     (100 * POT_US)        // line still low this long: real start
#define POT_MISS_MAX    64                    // cycles without start until search
#define POT_BASE        (256 + 64)            // SID cycles from start to value 64
#define POT_FRAC        5                     // + 5/8 SID cycle: center of count step

// TIMER0 events (POT_state)
#define POT_FIRST       0                     // charge first line (and second if close)
#define POT_SECOND      1                     // charge second line
#define POT_RELEASE     2                     // switch lines to weak pull-up
#define POT_WINDOW      3                     // poll POTX around the expected start
#define POT_CHECK       4                     // check if the line is still low
#define POT_IDLE        5                     // not locked (POT_update searches)

// Period of 512 SID cycles in timer counts (PAL default and valid range)
#define POT_PERIOD(f)   (uint16_t)((F_CPU / 100) * 512UL / ((f) / 100))
#define POT_PER_DEF     POT_PERIOD(985248)    // PAL C64:  0.985MHz
#define POT_PER_MIN     POT_PERIOD(1100000)   // fastest accepted SID clock
#define POT_PER_MAX     POT_PERIOD(900000)    // slowest accepted SID clock
#define POT_SEARCH_T    (POT_PER_MAX * 4)     // max. duration of a search

// ===================================================================================
// Variables
// ===================================================================================
static volatile uint16_t POT_period = POT_PER_DEF; // 512 SID cycles in timer counts
static volatile uint8_t  POT_ticks;           // number of SID cycles
static volatile uint8_t  POT_lost = 1;        // 1: not locked, search the SID cycle
static volatile uint8_t  POT_lock;            // 1: new lock, set average (POT_write)
static uint32_t POT_avg = (uint32_t)POT_PER_DEF << 4; // 16 x average period
static uint8_t  POT_x, POT_y;                 // current position
static uint16_t POT_off0, POT_off1;           // offsets of the two charge events
static uint8_t  POT_first;                    // pin mask of the first event

// State of the current cycle (handled by the interrupts)
static __data uint16_t POT_start;             // start of current SID cycle
static __data uint16_t POT_ev0, POT_ev1;      // times of the charge events
static __data uint16_t POT_last;              // time of last real start
static __data uint16_t POT_edge;              // time of the falling edge on POTX
static __data uint8_t  POT_edgeh;             // POT_poll: TH2 after reading TL2
static __data uint8_t  POT_good;              // 1: last cycle start was found
static __data uint8_t  POT_miss;              // cycles without start
static __data uint8_t  POT_pin0;              // pin mask of the first charge event
static __data uint8_t  POT_fmask;             // POT_fire: pins to set at target
static __data uint8_t  POT_fgap;              // POT_fire: cycles until POT_both
static __data uint8_t  POT_both = POT_MASK;   // POT_fire: second pins to set
static __data uint8_t  POT_state = POT_IDLE;  // next TIMER0 event (see above)

// ===================================================================================
// Helper Functions
// ===================================================================================

// Start TIMER0 so that it overflows <ticks> timer counts from now
#define POT_schedule(ticks) do {              \
  uint16_t _t = (uint16_t)(0 - (ticks));      \
  TR0 = 0; TL0 = (uint8_t)_t; TH0 = (uint8_t)(_t >> 8); TF0 = 0; TR0 = 1; \
} while(0)

// Prepare the events of a SID cycle starting at POT_start and start TIMER0
#define POT_prepare() do {                                            \
  POT_ev0   = POT_start + POT_off0;           /* first charge event */  \
  POT_ev1   = POT_start + POT_off1;           /* second charge event */ \
  POT_pin0  = POT_first;                      /* pin of first event */  \
  POT_state = POT_FIRST;                                              \
  POT_schedule((uint16_t)(POT_ev0 - POT_LEAD_T - TIM2_read()));       \
} while(0)

// Lines weak high: quasi-bidirectional mode (output latch is high), the SID can pull
// them low at any time
#define POT_weak()      do { P1_DIR_PU |= POT_MASK; P1_MOD_OC |= POT_MASK; } while(0)

// Lines high impedance (for the discharge of the SID)
#define POT_hiz()       do { P1_DIR_PU &= ~POT_MASK; P1_MOD_OC &= ~POT_MASK; } while(0)

// Poll POTX until it is low (returns 1, time in POT_edge) or until TIMER0 overflows
// (returns 0). One check of the pin takes 4 cycles, so the time of the edge is known
// within a few cycles. TF0 is not cleared here.
static uint8_t POT_poll(void) __naked {
  __asm
  01$:
    .rept 8
    jnb  0x94, 09$                            ; P1.4 low -> found
    .endm
    jnb  _TF0, 01$                            ; continue until TIMER0 overflow
    mov  dpl, #0
    ret
  09$:
    mov  _POT_edge + 1, _TH2                  ; read TIMER2: high, low, high
    mov  _POT_edge, _TL2
    mov  _POT_edgeh, _TH2
    mov  dpl, #1
    ret
  __endasm;
}

// Wait cycle-exactly until TIMER2 low byte reaches target (0 < remaining < 128), then
// set the POT pins in POT_fmask. If POT_fgap > 0, also set POT_both exactly POT_fgap
// cycles later. All timing is done here in assembly, so every pin is set a constant
// number of cycles after its target time (except when called too late).
// All used registers except A and PSW are saved (SDCC does not know about them).
#define POT_FIRE_OVH    19                    // cycles between the writes without nops

static void POT_fire(uint8_t target) __naked {
  target;                                     // stop unreferenced argument warning
  __asm
    push ar7
    push ar6
    push dph
    mov  r7, dpl                              ; r7 <- target low byte
  01$:
    mov  a, r7
    clr  c
    subb a, _TL2                              ; a <- remaining counts
    jb   acc.7, 09$                           ; already late -> set pins now
    mov  r6, a
    add  a, #(256 - 32)                       ; remaining >= 32?
    jc   01$                                  ; -> check again
    mov  a, #31                               ; skip (31 - remaining) nops
    clr  c
    subb a, r6
    mov  dptr, #02$
    jmp  @a+dptr                              ; execute remaining nops
  02$:
    .rept 31
    nop
    .endm
  09$:
    mov  a, _POT_fmask                        ; set first pin(s)
    orl  _P1_DIR_PU, a
    mov  a, _POT_fgap                         ; second pin pending?
    jnz  07$
    ljmp 08$
  07$:
    cpl  a                                    ; skip (128 + OVH - gap) nops
    add  a, #(128 + 1 + POT_FIRE_OVH)
    mov  dptr, #03$
    jmp  @a+dptr                              ; execute (gap - OVH) nops
  03$:
    .rept 128
    nop
    .endm
    mov  a, _POT_both                         ; set second pin
    orl  _P1_DIR_PU, a
  08$:
    pop  dph
    pop  ar6
    pop  ar7
    ret
  __endasm;
}

// Wait for TIMER2 to reach target (16 bits coarse, then cycle-exact) and set pins
#define POT_wait(target, mask, gap) do {                              \
  POT_fmask = (mask); POT_fgap = (gap);                               \
  while((int16_t)(TIM2_read() - (target)) < -150);                    \
  POT_fire((uint8_t)(target));                                        \
} while(0)


// Calculate offset in timer counts from start of SID cycle for position
// (in 1/8 SID cycles with the 16 x average period for sub-count accuracy, rounded)
static uint16_t POT_offset(uint8_t pos) {
  return ((uint32_t)(((POT_BASE + ((pos & 63) << 1)) << 3) + POT_FRAC) * POT_avg + 32768) >> 16;
}

// Calculate offsets of the charge events for the current position
static void POT_calc(void) {
  uint16_t ox = POT_offset(POT_x);
  uint16_t oy = POT_offset(POT_y);
  uint8_t  ea = EA;
  EA = 0;                                     // atomic write (< 1us)
  if(ox <= oy) {
    POT_off0 = ox; POT_off1 = oy; POT_first = POT_MASK_X;
  }
  else {
    POT_off0 = oy; POT_off1 = ox; POT_first = POT_MASK_Y;
  }
  EA = ea;
}

// Search the start of the SID cycle and its period (blocking, interrupts off, max.
// ~2.3ms): the lines are held by the weak pull-up, so the SID pulls them low at the
// start of each cycle. A falling edge after which POTX stays low for 100us is a start.
// Three starts with two equal distances give the period. Returns 1 if successful.
static uint8_t POT_search(void) {
  uint16_t t0, t, s = 0, d, dist = 0;
  uint8_t  n = 0, high = 0;
  POT_weak();
  t0 = TIM2_read();
  while((uint16_t)(TIM2_read() - t0) < POT_SEARCH_T) {
    if(P1 & POT_MASK_X) {                     // wait for a falling edge
      high = 1;
      continue;
    }
    if(!high) continue;
    t = TIM2_read();                          // falling edge
    high = 0;
    while(!(P1 & POT_MASK_X) && ((uint16_t)(TIM2_read() - t) < POT_CHECK_T));
    if(P1 & POT_MASK_X) continue;             // high again: not a start
    if(n) {                                   // distance to last start
      d = t - s;
      if((d < POT_PER_MIN) || (d > POT_PER_MAX)) dist = 0;
      else if(dist && ((uint16_t)(d - dist + 2 * POT_MATCH_T) <= (4 * POT_MATCH_T))) {
        POT_period = d;                       // found: set period and start
        POT_start  = t;
        POT_last   = t;
        return 1;
      }
      else dist = d;
    }
    s = t; n = 1;
  }
  return 0;
}

// ===================================================================================
// Front End Functions
// ===================================================================================

// Init timers and pins, start emulation
void POT_init(void) {
  PIN_high(PIN_POTX);                         // output latches high
  PIN_high(PIN_POTY);
  POT_weak();                                 // lines weak high
  TMOD   = (TMOD & 0xF0) | bT0_M0;            // TIMER0 16-bit mode
  T2MOD |= bTMR_CLK | bT0_CLK;                // TIMER0 clock = Fsys
  TIM2_CAP_init(TIM2_CAP_FALLING);            // TIMER2: free-running 16-bit at Fsys
  EXEN2  = 0;                                 // no capture or reload by T2EX
  POT_calc();                                 // offsets for start position
  ET0 = 1;                                    // enable TIMER0 interrupt
  EA  = 1;                                    // enable global interrupts
}

// Set mouse position (MOD 64) for POTX and POTY
void POT_write(uint8_t x, uint8_t y) {
  uint16_t period;
  uint8_t  lock;
  ET0 = 0;                                    // atomic read
  period = POT_period;
  lock = POT_lock; POT_lock = 0;
  ET0 = 1;
  if(lock) POT_avg = (uint32_t)period << 4;   // new lock: start with this period
  else POT_avg += (int16_t)(period - (uint16_t)(POT_avg >> 4)); // average of ~16
  POT_x = x; POT_y = y;
  POT_calc();
}

// Search the SID cycle if necessary (call regularly in the main loop)
void POT_update(void) {
  if(!POT_lost) return;
  EA = 0;                                     // blocking search, max. ~2.3ms
  if(POT_search()) {
    POT_lost  = 0;
    POT_lock  = 1;
    POT_good  = 1;
    POT_miss  = 0;
    POT_ticks++;
    POT_hiz();                                // lines high impedance
    POT_prepare();                            // charge events of this cycle
  }
  EA = 1;
}

// Number of SID measuring cycles
uint8_t POT_cycles(void) {
  return POT_ticks;
}

// ===================================================================================
// Interrupt Service Routine
// ===================================================================================

// TIMER0 interrupt: drive POT pins at the exact times, find the start of each cycle
void POT_TMR_interrupt(void) __interrupt(INT_NO_TMR0) {
  uint16_t d;
  TR0 = 0;                                    // stop TIMER0
  switch(POT_state) {
    case POT_FIRST:                           // charge first line
      d = POT_ev1 - POT_ev0;                  // distance to second event
      if(d < POT_NEAR_T) {                    // both at the same time
        POT_wait(POT_ev0, POT_MASK, 0);
        break;
      }
      if(d < 128) {                           // second one close: exact gap
        if(d < POT_FIRE_OVH) d = POT_FIRE_OVH;
        POT_wait(POT_ev0, POT_pin0, d);
        break;
      }
      POT_wait(POT_ev0, POT_pin0, 0);         // first one only
      if(d > POT_GAP_T) {                     // second one far away?
        POT_state = POT_SECOND;               // let TIMER0 fire again shortly before
        POT_schedule((uint16_t)(POT_ev1 - POT_LEAD_T - TIM2_read()));
        return;
      }
      // fall through: charge second line
    case POT_SECOND:                          // charge second line
      POT_wait(POT_ev1, POT_MASK, 0);
      break;

    case POT_RELEASE:                         // capacitors charged: hold the lines
      POT_weak();                             // with the weak pull-up only
      POT_state = POT_WINDOW;                 // poll shortly before expected start
      d = POT_start + POT_period - POT_WIN_T - TIM2_read();
      if((int16_t)d < POT_US) d = POT_US;
      POT_schedule(d);
      return;

    case POT_WINDOW:                          // poll POTX until expected start + WIN
      d = POT_start + POT_period + POT_WIN_T - TIM2_read();
      if((int16_t)d < POT_US) d = POT_US;
      POT_schedule(d);                        // TIMER0 overflow ends polling
      if(POT_poll()) {                        // falling edge found
        TR0 = 0; TF0 = 0;
        if(((uint8_t)POT_edge < 0x80) && (POT_edgeh != (uint8_t)(POT_edge >> 8)))
          POT_edge = (POT_edge & 0x00FF) | ((uint16_t)POT_edgeh << 8); // TL2 overflow
        POT_state = POT_CHECK;                // check if it is a real start
        POT_schedule((uint16_t)(POT_edge + POT_CHECK_T - TIM2_read()));
        return;
      }
      TR0 = 0; TF0 = 0;
      goto POT_missed;

    case POT_CHECK:                           // line still low 100us after the edge?
      if(P1 & POT_MASK_X) goto POT_missed;    // no: not a start (multiplexer dip)
      d = POT_edge - POT_last;                // distance to last start
      if(POT_good && ((uint16_t)(d - POT_period + POT_MATCH_T) <= (POT_MATCH_T << 1)))
        POT_period = d;                       // follow the SID clock
      POT_last  = POT_edge;
      POT_start = POT_edge;                   // start of the new cycle
      POT_good  = 1;
      POT_miss  = 0;
      POT_ticks++;
      POT_hiz();                              // lines high impedance
      POT_prepare();                          // prepare the charge events
      return;

    default:                                  // not locked: nothing to do
      return;
  }

  // Charged: short push-pull time, so that the capacitors are fully charged
  POT_state = POT_RELEASE;
  POT_schedule(POT_HOLD_T);
  return;

  // No start found (port deselected): continue with the expected start and charge
  // the lines anyway. Search again after too many cycles without start.
POT_missed:
  POT_start += POT_period;
  POT_good = 0;
  POT_ticks++;
  if(++POT_miss > POT_MISS_MAX) {
    POT_weak();
    POT_state = POT_IDLE;
    POT_lost  = 1;                            // POT_update() searches
    return;
  }
  POT_hiz();
  POT_prepare();
}
