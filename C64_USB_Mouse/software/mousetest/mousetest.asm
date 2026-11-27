; ===================================================================================
; Project:   C64 USB Mouse - Test Program for the C64
; Version:   v1.1
; Year:      2023
; Author:    Stefan Wagner
; Github:    https://github.com/wagiminator
; License:   http://creativecommons.org/licenses/by-sa/3.0/
; ===================================================================================
;
; Description:
; ------------
; Test program for the C64 USB Mouse (or any Commodore 1351 compatible mouse).
; It shows the raw values of the SID registers POTX and POTY, the decoded mouse
; position, the buttons and a mouse pointer. With the left button you can draw in
; the lower half of the screen, with the right button you can erase.
; The noise counters show how often the noise bit (bit 0) of POTX/POTY changed
; while the position did not change. "$ff reads" counts the reads in which POTX or
; POTY was $ff, i.e. no 1351 signal (the pointer jumps then).
;
; The mouse driver works like the one in the 1351 manual: POTX/POTY are read at
; the start of the 60Hz interrupt, the difference to the last value (MOD 64) moves
; the pointer. Then the keyboard is scanned and the analog multiplexer (CIA1 port
; A bits 6/7) selects the control port of the mouse again.
;
; Operating Instructions:
; -----------------------
; LOAD"MOUSETEST",8,1 (or ,8) and RUN.
; Keys:  1/2    select control port 1 or 2
;        SPACE  clear the drawing area and the counters
;
; Compilation Instructions:
; -------------------------
; 64tass --cbm-prg -a mousetest.asm -o mousetest.prg


; ===================================================================================
; Definitions
; ===================================================================================
SCREEN    = $0400                   ; screen memory
COLRAM    = $d800                   ; color memory
SPRPTR    = SCREEN + $03f8          ; sprite pointers
SPRDATA   = $0340                   ; sprite data (block 13)
VIC       = $d000
SID       = $d400
POTX      = SID + $19
POTY      = SID + $1a
CIA1PA    = $dc00                   ; port 2 joystick, POT multiplexer (bits 6/7)
CIA1PB    = $dc01                   ; port 1 joystick
IRQVEC    = $0314
GETIN     = $ffe4
SCNKEY    = $ff9f
UDTIM     = $ffea

ROWDRAW   = 12                      ; first row of the drawing area
MAXX      = 319                     ; pointer limits
MAXY      = 199

; zero page
ptr       = $fb                     ; (2) zero page pointer
ptr2      = $fd                     ; (2) zero page pointer

        .enc "screen"               ; strings in screen codes

; ===================================================================================
; BASIC Start
; ===================================================================================
        * = $0801
        .word (+), 2023
        .null $9e, format("%d", start)
+       .word 0

; ===================================================================================
; Main Program
; ===================================================================================
start   sei
        lda #0                      ; black border and background
        sta VIC + $20
        sta VIC + $21
        jsr clrscr
        jsr drawtext
        ; sprite 0: mouse pointer
        ldx #63-1
-       lda pointer,x
        sta SPRDATA,x
        dex
        bpl -
        lda #SPRDATA / 64
        sta SPRPTR
        lda #1                      ; white
        sta VIC + $27
        lda #1                      ; enable sprite 0
        sta VIC + $15
        lda #0
        sta VIC + $1c               ; single color
        sta VIC + $17               ; normal size
        sta VIC + $1d
        sta VIC + $1b               ; sprite in front of characters
        jsr resetall
        ; install interrupt
        lda #<irq
        sta IRQVEC
        lda #>irq
        sta IRQVEC + 1
        cli

; Main loop: keys and display
main    jsr GETIN
        cmp #"1"
        bne _key2
        lda #0
        sta port
        jsr resetall
_key2   cmp #"2"
        bne _keysp
        lda #1
        sta port
        jsr resetall
_keysp  cmp #" "
        bne _wait
        jsr clrdraw
        jsr resetall
