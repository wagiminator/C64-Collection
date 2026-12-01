// ===================================================================================
// Case for the C64 DiskMaster64 USB stick (github.com/wagiminator/C64-Collection/C64_DiskMaster64)
// Tray + lid, both printable without supports on an FDM printer (0.4 mm nozzle, 0.2 mm layers).
// The soldered IEC cable is held by a cable tie (2.5 mm) sitting in a pocket at the cable exit.
//   part = "tray"  -> print as exported (floor on the bed)
//   part = "lid"   -> exported upside down (outer face on the bed)
//   part = "assembly" / "exploded" / "lidview" / "fitcheck" -> preview only
// Coordinates: X = across the board, Y = along the board (USB plug at Y < 0, cable at Y max),
// Z = 0 at the solder side of the PCB. Board (gerber) coordinates map as  X = -y_gerber,  Y = x_gerber.
// ===================================================================================
part = "assembly";

/* [Board] */
pcb_x   = 15.24;      // board width
pcb_y   = 20.32;      // board length
pcb_t   = 1.6;        // board thickness
gap     = 0.3;        // clearance at the long sides of the board
gap_y   = 0.2;        // clearance at both ends (the board is held lengthwise between front wall and cable wall)

/* [Component heights] */
h_top   = 3.3;        // tallest thing under the lid: the soldered wires (button 2.0 mm, USB pins about 3 mm)
h_back  = 1.5;        // tallest solder joint on the solder side (USB lugs and pins)
shell_w = 12.0;       // USB-A plug shell: width
shell_h = 4.5;        //   height above the board (only used for the preview)
shell_in = 2.0;       //   the shell reaches this far onto the board
shell_cl = 0.3;       //   clearance around the shell

/* [Cable] */
cable_d = 5.0;        // outer diameter of the IEC cable
tie_w   = 2.5;        // width of the cable tie
tie_t   = 1.1;        // thickness of its strap
head_l  = 4.6;        // size of its head along the cable

/* [Shell] */
wall    = 1.6;        // wall thickness (all walls, floor and lid)
floor_t = 1.6;
top_t   = 1.6;
air     = 0.3;
back_h  = h_back + air;
front_h = h_top + air;
lap_h   = 2.4;        // height of the overlapping joint
fit     = 0.15;       // clearance between tray and lid
snap    = 0.25;       // height of the snap ridges
corner_r = 1.8;       // radius of the outer corners
bed_ch  = 0.2;        // chamfer on all edges lying on the print bed (elephant foot compensation)

/* [Component positions] */
usb_x   = 7.62;               // centre of the USB plug
boot_c  = [2.03, 9.53];  boot_d = 3.0;           // BOOT button: recessed, reached with a pen through this hole
led_c   = [[3.55, 15.11], [11.68, 15.11]];       // PWR, BUSY
led_d   = 2.0;                // light hole above each LED
cable_x = 7.62;               // the cable leaves in the middle (notch in the board)

$fn = 48;
e = 0.01;

rib_t   = 1.6;                                     // wall between board and cable tie pocket
pocket  = tie_w + 0.5;                             // length of the pocket for the strap
ring_r  = cable_d / 2 + tie_t + 0.1;               // strap around the cable

x0 = -gap;             x1 = pcb_x + gap;           // cavity
y0 = -gap_y;           y1 = pcb_y + gap_y + rib_t + pocket;
yr = pcb_y + gap_y;                                // board side of the rib
ox0 = x0 - wall;       ox1 = x1 + wall;            // outer
oy0 = y0 - wall;       oy1 = y1 + wall;
zf  = -back_h;                                     // inner floor
zs  = pcb_t;                                       // split plane = component side of the board = cable axis
zc  = pcb_t + front_h;                             // inner ceiling
hw  = wall / 2;

