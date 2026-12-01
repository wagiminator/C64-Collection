// ===================================================================================
// Case for the C64 DiskBuddy64, PCB version with micro USB and IEC socket
// (github.com/wagiminator/C64-Collection/C64_DiskBuddy64)
// Tray + lid, both printable without supports on an FDM printer (0.4 mm nozzle, 0.2 mm layers).
//   part = "tray"  -> print as exported (floor on the bed)
//   part = "lid"   -> exported upside down (outer face on the bed)
//   part = "assembly" / "exploded" / "lidview" / "fitcheck" -> preview only
// Coordinates: X = across the board, Y = along the board (USB edge = Y 0, DIN socket edge = Y max),
// Z = 0 at the solder side of the PCB. Board (gerber) coordinates map as  X = -y_gerber,  Y = x_gerber.
// ===================================================================================
part = "assembly";

/* [Board] */
pcb_x   = 20.32;      // board width
pcb_y   = 43.18;      // board length
pcb_t   = 1.6;        // board thickness
gap     = 0.3;        // clearance around the board

/* [Component heights above the board] */
h_sw    = 3.7;        // slide switch incl. knob (data sheet value, not measured)
h_usb   = 2.6;        // Micro-USB socket
h_din   = 19.5;       // DIN socket (sticks out of the lid, only used for the preview)
h_back  = 2.0;        // tallest solder joint on the solder side (DIN pins)

/* [Shell] */
wall    = 1.6;        // wall thickness (all walls, floor and lid)
floor_t = 1.6;
top_t   = 1.6;
air     = 0.3;        // clearance above the tallest enclosed part
usb_cz  = 1.3;        // centre of the USB plug above the board
usb_o   = [12.0, 7.0];// opening for the USB plug housing (along X, Z)
back_h  = h_back + air;
front_h = max(h_sw + air, usb_cz + usb_o[1] / 2);   // ceiling = upper edge of the USB opening
lap_h   = 2.4;        // height of the overlapping joint
fit     = 0.15;       // clearance between tray and lid
snap    = 0.25;       // height of the snap ridges
corner_r = 1.8;       // radius of the outer corners
bed_ch  = 0.2;        // chamfer on all edges lying on the print bed (elephant foot compensation)

/* [Component positions] */
din_x   = [1.26, 19.06];      // DIN socket body
din_y   = 23.88;              // rear end of the DIN socket body
din_cl  = 0.4;                // clearance around the DIN body
plate_x = [-0.34, 20.66];     // front plate of the DIN socket, 21 mm wide = wider than the board
plate_cl = 0.3;
plate_in = 2.0;               // the front plate sits this far inside the board edge (as measured on the DumpMaster64)
plate_t = 1.9;                // thickness of the front plate
usb_x   = 10.16;              // centre of the USB socket (at the Y = 0 edge)
sw_c    = [15.62, 9.906];  sw_s = [8.0, 5.0];  // slide switch window (slides along X: UART at low X, UPDI at high X)
led_c   = [[2.07, 17.2]];     // PWR
led_d   = 2.2;                // light hole above the LED
pin_c   = [[2.54, 2.54], [17.78, 2.54]];       // free 2 mm holes in the board -> locating pins
pin_d   = 1.7;

/* [Symbols] */
labels  = true;
label_d = 0.6;

$fn = 48;
e = 0.01;

x0 = -gap;             x1 = pcb_x + gap;           // cavity
y0 = -gap;             y1 = pcb_y + gap;
ox0 = x0 - wall;       ox1 = x1 + wall;            // outer
oy0 = y0 - wall;       oy1 = y1 + wall;
zf  = -back_h;                                     // inner floor
zs  = pcb_t;                                       // split plane = component side of the board
zc  = pcb_t + front_h;                             // inner ceiling
hw  = wall / 2;

module outline() {
  hull() for (x = [ox0 + corner_r, ox1 - corner_r], y = [oy0 + corner_r, oy1 - corner_r]) translate([x, y]) circle(corner_r);
}
module cavity2d() { translate([x0, y0]) square([x1 - x0, y1 - y0]); }
plate_y0 = pcb_y - plate_in - 0.2 - plate_cl;      // where the cut-out for the front plate begins

