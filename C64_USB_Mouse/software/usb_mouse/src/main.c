// ===================================================================================
// Project:   C64 USB Mouse - USB Mouse to C64 Control Port Adapter
// Version:   v1.6
// Year:      2023
// Author:    Stefan Wagner
// Github:    https://github.com/wagiminator
// EasyEDA:   https://easyeda.com/wagiminator
// License:   http://creativecommons.org/licenses/by-sa/3.0/
// ===================================================================================
//
// Description:
// ------------
// The adapter connects a standard USB mouse to the control port of a Commodore 64 or
// 128. The CH554E works as a USB host, reads the reports of the mouse (HID boot
// protocol) and emulates a Commodore 1351 proportional mouse: the position (MOD 64)
// is transmitted via the SID paddle inputs POTX and POTY, the left button acts as
// fire, the right button as joystick up.
//
// Operating Instructions:
// -----------------------
// - Plug the adapter into control port 1 or 2 of the C64 while it is switched off.
// - Connect a USB mouse (wired or with a wireless receiver) to the adapter.
// - Switch on the C64 and use software that supports the 1351 (e.g. GEOS).
// - The mouse can also be plugged in and changed while the C64 is running.
//
// Compilation Instructions:
// -------------------------
// - Adjust the settings in config.h if necessary.
// - Chip: CH554E (USB host), clock: 24MHz internal.
// - Make sure SDCC toolchain and Python3 with chprog is installed.
// - Disconnect the adapter from the C64. Press the BOOT button and keep it pressed
//   while connecting the USB port of the adapter to your PC (USB-A to USB-A cable).
// - Run 'make flash' immediatly afterwards.


// ===================================================================================
// Libraries, Definitions and Macros
// ===================================================================================
#include "../config.h"                            // user configurations
#include "system.h"                               // system functions
#include "gpio.h"                                 // GPIO functions
#include "delay.h"                                // delay functions
#include "host_mouse.h"                           // USB host mouse functions
#include "pot1351.h"                              // 1351 POT emulation

#if MOUSE_DIVIDER < 1 || MOUSE_RATE < 1 || MOUSE_BUFFER < 1 || MOUSE_BUFFER > 120
  #error Invalid mouse settings in config.h!
#endif

// ===================================================================================
// Helper Functions
// ===================================================================================

// Add USB mouse counts to pending 1351 steps (with remainder and limit)
static void addSteps(int16_t counts, int16_t* rest, int8_t* steps) {
  int16_t s;
  *rest += counts;                                // add to remainder
  s = *rest / MOUSE_DIVIDER;                      // whole steps
  *rest -= s * MOUSE_DIVIDER;                     // keep remainder
  s += *steps;                                    // add to pending steps
  if(s >  MOUSE_BUFFER) s =  MOUSE_BUFFER;        // limit pending steps
  if(s < -MOUSE_BUFFER) s = -MOUSE_BUFFER;
  *steps = (int8_t)s;
}

// Move position one step towards pending steps
static uint8_t moveStep(uint8_t pos, int8_t* steps) {
  if(*steps > 0) {(*steps)--; pos++;}
  else if(*steps < 0) {(*steps)++; pos--;}
  return pos;
}

// ===================================================================================
// Main Function
// ===================================================================================
void main(void) {
  int16_t restx = 0, resty = 0;                   // remainders of USB counts
  int8_t  stepx = 0, stepy = 0;                   // pending 1351 steps
  uint8_t posx  = 0, posy  = 0;                   // 1351 position (MOD 64)
  uint8_t buttons, cycles, last;

  // Setup
  CLK_config();                                   // configure system clock (24MHz)
  DLY_ms(5);                                      // wait for clock to settle
  PIN_output_OD(PIN_LEFT);                        // buttons: open-drain, released
  PIN_output_OD(PIN_RIGHT);
  POT_init();                                     // start 1351 POT emulation
  MOUSE_init();                                   // start USB host
  last = POT_cycles();

  // Loop
  while(1) {
    // Find the measuring cycle of the SID if necessary
    POT_update();

    // Handle USB host and get mouse movement
    if(MOUSE_update()) {
      addSteps( MOUSE_getX(), &restx, &stepx);    // right: POTX increases
      addSteps(-MOUSE_getY(), &resty, &stepy);    // up:    POTY increases
    }

    // Mouse buttons to control port (active low)
    buttons = MOUSE_connected() ? MOUSE_getButtons() : 0;
    PIN_write(PIN_LEFT,  !(buttons & MOUSE_BUTTON_LEFT));
    PIN_write(PIN_RIGHT, !(buttons & MOUSE_BUTTON_RIGHT));

    // Move 1351 position, max. one step per MOUSE_RATE SID cycles
    cycles = POT_cycles();
    if((uint8_t)(cycles - last) >= MOUSE_RATE) {
      last = cycles;
      posx = moveStep(posx, &stepx);
      posy = moveStep(posy, &stepy);
      POT_write(posx, posy);                      // also follows the SID clock
    }
  }
}
