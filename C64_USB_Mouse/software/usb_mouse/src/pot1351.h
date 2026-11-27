// ===================================================================================
// Commodore 1351 Proportional Mouse POT Emulation for CH551, CH552, CH554    * v1.6 *
// ===================================================================================
//
// Emulates the POTX/POTY signals of a Commodore 1351 mouse on the SID paddle inputs
// of a C64/C128 control port.
//
// Functions available:
// --------------------
// POT_init()               init timers and pins, start emulation
// POT_write(x, y)          set mouse position (MOD 64) for POTX and POTY
// POT_update()             search SID cycle if necessary (call in main loop)
// POT_cycles()             number of SID measuring cycles (8-bit, wraps)
//
// Working principle:
// ------------------
// The SID measures POTX and POTY every 512 SID clock cycles. For 256 cycles it
// discharges the capacitors on both lines, then it counts the cycles until the
// voltage reaches the threshold. The 1351 charges the capacitor quickly after
// 256 + 64..190 cycles, so the SID reads 64 + 2 * position (+1 noise bit).
// - TIMER2 runs free with Fsys and is the time base for everything.
// - After power-up (and after losing the cycle) POT_update() searches the cycle
//   (blocking, max. 2.3ms): the lines are held by the weak pull-up (quasi-
//   bidirectional mode, ~70uA), so the SID pulls them to 0V at the start of each
//   cycle. A falling edge on POTX after which the line stays low for 100us is a
//   start (the multiplexer of the keyboard scan only causes short dips). Three
//   starts with two equal distances give the start and the period (512 SID cycles),
//   so PAL and NTSC machines work without any settings.
// - TIMER0 fires shortly before the first charge time. Its interrupt waits for the
//   exact TIMER2 count (cycle-exact NOP slide) and switches the POT pin(s) to
//   push-pull high, which charges the capacitor in the C64 via the series resistor.
// - 8us after the last charge, the lines switch to the weak pull-up. It holds them
//   high against the leakage current of the SID, but the SID can pull them low (the
//   SID discharge is weak, ~0.7kOhm, and only reaches ~2V against push-pull).
// - 24us before the expected start, TIMER0 polls POTX in a tight assembler loop
//   until it goes low (or until 24us after the expected start). 100us later the
//   line must still be low. This start sets the new cycle and updates the period.
//   Without a start (port deselected), the next cycle is predicted from the period
//   and the lines are charged anyway, so the SID never reads 255. After 64 cycles
//   without start, POT_update() searches again.
//
// Notes:
// ------
// - The header must be included in the file containing main(), so that SDCC knows
//   the interrupt service routines.
// - PIN_POTX must be P14 (polled in assembly), PIN_POTY can be any other pin of
//   port 1 (both defined in config.h). Use a series resistor (e.g. 1k) on both lines.
// - TIMER0 and TIMER2 are not available for other purposes. bTMR_CLK in T2MOD is
//   set (fast timer clock). The capture function of TIMER2 is not used: on the
//   CH554E it did not capture the edges on P1.4 (CAP1_) at all.
// - F_CPU should be 24MHz (one SID cycle = ~24 Fsys cycles).
// - Other interrupts must be short (< POT_LEAD), otherwise pulses come too late.
//
// 2023 by Stefan Wagner:   https://github.com/wagiminator

#pragma once
#include <stdint.h>
#include "ch554.h"
#include "gpio.h"
#include "config.h"

// ===================================================================================
// Parameters
// ===================================================================================
#define POT_LEAD        16                    // TIMER0 fires this many us before event

// ===================================================================================
// Functions
// ===================================================================================
void POT_init(void);                          // init timers and pins, start emulation
void POT_write(uint8_t x, uint8_t y);         // set mouse position (MOD 64)
void POT_update(void);                        // search SID cycle if necessary
uint8_t POT_cycles(void);                     // number of SID cycles

// Interrupt service routine
void POT_TMR_interrupt(void) __interrupt(INT_NO_TMR0);