// Chamfer cutter for the face lying on the print bed. children() = 2D contact area on the bed.
module bed_chamfer(z_bed, dir) {
  n = 4; st = bed_ch / n;
  if (bed_ch > 0) for (k = [0:n - 1])
    translate([0, 0, dir > 0 ? z_bed + k * st - (k == 0 ? e : 0) : z_bed - (k + 1) * st])
      linear_extrude(st + (k == 0 ? e : 0)) difference() {
        translate([ox0 - 5, oy0 - 5]) square([ox1 - ox0 + 10, oy1 - oy0 + 10]);
        offset(delta = -bed_ch * (1 - k / n)) children();
      }
}
module ridge(len, h) {                             // triangular snap ridge along Y (45 deg flanks)
  rotate([-90, 0, 0]) linear_extrude(len) polygon([[0, h + 0.2], [0, -h - 0.2], [h, 0]]);
}
snap_l = [[5, 10], [26, 10]];                      // wall at X = 0   [start, length]
snap_r = [[5, 10], [26, 10]];                      // wall at X = max
snap_z = zs + lap_h / 2;

module din2d() {                                   // DIN body through the plate, front plate through the end wall
  translate([din_x[0] - din_cl, din_y - din_cl]) square([din_x[1] - din_x[0] + 2 * din_cl, oy1 - din_y + 2]);
  translate([plate_x[0] - plate_cl, plate_y0]) square([plate_x[1] - plate_x[0] + 2 * plate_cl, oy1 - plate_y0 + 2]);
}

// ----------------------------------------------------------------------------- symbols
sym_w = 1.2;
module rrect(s, r) { offset(r = r, $fn = 24) offset(delta = -r) square(s, center = true); }
module sym_disk() {                                // 5.25" floppy disk, 9 x 9
  difference() {
    rrect([9, 9], 0.6);
    circle(d = 2.6);                               // hub
    translate([0, -2.9]) rrect([1.5, 2.4], 0.7);   // head window
    translate([4.5, 2.4]) square([1.4, 1.2], center = true);   // write protect notch
  }
}
module sym_bolt() {                                // "flash firmware" position of the switch (UPDI)
  polygon([[0.6, 3.2], [-1.8, -0.5], [-0.2, -0.5], [-0.8, -3.2], [1.8, 0.7], [0.2, 0.7]]);
}
module labels2d() {
  translate([5.6, 9.9]) sym_disk();
  translate([sw_c[0] + 2.2, sw_c[1] + 6.6]) sym_bolt();
}
module openings2d() {                              // everything that goes through the lid plate
  din2d();
  translate(sw_c) rrect(sw_s, 0.8);
  for (c = led_c) translate(c) circle(d = led_d);
}
module lid_bed2d() { difference() { outline(); openings2d(); if (labels) labels2d(); } }

// ----------------------------------------------------------------------------- tray
module tray() {
  difference() {
    union() {
      translate([0, 0, zf - floor_t]) linear_extrude(floor_t) outline();
      // walls up to the component side of the board
      translate([0, 0, zf - e]) linear_extrude(zs - zf + e) difference() { outline(); cavity2d(); }
      // raised outer half of the side walls (joint)
      translate([0, 0, zs - e]) linear_extrude(lap_h + e) intersection() {
        outline();
        union() { translate([ox0, oy0 + corner_r]) square([hw, oy1 - oy0 - 2 * corner_r]);
                  translate([ox1 - hw, oy0 + corner_r]) square([hw, oy1 - oy0 - 2 * corner_r]); }
      }
      // ledges carrying the board (none at the USB end: solder tabs of the socket)
      translate([0, 0, zf - e]) linear_extrude(back_h + e) {
        translate([x0, y0]) square([gap + 1.0, y1 - y0]);
        translate([x1 - gap - 1.0, y0]) square([gap + 1.0, y1 - y0]);
        translate([x0, pcb_y - 1.0]) square([x1 - x0, gap + 1.0]);
      }
      // posts with locating pins for the two free holes in the board
      for (c = pin_c) { translate([c[0], c[1], zf - e]) cylinder(d = 4.2, h = back_h + e);
                        translate([c[0], c[1], -e]) cylinder(d = pin_d, h = pcb_t + 0.6);
                        translate([c[0], c[1], pcb_t + 0.6 - 2 * e]) cylinder(d1 = pin_d, d2 = pin_d - 0.6, h = 0.3); }
    }
    // USB plug
    translate([usb_x - usb_o[0] / 2, oy0 - 1, zs + usb_cz - usb_o[1] / 2]) cube([usb_o[0], wall + 1.5, 20]);
    // snap grooves
    for (s = snap_l) translate([ox0 + hw + e, s[0] - 0.3, snap_z]) mirror([1, 0, 0]) ridge(s[1] + 0.6, snap + 0.1);
    for (s = snap_r) translate([ox1 - hw - e, s[0] - 0.3, snap_z]) ridge(s[1] + 0.6, snap + 0.1);
    bed_chamfer(zf - floor_t, 1) outline();
  }
}