_wait   lda frame                   ; wait for next interrupt
_wloop  cmp frame
        beq _wloop
        jsr showvalues
        jsr paint
        jmp main

; ===================================================================================
; Interrupt (60Hz): mouse driver, keyboard
; ===================================================================================
irq     cld
        ; read POT registers (multiplexer was set at the end of the last interrupt)
        lda POTX
        sta rawx
        lda POTY
        sta rawy
        ; X movement
        lda rawx
        ldy oldx
        jsr movchk
        sty oldx
        clc
        adc posx
        sta posx
        txa
        adc posx + 1
        sta posx + 1
        ; Y movement (POTY increases when the mouse moves up)
        lda rawy
        ldy oldy
        jsr movchk
        sty oldy
        sta itmp                    ; (own variable, main loop uses tmp)
        stx itmp + 1
        sec
        lda posy
        sbc itmp
        sta posy
        lda posy + 1
        sbc itmp + 1
        sta posy + 1
        jsr clamp
        jsr noise
        ; buttons (active low: fire = left, up = right)
        lda port
        bne _port2
        lda CIA1PB                  ; port 1
        jmp _btn
_port2  lda CIA1PA                  ; port 2
_btn    eor #$ff
        sta buttons
        ; sprite position: X + 24, Y + 50
        clc
        lda posx
        adc #24
        sta VIC + $00
        lda posx + 1
        adc #0
        sta VIC + $10
        clc
        lda posy
        adc #50
        sta VIC + $01
        inc frame
        ; keyboard and clock, then select the mouse port for the next measurement
        jsr UDTIM
        jsr SCNKEY
        ldx port
        lda muxval,x
        sta CIA1PA
        lda $dc0d                   ; acknowledge CIA1 interrupt
        pla                         ; restore registers (pushed by the KERNAL)
        tay
        pla
        tax
        pla
        rti

; MOVCHK (from the 1351 manual)
; entry: Y = old value of POT register, A = current value
; exit:  Y = value to use for old value, X/A = delta value for position
movchk  sty oldval
        sta newval
        ldx #0
        sec                         ; A <= MOD64(new - old)
        sbc oldval
        and #%01111111
        cmp #%01000000              ; if > 0
        bcs _neg
        lsr a                       ;   A <= A / 2
        beq _zero                   ;   if <> 0
        ldy newval                  ;     Y <= newvalue
        rts
_neg    ora #%11000000              ; else or in high order bits
        cmp #$ff                    ;   if <> -1
        beq _zero
        sec                         ;     A <= A / 2
        ror a
        ldx #$ff                    ;     X <= -1
        ldy newval                  ;     Y <= newvalue
        rts
_zero   lda #0                      ; A <= 0
        rts                         ; return with Y = old value

; Keep pointer on the screen
clamp   lda posx + 1                ; X < 0 ?
        bpl _xmax
        lda #0
        sta posx
        sta posx + 1
_xmax   lda posx + 1                ; X > MAXX ?
        cmp #>MAXX
        bcc _ymin
        bne _xset
        lda posx
        cmp #<MAXX + 1
        bcc _ymin
_xset   lda #<MAXX
        sta posx
        lda #>MAXX
        sta posx + 1
_ymin   lda posy + 1                ; Y < 0 ?
        bpl _ymax
        lda #0
        sta posy
        sta posy + 1
_ymax   lda posy + 1                ; Y > MAXY ?
        bne _yset
        lda posy
        cmp #MAXY + 1
        bcc _done
_yset   lda #MAXY
        sta posy
        lda #0
        sta posy + 1
_done   rts

; Count changes of the noise bit while bits 1..6 stay the same
noise   lda rawx
        eor lastx
        cmp #1
        bne _ny
        inc noisex
        bne _ny
        inc noisex + 1
_ny     lda rawy
        eor lasty
        cmp #1
        bne _nend
        inc noisey
        bne _nend
        inc noisey + 1
_nend   lda ffskip                  ; count reads without 1351 signal ($ff),
        beq _ffchk                  ; but not right after selecting the port
        dec ffskip
        jmp _ffend