module outline() {
  hull() for (x = [ox0 + corner_r, ox1 - corner_r], y = [oy0 + corner_r, oy1 - corner_r]) translate([x, y]) circle(corner_r);
}
module cavity2d() { translate([x0, y0]) square([x1 - x0, y1 - y0]); }
module rib2d()    { translate([x0 - e, yr]) square([x1 - x0 + 2 * e, rib_t]); }
module head2d() {                                  // room for the head of the cable tie, beside the cable (at high X)
  xa = cable_x + cable_d / 2 + tie_t - 0.4;
  translate([xa, yr + rib_t + pocket / 2 - head_l / 2]) square([x1 - xa, head_l]);
}
module shell2d(l) { translate([usb_x - shell_w / 2 - shell_cl, oy0 - 1]) square([shell_w + 2 * shell_cl, l - oy0 + 1]); }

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
snap_s = [[3.5, 8], [15.5, 8]];                    // both side walls [start, length]
snap_z = zs + lap_h / 2;

module cable_cut(d, ya, yb) { translate([cable_x, ya, zs]) rotate([-90, 0, 0]) cylinder(d = d, h = yb - ya); }
module cable_cuts() {
  cable_cut(cable_d + 0.4, yr - 1, yr + rib_t + e);                       // through the rib, loose
  cable_cut(cable_d, y1 - e, oy1 + 1);                                    // through the end wall, snug
  cable_cut(2 * ring_r, yr + rib_t, y1);                                  // groove for the strap in floor and lid
}
module openings2d() {                              // everything that goes through the lid plate
  shell2d(shell_in + shell_cl + 0.2);
  translate(boot_c) circle(d = boot_d);
  for (c = led_c) translate(c) circle(d = led_d);
}
module lid_bed2d() { difference() { outline(); openings2d(); } }

// ----------------------------------------------------------------------------- tray
module tray() {
  difference() {
    union() {
      translate([0, 0, zf - floor_t]) linear_extrude(floor_t) outline();
      // walls up to the component side of the board, wall between board and cable tie pocket
      translate([0, 0, zf - e]) linear_extrude(zs - zf + e) { difference() { outline(); cavity2d(); } rib2d(); }
      // raised outer half of the side walls (joint)
      translate([0, 0, zs - e]) linear_extrude(lap_h + e) intersection() {
        outline();
        union() { translate([ox0, oy0 + corner_r]) square([hw, oy1 - oy0 - 2 * corner_r]);
                  translate([ox1 - hw, oy0 + corner_r]) square([hw, oy1 - oy0 - 2 * corner_r]); }
      }
      // ledges carrying the board: along the sides (not at the USB lugs and the cable pads), at the front between the lugs
      translate([0, 0, zf - e]) linear_extrude(back_h + e) {
        translate([x0, 4.6]) square([gap + 1.0, 13.0]);
        translate([x1 - gap - 1.0, 4.6]) square([gap + 1.0, 13.0]);
        translate([3.4, y0]) square([8.44, gap_y + 0.9]);
      }
    }
    // USB plug: its shell lies on the board and passes over the front wall
    translate([usb_x - shell_w / 2 - shell_cl, oy0 - 1, zs - 0.2]) cube([shell_w + 2 * shell_cl, wall + 2, 20]);
    // cable and cable tie
    cable_cuts();
    translate([0, 0, zf]) linear_extrude(20) head2d();
    // snap grooves
    for (s = snap_s) { translate([ox0 + hw + e, s[0] - 0.3, snap_z]) mirror([1, 0, 0]) ridge(s[1] + 0.6, snap + 0.1);
                       translate([ox1 - hw - e, s[0] - 0.3, snap_z]) ridge(s[1] + 0.6, snap + 0.1); }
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
      // inner halves of the side walls + end walls down to the board
      translate([0, 0, zs + 0.1]) linear_extrude(lap_h + e) difference() {
        intersection() { outline(); translate([ix0, oy0]) square([ix1 - ix0, oy1 - oy0]); }
        cavity2d();
      }
      // upper half of the wall between board and cable tie pocket
      translate([0, 0, zs + 0.1]) linear_extrude(front_h - 0.1 + e) rib2d();
      // snap ridges
      for (s = snap_s) { translate([ix0 + e, s[0], snap_z]) mirror([1, 0, 0]) ridge(s[1], snap + fit);
                         translate([ix1 - e, s[0], snap_z]) ridge(s[1], snap + fit); }
      // hold-down ribs on the board edges, at spots without components
      for (r = [[x0, 4.4, 1.6], [x0, 14.2, 1.8], [x1 - gap - 1.0, 6.5, 2], [x1 - gap - 1.0, 14.2, 1.8]])
        translate([r[0], r[1], zs + 0.15]) cube([gap + 1.0, r[2], front_h]);
    }
    // openings in the plate
    translate([0, 0, zc - e]) linear_extrude(top_t + 1) openings2d();
    // USB plug: open front wall
    translate([0, 0, zs - 1]) linear_extrude(front_h + 1 + e) shell2d(y0 + e);
    // cable and cable tie
    cable_cuts();
    translate([0, 0, zs]) linear_extrude(front_h) head2d();
    bed_chamfer(zc + top_t, -1) lid_bed2d();
  }
}