// ----------------------------------------------------------------------------- lid
module lid() {
  ix0 = ox0 + hw + fit;  ix1 = ox1 - hw - fit;     // outer faces of the inner wall halves
  difference() {
    union() {
      translate([0, 0, zc]) linear_extrude(top_t) outline();
      // full walls above the joint
      translate([0, 0, zs + lap_h + 0.1]) linear_extrude(zc - zs - lap_h - 0.1 + e)
        difference() { outline(); cavity2d(); }
      // inner halves of the side walls + USB end wall down to the board; they stop where the front plate begins,
      // because the plate is wider than the board
      translate([0, 0, zs + 0.1]) linear_extrude(lap_h + e) difference() {
        intersection() { outline(); translate([ix0, oy0]) square([ix1 - ix0, plate_y0 - oy0]); }
        cavity2d();
      }
      // snap ridges
      for (s = snap_l) translate([ix0 + e, s[0], snap_z]) mirror([1, 0, 0]) ridge(s[1], snap + fit);
      for (s = snap_r) translate([ix1 - e, s[0], snap_z]) ridge(s[1], snap + fit);
      // hold-down ribs on the board edges (the end wall at the cassette port holds the board down as well)
      for (y = [5.5, 13.0]) {
        translate([x0 - e, y, zs + 0.15]) cube([gap + 1.0, 2, front_h]);
        translate([x1 - gap - 1.0 + e, y, zs + 0.15]) cube([gap + 1.0, 2, front_h]);
      }
    }
    // openings in the plate
    translate([0, 0, zc - e]) linear_extrude(top_t + 1) openings2d();
    // DIN socket: remove the end wall as well
    translate([0, 0, zs - 1]) linear_extrude(front_h + 2) din2d();
    // USB plug (open towards the joint)
    translate([usb_x - usb_o[0] / 2, oy0 - 1, zs - 1]) cube([usb_o[0], wall + 1.5, usb_cz + usb_o[1] / 2 + 1]);
    // symbols (debossed)
    if (labels) translate([0, 0, zc + top_t - label_d]) linear_extrude(label_d + e) labels2d();
    bed_chamfer(zc + top_t, -1) lid_bed2d();
  }
}

// ----------------------------------------------------------------------------- board dummy (fit check)
module board() {
  color("purple") difference() { cube([pcb_x, pcb_y, pcb_t]); for (c = pin_c) translate([c[0], c[1], -1]) cylinder(d = 2.03, h = 4); }
  color("dimgray") { translate([din_x[0], din_y, pcb_t]) cube([din_x[1] - din_x[0], pcb_y - din_y, h_din]);     // DIN socket
                     translate([plate_x[0], pcb_y - plate_in - 0.2, pcb_t]) cube([plate_x[1] - plate_x[0], plate_t, h_din]); }
  color("silver") translate([usb_x - 3.75, -1.0, pcb_t]) cube([7.5, 5.6, h_usb]);                // Micro-USB socket
  color("dimgray") translate([usb_x - 5.5, -10, pcb_t + usb_cz - 3.25]) cube([11, 8.0, 6.5]);    // USB plug housing
  color("silver") translate([sw_c[0] - 3.6, sw_c[1] - 2.1, pcb_t]) cube([7.2, 4.2, 1.6]);        // slide switch
  color("black")  translate([sw_c[0] - 0.75 + 1.0, sw_c[1] - 0.75, pcb_t]) cube([1.5, 1.5, h_sw]);
  color("black")  { translate([4.5, 7.6, pcb_t]) cube([6.2, 4.0, 1.75]);                         // CH340N
                    translate([13.8, 17.3, pcb_t]) cube([6.2, 4.0, 1.75]); }                     // ATtiny412
  color("white")  for (c = led_c) translate([c[0] - 0.4, c[1] - 0.8, pcb_t]) cube([0.8, 1.6, 0.6]);            // LED
  color("silver") { translate([3.5, pcb_y - 19, -h_back]) cube([13.5, 17, h_back - 0.1]);                      // DIN solder joints
                    translate([usb_x - 4.2, 1.0, -1.0]) cube([8.4, 4.0, 0.9]); }                               // USB tabs
}
module board_fit() { difference() { board(); for (c = pin_c) translate([c[0], c[1], -10]) cylinder(d = 4.6, h = 10); } }

if (part == "tray") translate([0, 0, back_h + floor_t]) tray();
else if (part == "lid") translate([0, 0, zc + top_t]) rotate([0, 180, 0]) translate([-pcb_x, 0, 0]) lid();
else if (part == "lidview") lid();
else if (part == "fitcheck") intersection() { union() { tray(); lid(); } board_fit(); }
else if (part == "exploded") { color("gainsboro") tray(); board(); color("gainsboro") translate([0, 0, 22]) lid(); }
else { color("gainsboro") tray(); board(); color("gainsboro", 0.85) lid(); }