_ffchk  lda rawx
        cmp #$ff
        beq _ff
        lda rawy
        cmp #$ff
        bne _ffend
_ff     inc ffcnt
        bne _ffend
        inc ffcnt + 1
_ffend  lda rawx
        sta lastx
        lda rawy
        sta lasty
        rts

; ===================================================================================
; Display
; ===================================================================================

; Clear screen and set colors
clrscr  ldx #0
-       lda #$20
        sta SCREEN,x
        sta SCREEN + $100,x
        sta SCREEN + $200,x
        sta SCREEN + $2e8,x
        lda #14                     ; light blue
        sta COLRAM,x
        sta COLRAM + $100,x
        sta COLRAM + $200,x
        sta COLRAM + $2e8,x
        inx
        bne -
        rts

; Clear drawing area (rows ROWDRAW..24)
clrdraw ldx #0
-       lda #$20
        sta SCREEN + ROWDRAW * 40,x
        sta SCREEN + ROWDRAW * 40 + $100,x
        lda #7                      ; yellow
        sta COLRAM + ROWDRAW * 40,x
        sta COLRAM + ROWDRAW * 40 + $100,x
        inx
        bne -
        ldx #(25 - ROWDRAW) * 40 - $200
-       lda #$20
        sta SCREEN + ROWDRAW * 40 + $1ff,x
        lda #7
        sta COLRAM + ROWDRAW * 40 + $1ff,x
        dex
        bne -
        ldx #39                     ; frame line above the drawing area
-       lda #$40
        sta SCREEN + (ROWDRAW - 1) * 40,x
        lda #11
        sta COLRAM + (ROWDRAW - 1) * 40,x
        dex
        bpl -
        rts

; Draw static text
drawtext
        ldx #0
_title  lda text,x
        beq _labels
        sta SCREEN,x
        lda #1                      ; white title
        sta COLRAM,x
        inx
        bne _title
_labels ldy #0                      ; labels: (row, col, string) list
_next   lda labels,y
        bmi _end
        tax                         ; row -> pointer
        lda rowlo,x
        clc
        adc labels + 1,y            ; + column
        sta ptr
        lda rowhi,x
        adc #0
        sta ptr + 1
        iny
        iny
        ldx #0
_char   lda labels,y
        beq _eos
        sta (ptr,x)
        inc ptr
        bne _inc
        inc ptr + 1
_inc    iny
        bne _char
_eos    iny
        bne _next
_end    jmp clrdraw

; Show values (called after each interrupt)
showvalues
        lda rawx                    ; raw POT values
        ldx #<SCREEN + 3 * 40 + 8
        ldy #>SCREEN + 3 * 40 + 8
        jsr hexout
        lda rawy
        ldx #<SCREEN + 4 * 40 + 8
        ldy #>SCREEN + 4 * 40 + 8
        jsr hexout
        lda rawx                    ; binary
        ldx #<SCREEN + 3 * 40 + 13
        ldy #>SCREEN + 3 * 40 + 13
        jsr binout
        lda rawy
        ldx #<SCREEN + 4 * 40 + 13
        ldy #>SCREEN + 4 * 40 + 13
        jsr binout
        lda rawx                    ; position MOD 64 (bits 1..6)
        lsr a
        and #63
        sta tmp
        lda #0
        sta tmp + 1
        ldx #<SCREEN + 3 * 40 + 28
        ldy #>SCREEN + 3 * 40 + 28
        jsr dec2out
        lda rawy
        lsr a
        and #63
        sta tmp
        lda #0
        sta tmp + 1
        ldx #<SCREEN + 4 * 40 + 28
        ldy #>SCREEN + 4 * 40 + 28
        jsr dec2out
        lda posx                    ; pointer position
        sta tmp
        lda posx + 1
        sta tmp + 1
        ldx #<SCREEN + 6 * 40 + 12
        ldy #>SCREEN + 6 * 40 + 12
        jsr dec3out
        lda posy
        sta tmp
        lda posy + 1
        sta tmp + 1
        ldx #<SCREEN + 6 * 40 + 31
        ldy #>SCREEN + 6 * 40 + 31
        jsr dec3out
        lda noisex                  ; noise counters
        sta tmp
        lda noisex + 1
        sta tmp + 1
        ldx #<SCREEN + 8 * 40 + 12
        ldy #>SCREEN + 8 * 40 + 12
        jsr dec5out
        lda noisey
        sta tmp
        lda noisey + 1
        sta tmp + 1
        ldx #<SCREEN + 8 * 40 + 31
        ldy #>SCREEN + 8 * 40 + 31
        jsr dec5out
        lda ffcnt                   ; reads without signal
        sta tmp
        lda ffcnt + 1
        sta tmp + 1
        ldx #<SCREEN + 9 * 40 + 32
        ldy #>SCREEN + 9 * 40 + 32
        jsr dec5out
        ; buttons
        lda buttons
        and #%00010000              ; fire = left
        jsr onoff
        ldx #4