// ----------------------------------------------------------------------------- board dummy (fit check)
module board() {
  color("purple") difference() { cube([pcb_x, pcb_y, pcb_t]); translate([5.08, pcb_y - 2.03, -1]) cube([5.08, 3, 4]); }
  color("silver") translate([usb_x - shell_w / 2, -14.95, pcb_t]) cube([shell_w, 14.95 + shell_in, shell_h]);   // USB-A plug
  color("dimgray") translate([usb_x - 5, shell_in, pcb_t]) cube([10, 2.6, 3.0]);                               // its pins
  color("silver") for (x = [1.72, 13.52]) translate([x - 1.2, 0.5, -h_back]) cube([2.4, 3.4, h_back + pcb_t + 1.5]);  // lugs
  color("silver") translate([boot_c[0] - 1.5, boot_c[1] - 2, pcb_t]) cube([3.0, 4.0, 1.5]);                    // BOOT button
  color("black")  translate([boot_c[0], boot_c[1], pcb_t]) cylinder(d = 1.6, h = 2.0);
  color("black")  translate([5.1, 8.0, pcb_t]) cube([3.1, 3.1, 1.1]);                                          // CH552E
  color("white")  for (c = led_c) translate([c[0] - 0.4, c[1] - 0.8, pcb_t]) cube([0.8, 1.6, 0.6]);            // LEDs
  color("lightgray") translate([cable_x, pcb_y - 2.0, zs]) rotate([-90, 0, 0]) cylinder(d = cable_d, h = 22);  // cable
  color("black")  translate([cable_x, yr + rib_t + 0.25, zs]) rotate([-90, 0, 0])                              // cable tie
    difference() { cylinder(r = cable_d / 2 + tie_t, h = tie_w); translate([0, 0, -1]) cylinder(d = cable_d, h = tie_w + 2); }
  color("black")  translate([cable_x + cable_d / 2 + tie_t - 0.3, yr + rib_t + pocket / 2 - 2.2, zs - 1.7]) cube([4.2, 4.4, 3.4]);
  for (p = [[1.27, "black"], [3.81, "red"], [11.43, "green"], [13.97, "yellow"]])                              // wires
    color(p[1]) translate([p[0], 19.05, pcb_t]) cylinder(d = 1.2, h = h_top);
}
module board_fit() { board(); }

if (part == "tray") translate([0, 0, back_h + floor_t]) tray();
else if (part == "lid") translate([0, 0, zc + top_t]) rotate([0, 180, 0]) translate([-pcb_x, 0, 0]) lid();
else if (part == "lidview") lid();
else if (part == "fitcheck") intersection() { union() { tray(); lid(); } board_fit(); }
else if (part == "exploded") { color("gainsboro") tray(); board(); color("gainsboro") translate([0, 0, 14]) lid(); }
else { color("gainsboro") tray(); board(); color("gainsboro", 0.85) lid(); }
