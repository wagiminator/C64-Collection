// ===================================================================================
// User Configurations for C64 USB Mouse
// ===================================================================================

#pragma once

// Pin definitions
#define PIN_POTX        P14       // POTX (control port pin 9 via 1k), must be P14 (polled)
#define PIN_POTY        P15       // POTY (control port pin 5 via 1k)
#define PIN_LEFT        P16       // left mouse button  -> fire (control port pin 6)
#define PIN_RIGHT       P17       // right mouse button -> up   (control port pin 1)

// USB host settings
#define USBH_BUF_SIZE   128       // descriptor buffer size (configuration descriptor)

// Mouse settings
#define MOUSE_DIVIDER   2         // USB mouse counts per 1351 step (1, 2, 3, 4, ...)
#define MOUSE_RATE      2         // min. SID cycles (512us each) per step (speed limit)
#define MOUSE_BUFFER    32        // max. number of pending steps per axis