-       lda (ptr2),y
        sta SCREEN + 7 * 40 + 12,y
        iny
        dex
        bne -
        lda buttons
        and #%00000001              ; up = right
        jsr onoff
        ldx #4
-       lda (ptr2),y
        sta SCREEN + 7 * 40 + 31,y
        iny
        dex
        bne -
        ; port and signal
        lda port
        clc
        adc #"1"
        sta SCREEN + 1 * 40 + 33
        lda rawx
        and rawy
        cmp #$ff                    ; nothing charges the lines -> no mouse
        beq _none
        lda #<txtok
        ldx #>txtok
        bne _sig
_none   lda #<txtnone
        ldx #>txtnone
_sig    sta ptr2
        stx ptr2 + 1
        ldy #7
-       lda (ptr2),y
        sta SCREEN + 9 * 40 + 12,y
        dey
        bpl -
        rts

; Select "ON"/"OFF" text (Z flag), returns ptr2 and Y = 0
onoff   beq _off
        lda #<txton
        ldx #>txton
        bne _set
_off    lda #<txtoff
        ldx #>txtoff
_set    sta ptr2
        stx ptr2 + 1
        ldy #0
        rts

; Draw/erase with the buttons in the drawing area
paint   lda buttons
        and #%00010001
        beq _end
        lda posy                    ; row = posy / 8
        lsr a
        lsr a
        lsr a
        cmp #ROWDRAW
        bcc _end                    ; only in the drawing area
        tax
        lda rowlo,x
        sta ptr
        lda rowhi,x
        sta ptr + 1
        lda posx + 1                ; column = posx / 8
        lsr a
        lda posx
        ror a
        lsr a
        lsr a
        tay
        lda buttons
        and #%00010000
        beq _erase
        lda #$a0                    ; left: reverse space (draw)
        bne _put
_erase  lda #$20                    ; right: space (erase)
_put    sta (ptr),y
_end    rts

; Output A as 2 hex digits at (X/Y)
hexout  stx ptr
        sty ptr + 1
        pha
        lsr a
        lsr a
        lsr a
        lsr a
        tax
        lda hexdig,x
        ldy #0
        sta (ptr),y
        pla
        and #15
        tax
        lda hexdig,x
        iny
        sta (ptr),y
        rts

; Output A as 8 binary digits at (X/Y)
binout  stx ptr
        sty ptr + 1
        ldy #0
-       asl a
        pha
        lda #"0"
        adc #0
        sta (ptr),y
        pla
        iny
        cpy #8
        bne -
        rts

; Output tmp (16 bit) as decimal with 2, 3 or 5 digits at (X/Y)
dec2out lda #3
        bne decout
dec3out lda #2
        bne decout
dec5out lda #0
decout  stx ptr
        sty ptr + 1
        tax                         ; start with this power of ten
        ldy #0
_digit  lda #"0"
        sta digit
_sub    lda tmp                     ; subtract power of ten as often as possible
        sec
        sbc declo,x
        sta tmp2
        lda tmp + 1
        sbc dechi,x
        bcc _out
        sta tmp + 1
        lda tmp2
        sta tmp
        inc digit
        bne _sub
_out    lda digit
        sta (ptr),y
        iny
        inx
        cpx #5
        bne _digit
        rts

; Reset pointer, counters and driver values
resetall
        lda #<160
        sta posx
        lda #>160
        sta posx + 1
        lda #100
        sta posy
        lda #0
        sta posy + 1
        sta noisex
        sta noisex + 1
        sta noisey
        sta noisey + 1
        sta ffcnt
        sta ffcnt + 1
        lda #3
        sta ffskip
        lda POTX
        sta oldx
        sta lastx
        lda POTY
        sta oldy
        sta lasty
        rts

; ===================================================================================
; Data
; ===================================================================================
text    .text "    c64 usb mouse / 1351 mouse test     "
        .byte 0
labels  .byte 1, 1
        .null "1351 proportional mouse in port"
        .byte 3, 1
        .null "potx: $    %"
        .byte 4, 1
        .null "poty: $    %"
        .byte 3, 23
        .null "pos:"
        .byte 4, 23
        .null "pos:"
        .byte 6, 1
        .null "pointer x:"
        .byte 6, 20
        .null "pointer y:"
        .byte 7, 1
        .null "left:"
        .byte 7, 20
        .null "right:"
        .byte 8, 1
        .null "noise x:"
        .byte 8, 20
        .null "noise y:"
        .byte 9, 1
        .null "signal:"
        .byte 9, 21
        .null "$ff reads:"
        .byte 10, 1
        .null "keys: 1/2 port, space clear. draw below!"
        .byte $ff

txton   .text "on  "
txtoff  .text "off "
txtok   .text "ok      "
txtnone .text "no mouse"
hexdig  .text "0123456789abcdef"
declo   .byte <10000, <1000, <100, <10, <1
dechi   .byte >10000, >1000, >100, >10, >1
muxval  .byte %01111111, %10111111  ; CIA1 port A: select port 1 / port 2

rowlo   .for i = 0, i < 25, i += 1
        .byte <(SCREEN + i * 40)
        .next
rowhi   .for i = 0, i < 25, i += 1
        .byte >(SCREEN + i * 40)
        .next

; Mouse pointer (arrow, 24x21 pixels)
pointer .byte %11000000, 0, 0
        .byte %11100000, 0, 0
        .byte %11110000, 0, 0
        .byte %11111000, 0, 0
        .byte %11111100, 0, 0
        .byte %11111110, 0, 0
        .byte %11111111, 0, 0
        .byte %11111111, %10000000, 0
        .byte %11111100, 0, 0
        .byte %11011100, 0, 0
        .byte %10001110, 0, 0
        .byte %00001110, 0, 0
        .byte %00000111, 0, 0
        .byte %00000111, 0, 0
        .byte %00000011, 0, 0
        .fill 18, 0

; Variables
port    .byte 0                     ; 0: port 1, 1: port 2
frame   .byte 0                     ; interrupt counter
rawx    .byte 0                     ; POT registers
rawy    .byte 0
oldx    .byte 0                     ; driver: last used values
oldy    .byte 0
lastx   .byte 0                     ; noise counter: last values
lasty   .byte 0
oldval  .byte 0                     ; MOVCHK
newval  .byte 0
posx    .word 0                     ; pointer position
posy    .word 0
noisex  .word 0                     ; noise counters
noisey  .word 0
ffcnt   .word 0                     ; reads with $ff (no signal)
ffskip  .byte 0                     ; frames to skip after port change
buttons .byte 0                     ; bit 4: left (fire), bit 0: right (up)
tmp     .word 0                     ; main loop
itmp    .word 0                     ; interrupt
tmp2    .byte 0
digit   .byte 0
tidx    .byte 0
