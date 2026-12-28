// Draw the layers for every option in config/traits.json, plus the closed box, from the shapes below.
// Existing files are kept, so hand-edited art is never overwritten. Pass --force to redraw everything.
import { existsSync, mkdirSync } from "node:fs";
import path from "node:path";
import sharp from "sharp";
import { ROOT, categories, fail, layerFile } from "./lib.mjs";

const force = process.argv.includes("--force");

// ---------------------------------------------------------------- helpers
// Flat colour, thick outline, a little shading clipped inside each shape. All layers share one 1000 x 1000 canvas.
const INK = "#120f12", W = 17, D = 11, CREAM = "#f3ead6";
const st = (w = W) => `stroke="${INK}" stroke-width="${w}" stroke-linejoin="round" stroke-linecap="round"`;
const line = (d, w = D, col = INK) => `<path d="${d}" fill="none" stroke="${col}" stroke-width="${w}" stroke-linejoin="round" stroke-linecap="round"/>`;
let uid = 0;
const cel = (d, fill, inner = "", w = W) => { const id = `c${uid++}`; return `<clipPath id="${id}"><path d="${d}"/></clipPath><path d="${d}" fill="${fill}"/><g clip-path="url(#${id})">${inner}</g><path d="${d}" fill="none" ${st(w)}/>`; };
const P = (d, f) => `<path d="${d}" fill="${f}"/>`;
const at = (x, y, r, s, k = 1) => `<g transform="translate(${x} ${y}) rotate(${r}) scale(${k})">${s}</g>`;
const CLOUD = "M-34 16 C-54 16 -54 -12 -34 -12 C-32 -38 0 -44 10 -24 C26 -36 44 -20 38 -6 C56 -4 54 16 36 16 Z";
const cloud = (x, y, s, fill, w) => `<g transform="translate(${x} ${y}) scale(${s})"><path d="${CLOUD}" fill="${fill}" ${w ? `stroke="${INK}" stroke-width="${w / s}" stroke-linejoin="round"` : ""}/></g>`;

// ------------------------------------------------------------- backgrounds
const flat = (c) => `<rect width="1000" height="1000" fill="${c}"/>`;
const backgrounds = {
  Stone: flat("#dcdad2"), Mist: flat("#c3d0d6"), Sage: flat("#b7c2a8"), Sand: flat("#e6cf9f"), Blush: flat("#e8bdb0"), Slate: flat("#8b919c"), Mustard: flat("#dca63a"), Dusk: flat("#4a4a78"),
  "Sea of Clouds": flat("#7fb0c9") + [[170, 190, 2.6], [820, 300, 2.1], [120, 560, 1.7], [900, 640, 2.4]].map(([x, y, s]) => cloud(x, y, s, "#e9f0ee")).join("") + `<g fill="#e9f0ee">${[[40, 90], [190, 70], [340, 95], [520, 75], [690, 95], [850, 75], [980, 90]].map(([x, r]) => `<circle cx="${x}" cy="890" r="${r}"/>`).join("")}<rect y="890" width="1000" height="110"/></g>`,
  "Golden Hour": flat("#e8893c") + `<circle cx="500" cy="470" r="380" fill="#f2b04c"/><circle cx="500" cy="470" r="270" fill="#f8d274"/>`,
};

// -------------------------------------------------------------- characters
const BODY = "M492 236 C560 204 694 220 726 340 C754 452 716 592 644 664 C592 708 420 710 364 666 C282 602 246 462 272 345 C298 230 430 204 492 236 Z";
const tomato = (c, s, l, pat = "") => {
  const leg = (d, sh) => cel(d, c, P(sh, s));
  return `<ellipse cx="500" cy="884" rx="176" ry="21" fill="${INK}"/>` +
    leg("M396 660 L394 830 C394 842 400 848 412 848 H478 C500 844 496 812 462 804 L466 660 Z", "M440 640 H500 V860 H436 Z") +
    leg("M566 660 L616 790 C622 804 634 806 646 800 L700 774 C714 760 698 736 668 742 L636 650 Z", "M620 640 L660 780 H720 V640 Z") +
    cel("M700 540 C752 536 786 500 804 440 C820 396 884 402 880 456 C870 540 810 606 716 616 Z", c) +
    cel(BODY, c, pat + P("M250 520 C300 640 420 690 560 676 C660 662 720 560 734 440 L780 700 H250 Z", s) + `<circle cx="326" cy="430" r="25" fill="${l}"/>`) +
    cel("M318 548 C240 566 168 640 178 706 C190 752 250 744 272 706 C292 676 340 650 356 610 Z", c);
};
const stripes = (c, w) => ["M300 200 C250 340 250 500 330 700", "M390 200 C340 340 350 520 410 700", "M490 230 C470 360 476 540 494 700", "M590 200 C620 340 610 540 570 700", "M680 210 C740 350 720 520 640 690"].map((d) => line(d, w, c)).join("");
const characters = {
  Red: tomato("#d8392f", "#ab2629", "#f58a72"), Orange: tomato("#e8772e", "#bd5520", "#ffc08a"), Yellow: tomato("#efc23f", "#c9962a", "#fff0b0"), Pink: tomato("#e8788a", "#c05570", "#ffc4cc"),
  Green: tomato("#8fae45", "#6b8a34", "#d3e59a"), Plum: tomato("#83506f", "#613852", "#c391b0"), Peach: tomato("#f0b28c", "#cf8a68", "#ffe2cf"),
  Zebra: tomato("#7f9c3c", "#5f7a2e", "#d3e59a", stripes("#c5cf5a", 24)),
  Heirloom: tomato("#efb23f", "#bf6a2c", "#fff0b0", P("M240 180 H760 V330 C700 300 690 400 640 380 C590 360 570 440 510 410 C450 380 430 460 370 420 C330 400 300 440 240 400 Z", "#d8492f")),
  Ghost: tomato("#eceae4", "#bfc0cb", "#ffffff"),
};

// ---------------------------------------------------------------- clothing
const boot = (c, s, t) => cel("M-42 -64 H40 L40 -8 C78 -8 98 18 92 48 H-46 C-54 30 -48 0 -42 -64 Z", c, P("M-60 30 H100 V60 H-60 Z", INK) + P("M-60 -74 H60 V-46 H-60 Z", t) + P("M-50 -40 H-20 V34 H-60 Z", s)) + line("M-42 -42 H40");
const sneaker = (c, s, sole = CREAM) => cel("M-38 -34 H36 L40 -8 C78 -6 98 18 92 48 H-46 C-54 30 -46 4 -38 -34 Z", c, P("M-60 -40 H-16 V60 H-60 Z", s) + P("M-60 26 H100 V60 H-60 Z", sole)) + line("M-46 25 H90", 9) + line("M14 -6 L30 -16 M30 4 L46 -4", 8);
const sandal = () => cel("M-50 34 H98 V54 H-50 Z", "#a8693a", "", D) + line("M-6 34 L42 6 L70 34", 12);
const feet = (f) => at(424, 814, 0, f) + at(634, 772, -24, f);
const TORSO = "M254 500 C330 606 640 616 744 486 C776 562 762 656 722 726 C640 780 380 784 296 732 C242 662 230 572 254 500 Z";
const FAR = "M712 520 C756 520 784 498 800 470 L880 512 C850 582 796 626 722 632 Z";
const NEAR = "M330 540 C254 552 188 612 170 668 L262 728 C280 698 330 672 366 632 C384 590 370 546 330 540 Z";
const hood = (c, s, x = "") => cel("M238 508 C214 470 236 430 268 424 C300 540 640 556 736 424 C772 440 776 480 756 510 C640 646 340 640 238 508 Z", c, P("M236 500 C340 616 640 624 760 494 V660 H236 Z", s) + x) + line("M668 556 L650 534", 9);
const RIB = "M246 488 C322 596 652 600 750 472 L764 516 C660 648 322 650 238 534 Z";
const rib = (c, stripe) => cel(RIB, c, stripe ? line("M236 514 C322 628 660 630 764 494", 10, stripe) : "");
const HIGH = "M248 462 C322 566 656 566 748 446 C770 476 770 508 758 526 C650 642 330 642 240 540 C230 514 234 486 248 462 Z";
function outfit({ c, s, sl = c, ss = s, cuff = c, t = "", n = "", f = "", neck, over = "", foot }) {
  return feet(foot) +
    cel(FAR, sl, P("M700 600 C780 600 830 560 880 500 V640 H700 Z", ss) + f + P("M782 492 L856 534 L910 500 L810 430 Z", cuff)) + line("M782 492 L856 534") +
    cel(TORSO, c, t + P("M296 700 C420 746 640 738 756 610 V800 H280 Z", s) + over) + neck +
    cel(NEAR, sl, P("M240 740 C270 690 330 660 380 600 V760 H240 Z", ss) + n + P("M184 652 L272 710 L250 780 L130 690 Z", cuff)) + line("M184 652 L272 710") + line("M330 584 C316 600 304 606 290 610", 9);
}
const button = (x, y, c = CREAM, r = 13) => `<circle cx="${x}" cy="${y}" r="${r}" fill="${c}" ${st(9)}/>`;
const PLACKET = "M604 604 C612 660 610 710 600 770";
const hem = (c, a) => P("M230 676 C380 742 640 734 780 640 V800 H230 Z", c) + line("M230 676 C380 742 640 734 780 640", D) + (a ? line("M240 712 C390 768 640 760 770 680", 9, a) : "");
const DENIM = "#4a6a94", DENIM_S = "#35507a";
const camo = [[290, 600, 60, 34], [420, 690, 70, 34], [540, 640, 54, 30], [690, 600, 60, 36], [650, 730, 60, 26], [230, 650, 40, 24], [320, 570, 36, 22], [800, 560, 34, 22]];
const blobs = (list, c, dx = 0, dy = 0) => list.map(([x, y, rx, ry], i) => `<ellipse cx="${x + dx}" cy="${y + dy}" rx="${rx}" ry="${ry}" fill="${c}" transform="rotate(${(i * 47) % 60 - 30} ${x + dx} ${y + dy})"/>`).join("");
const bands = (c, w, ys) => ys.map((y) => line(`M220 ${y} C360 ${y + 74} 640 ${y + 66} 790 ${y - 40}`, w, c)).join("");
const clothing = {
  "Garden Raincoat": outfit({ c: "#e9b23a", s: "#c58a24", foot: boot("#3f6f52", "#2c5340", CREAM), neck: hood("#e9b23a", "#c58a24"),
    over: line(PLACKET) + button(604, 650) + button(606, 708) + cel("M420 652 L540 660 L536 736 C500 742 456 740 424 732 Z", "#e9b23a", "", D) + cel("M412 640 L548 650 L544 684 C500 690 450 686 414 676 Z", "#e9b23a", "", D) + cloud(668, 690, 0.62, CREAM, 8) }),
  "Varsity Jacket": outfit({ c: "#2f6650", s: "#214b3b", sl: CREAM, ss: "#d3c6a8", cuff: "#d9a441", foot: sneaker(CREAM, "#d3c6a8", "#2f6650"), neck: rib("#d9a441", CREAM),
    over: hem("#d9a441", CREAM) + line("M604 604 C612 640 612 660 608 696") + button(606, 640) + line("M430 628 V686 M464 628 L434 656 L468 686", 22, INK) + line("M430 628 V686 M464 628 L434 656 L468 686", 9, CREAM) }),
  "Black Hoodie": outfit({ c: "#3d3b44", s: "#28262e", foot: sneaker("#d8d6cf", "#b3b0a6"), neck: hood("#3d3b44", "#28262e", ""),
    over: cel("M420 672 L590 672 L628 752 H384 Z", "#4c4a55", "", D) + line("M470 606 V660 M546 608 V668", 20) + line("M470 606 V658 M546 608 V666", 7, CREAM) }),
  "Denim Overalls": outfit({ c: CREAM, s: "#d3c6a8", foot: boot("#8a5a35", "#6b4226", "#d9a441"), neck: rib(CREAM), t: bands("#c9584a", 14, [560, 600, 640]), n: ["M210 590 L300 650", "M250 562 L340 620"].map((d) => line(d, 14, "#c9584a")).join(""), f: line("M750 500 L780 620", 14, "#c9584a"),
    over: cel("M210 680 C300 716 350 716 376 700 L388 620 C460 642 560 642 628 612 L648 690 C690 680 730 660 790 610 V820 H210 Z", DENIM, P("M210 740 C400 790 640 780 790 680 V820 H210 Z", DENIM_S), 13) + line("M388 622 L336 556 M628 614 L686 536", 34) + line("M388 622 L336 556 M628 614 L686 536", 13, DENIM) + button(394, 638, "#e8c95a", 12) + button(622, 630, "#e8c95a", 12) + cel("M462 672 H556 V716 C520 730 490 728 462 716 Z", DENIM, "", D) }),
  "Indigo Kimono": outfit({ c: "#39508c", s: "#28396a", foot: sandal(), neck: "", t: [[330, 610], [450, 740], [690, 580], [660, 730]].map(([x, y]) => cloud(x, y, 0.7, "#8fa7d6")).join(""), n: cloud(290, 640, 0.6, "#8fa7d6"),
    over: line("M748 480 C700 580 610 640 500 700", 66) + line("M748 480 C700 580 610 640 500 700", 40, CREAM) + line("M248 494 C330 610 460 660 590 740", 66) + line("M248 494 C330 610 460 660 590 740", 40, CREAM) + cel("M210 640 C380 716 640 706 790 600 V672 C640 772 380 780 230 716 Z", "#c9584a", line("M220 686 C380 748 640 740 790 640", 9, "#f0c9a8"), 13) }),
  "Orange Puffer": outfit({ c: "#e27a35", s: "#b95a22", cuff: "#3d3b44", foot: boot("#3d3b44", "#28262e", "#8b919c"), neck: cel(HIGH, "#e27a35", P("M236 510 C340 620 650 622 764 500 V660 H236 Z", "#b95a22") + line("M238 502 C330 604 650 606 762 486")),
    n: line("M236 588 L316 668") + line("M206 622 L292 694"), f: line("M752 508 L800 606"), over: bands(INK, D, [600, 648, 698]) + line(PLACKET, 13) }),
  "Chef Whites": outfit({ c: "#f2f0ea", s: "#c9c8cf", foot: sneaker("#3d3b44", "#28262e"), neck: cel("M246 488 C322 596 652 600 750 472 L764 516 C660 640 322 642 238 534 Z", "#4f86b8", P("M236 520 C322 626 660 630 764 500 V660 H236 Z", "#35638f")) + cel("M560 596 L540 672 L584 654 L618 680 L612 588 Z", "#4f86b8", "", 13),
    over: line("M660 580 C668 650 664 710 650 780") + [[450, 660], [454, 716], [540, 706], [612, 712]].map(([x, y]) => button(x, y, "#3d3b44", 9)).join("") }),
  "Camo Jacket": outfit({ c: "#7d8b5a", s: "#5f6c43", foot: boot("#6b4d35", "#4d3625", "#b79a6a"), neck: hood("#7d8b5a", "#5f6c43", blobs([[300, 520, 40, 24], [480, 590, 50, 22], [660, 540, 44, 24]], "#454f35")), t: blobs(camo, "#454f35") + blobs(camo, "#b5a878", 62, -44), n: blobs(camo, "#454f35", -20, 10) + blobs(camo, "#b5a878", -60, 60), f: blobs(camo, "#454f35", 0, 20),
    over: line(PLACKET) + cel("M410 660 L530 668 L526 742 C480 746 440 742 414 734 Z", "#7d8b5a", "", D) + line("M412 688 L528 696") }),
  "Striped Sweater": outfit({ c: "#c94f4a", s: "#9c3839", cuff: CREAM, foot: sneaker("#c9584a", "#9c3839"), neck: cel(HIGH, CREAM, P("M236 520 C340 630 650 632 764 510 V660 H236 Z", "#d3c6a8") + ["M300 516 L286 590", "M380 546 L372 620", "M470 560 V636", "M560 558 L568 634", "M640 538 L660 606", "M706 506 L734 560"].map((d) => line(d, 7)).join("")),
    t: bands(CREAM, 24, [604, 664, 724]), n: ["M236 574 L330 668", "M200 606 L300 704"].map((d) => line(d, 22, CREAM)).join(""), f: line("M744 500 L786 620", 22, CREAM) }),
  "Samurai Armor": outfit({ c: "#7a2a33", s: "#571c25", sl: "#3d3b44", ss: "#28262e", cuff: "#e0b545", foot: boot("#3d3b44", "#28262e", "#e0b545"), neck: cel(RIB, "#e0b545", P("M236 520 C322 630 660 634 764 504 V660 H236 Z", "#b58a2c")),
    over: [604, 652, 700].map((y, j) => Array.from({ length: 13 }, (_, i) => { const x = 226 + i * 46 + (j % 2) * 23, q = y + Math.sin(((x - 226) / 560) * Math.PI) * 30; return cel(`M${x} ${q} h46 v46 q-23 14 -46 0 Z`, "#7a2a33", "", 8) + `<circle cx="${x + 23}" cy="${q + 22}" r="6" fill="#e0b545"/>`; }).join("")).join("") + button(560, 640, "#e0b545", 34) + cloud(558, 644, 0.42, "#7a2a33"),
    n: P("M340 530 L190 610 L230 660 L380 620 Z", "#7a2a33") + line("M206 618 L340 650") + line("M260 566 L360 612", 9, "#e0b545") }),
};

// ------------------------------------------------------------------ mouths
const mouths = {
  "Open Smile": `<path d="M588 446 C600 462 624 462 636 444 C638 476 620 490 608 486 C594 482 588 466 588 446 Z" fill="${INK}" ${st(7)}/>${P("M603 477 C609 470 620 470 625 475 C620 484 610 486 603 477 Z", "#f08a7c")}`,
  Smile: line("M586 452 C598 472 626 472 638 448", 12),
  Flat: line("M592 462 L634 458", 12),
  Frown: line("M588 474 C598 454 626 452 638 468", 12),
  Fang: line("M584 456 C602 468 622 466 642 448", 12) + `<path d="M614 465 L622 484 L632 460 Z" fill="#fff" ${st(6)}/>`,
  Grin: cel("M578 448 H648 C648 478 632 490 612 490 C592 490 578 476 578 448 Z", "#fff8ea", line("M578 467 H650 M600 446 V492 M624 446 V492", 6), 10),
  Tongue: line("M584 454 C598 468 626 468 642 450", 12) + cel("M606 464 H632 V482 C632 496 606 496 606 482 Z", "#f08a9a", "", 8),
  Shocked: `<ellipse cx="612" cy="466" rx="17" ry="22" fill="${INK}"/>${P("M602 478 C608 470 618 470 622 478 C616 486 608 486 602 478 Z", "#f08a7c")}`,
  "Basil Sprig": line("M592 460 L632 458", 12) + line("M624 459 C660 470 690 474 720 466", 12) + cel("M700 468 C706 436 738 424 768 434 C762 462 734 480 700 468 Z", "#5d8c3e", "", 9) + cel("M700 470 C720 494 750 498 770 482 C756 462 728 456 700 470 Z", "#3e6832", "", 9),
  Wavy: line("M578 462 q10 -14 20 0 t20 0 t20 0", 12),
};

// -------------------------------------------------------------------- eyes
const both = (f) => [[540, 412], [660, 404]].map(([x, y], i) => `<g transform="translate(${x} ${y})">${f(i)}</g>`).join("");
const star = (r) => "M" + Array.from({ length: 10 }, (_, i) => { const a = -Math.PI / 2 + (i * Math.PI) / 5, q = i % 2 ? r * 0.48 : r; return `${(q * Math.cos(a)).toFixed(1)} ${(q * Math.sin(a)).toFixed(1)}`; }).join("L") + "Z";
const half = `<path d="M-20 0 H20 C18 26 -16 28 -20 0 Z" fill="${INK}"/>` + line("M-29 0 H29", 12);
const eyes = {
  "Half-Lidded": both(() => half),
  Dots: both(() => `<ellipse rx="14" ry="17" fill="${INK}"/>`),
  Wink: both((i) => (i ? line("M-22 4 C-10 -12 10 -12 22 4", 12) : `<ellipse rx="14" ry="17" fill="${INK}"/>`)),
  Sleepy: both(() => line("M-24 -2 C-12 14 12 14 24 -2", 12)),
  Angry: both((i) => `<ellipse cy="6" rx="14" ry="15" fill="${INK}"/>` + line(i ? "M-26 -8 L24 -26" : "M-24 -26 L26 -8", 14)),
  Wide: both(() => `<circle r="29" fill="#fff8ea" ${st(10)}/><circle cx="4" r="10" fill="${INK}"/>`),
  Starry: both(() => `<path d="${star(31)}" fill="#f4cf4e" ${st(9)}/>`),
  "Round Glasses": both(() => `<circle r="40" fill="#e8f1ee" fill-opacity=".75" ${st(11)}/><ellipse cx="2" cy="2" rx="12" ry="15" fill="${INK}"/>`) + line("M580 406 Q600 394 621 402 M500 410 L440 398", 11),
  Shades: line("M430 392 L500 400", 13) + cel("M490 384 L588 380 C592 424 570 446 542 446 C510 446 490 424 490 384 Z", "#2b2a31", P("M504 388 L530 386 L510 430 Z", "#77758a"), 12) + cel("M612 378 L706 372 C710 414 690 438 664 438 C634 438 612 418 612 378 Z", "#2b2a31", P("M626 382 L650 380 L632 424 Z", "#77758a"), 12) + line("M584 386 L616 384", 13),
  Dizzy: both(() => line("M-18 -16 L18 16 M18 -16 L-18 16", 13)),
};

// -------------------------------------------------------------------- hair
const stem = (g, s) => cel("M462 252 C470 206 462 160 432 122 C446 92 494 88 508 112 C540 160 548 206 546 252 C520 270 486 270 462 252 Z", g, P("M500 100 C526 160 524 210 516 270 H560 V100 Z", s));
const nub = (g, s) => cel("M470 244 C474 214 470 190 456 166 C468 146 504 144 516 162 C534 190 540 216 538 244 C518 258 490 258 470 244 Z", g, P("M504 150 C522 190 520 220 512 260 H550 V150 Z", s));
const mop = (g, s, top = stem) =>
  cel("M470 226 C400 150 280 150 214 226 C290 226 330 262 440 268 Z", g, P("M210 230 C300 210 380 240 470 250 V290 H210 Z", s)) + line("M410 222 C360 196 310 192 270 204", 9) +
  cel("M530 226 C600 140 730 146 790 236 C712 226 670 262 560 268 Z", g, P("M800 240 C700 206 640 240 540 250 V290 H800 Z", s)) + line("M596 216 C650 184 700 186 738 208", 9) + fringe(g, s) + top(g, s);
const fringe = (g, s) =>
  cel("M452 232 C360 230 290 290 292 392 C350 340 420 350 482 268 Z", g, P("M290 400 C340 310 420 310 490 250 V400 Z", s)) + line("M426 268 C376 284 344 310 328 340", 9) +
  cel("M540 236 C630 232 700 280 716 372 C650 326 588 340 524 268 Z", g, P("M720 380 C660 300 600 310 530 262 L520 300 L620 400 Z", s)) + line("M568 266 C620 280 654 302 674 326", 9) +
  cel("M456 240 C430 300 440 350 492 392 C548 350 566 300 548 238 Z", g, P("M510 230 C530 300 520 350 492 396 H580 V230 Z", s)) + line("M497 280 C500 304 498 326 494 344", 9);
const star5 = (g, s) => [[-88, 1], [-46, .92], [0, 1], [46, .92], [88, 1]].map(([r, k]) => at(502, 246, r, cel("M-24 0 C-40 50 -30 92 0 124 C30 92 40 50 24 0 Z", g, P("M4 0 C16 50 10 90 0 126 H40 V0 Z", s)), k)).join("");
const G = "#5d8c3e", GS = "#3e6832";
const spike = (d, sh) => cel(d, G, P(sh, GS));
const hairs = {
  "Leafy Mop": mop(G, GS),
  "Short Crop": star5(G, GS) + nub(G, GS),
  Spiky: spike("M286 330 C250 250 226 190 238 108 C300 150 350 200 380 270 Z", "M286 340 C290 270 270 190 238 100 L390 280 Z") + spike("M720 326 C760 250 782 190 764 108 C704 150 654 200 624 270 Z", "M720 340 C750 260 772 200 764 100 L790 300 Z") + spike("M362 280 C342 200 346 130 384 62 C430 120 454 180 458 260 Z", "M400 290 C420 210 410 130 384 56 L470 270 Z") + spike("M640 280 C664 200 660 130 622 62 C574 120 550 180 546 260 Z", "M620 290 C650 210 644 130 622 56 L680 280 Z") + spike("M436 262 C430 170 460 90 502 30 C546 90 572 170 566 262 Z", "M510 270 C530 180 524 100 502 24 L590 270 Z") +
    cel("M272 376 C268 280 380 222 500 222 C620 222 734 270 730 366 C700 336 672 330 650 350 C620 318 590 320 566 346 C540 316 506 318 488 348 C460 318 428 322 408 352 C380 324 346 330 330 360 C308 344 290 350 272 376 Z", G, P("M272 380 C330 300 660 290 730 370 V400 H272 Z", GS)),
  Sprout: star5(G, GS) + line("M502 236 C496 180 510 130 502 76", 40) + line("M502 236 C496 180 510 130 502 76", 14, G) + cel("M500 92 C470 30 400 16 346 40 C370 96 440 122 500 92 Z", G, P("M346 44 C410 60 460 80 500 90 V130 H346 Z", GS)) + cel("M504 92 C534 26 606 14 660 42 C634 98 566 122 504 92 Z", G, P("M660 46 C600 60 550 80 504 92 V130 H660 Z", GS)),
  "Tomato Flower": star5(G, GS) + at(502, 180, 0, [0, 72, 144, 216, 288].map((r) => `<g transform="rotate(${r})">${cel("M-24 -14 C-52 -60 -30 -104 0 -122 C30 -104 52 -60 24 -14 Z", "#f4cf4e", P("M4 -10 C24 -60 14 -100 0 -124 H60 V0 Z", "#d9a52e"))}</g>`).join("") + `<circle r="28" fill="#e27a35" ${st(13)}/>`),
  "Autumn Leaves": mop("#d9822f", "#a85722", (g) => stem("#8a5a35", "#6b4226")),
  "Straw Hat": cel("M170 330 C200 262 330 250 500 250 C670 250 800 256 832 322 C800 372 660 356 500 356 C340 356 204 382 170 330 Z", "#e3bf6b", P("M170 336 C300 330 700 326 832 326 V390 H170 Z", "#bb9343")) + cel("M306 292 C306 170 390 122 500 122 C610 122 694 168 696 288 C600 318 400 320 306 292 Z", "#e3bf6b", P("M300 250 C400 280 600 278 700 246 V330 H300 Z", "#c9473a") + line("M300 250 C400 280 600 278 700 246") + line("M400 150 C390 180 386 210 388 236 M500 130 V244 M600 150 C610 180 614 210 612 236", 8, "#bb9343")) + at(660, 226, 38, cel("M0 0 C-10 -50 20 -90 60 -100 C76 -50 50 -6 0 0 Z", G, "", 13)),
  Beanie: nub(G, GS) + cel("M262 330 C256 200 370 176 500 176 C630 176 746 198 738 322 Z", "#4f86b8", P("M600 170 C690 200 720 260 720 330 H760 V170 Z", "#35638f") + line("M370 206 C340 240 330 280 330 320 M500 180 V320 M620 200 C656 240 664 280 662 316", 9)) + cel("M250 312 C400 276 610 272 752 302 C764 330 762 356 754 376 C610 340 400 344 250 388 C240 362 240 336 250 312 Z", "#4f86b8", P("M244 360 C400 320 610 318 760 346 V400 H244 Z", "#35638f") + ["M320 298 V368", "M400 286 V354", "M480 280 V348", "M560 280 V346", "M640 286 V352", "M710 296 V364"].map((d) => line(d, 8)).join("")),
  Hachimaki: star5(G, GS) + nub(G, GS) + cel("M716 306 C770 262 810 262 846 282 C822 300 806 314 800 326 C826 336 842 352 850 376 C800 376 756 356 722 334 Z", CREAM, "", 14) + cel("M266 316 C400 282 600 278 732 304 L736 350 C600 324 400 330 262 366 Z", CREAM, P("M262 348 C400 312 600 308 740 332 V380 H262 Z", "#d3c6a8")) + `<circle cx="500" cy="312" r="19" fill="#d8392f"/>`,
  Crown: nub(G, GS) + cel("M300 320 L268 146 L372 226 L430 112 L502 212 L576 108 L632 222 L736 140 L704 312 C590 288 410 292 300 320 Z", "#f0c443", P("M284 268 C400 244 610 240 716 262 V340 H290 Z", "#c9962a") + line("M290 270 C410 244 600 240 716 264", D)) + [[268, 140], [430, 104], [576, 100], [736, 134]].map(([x, y]) => button(x, y, "#f7e08a", 18)).join("") + button(500, 276, "#d8392f", 15),
};

// ------------------------------------------------------------------- hands
const HX = 842, HY = 440;
const pole = (d, c = "#a8693a", w = 40) => `<path d="${d}" fill="none" stroke="${INK}" stroke-width="${w}"/><path d="${d}" fill="none" stroke="${c}" stroke-width="${w - 26}"/>`;
const held = (s, r = 5) => at(HX, HY, r, s);
const fork = (wood, steel) => { const t = "M-58 -330 V-248 Q-58 -210 0 -210 Q58 -210 58 -248 V-330 M0 -340 V-190"; return held(pole("M0 -190 V-36", wood) + pole("M0 152 V330", wood) + line("M-20 330 H20", 12) + line(t, 38) + line(t, 13, steel)); };
const hands = {
  "Garden Fork": fork("#a8693a", "#c9ccd0"),
  "Watering Can": at(848, 326, 0, line("M-44 -52 C-40 -120 50 -120 56 -46", 34) + line("M-44 -52 C-40 -120 50 -120 56 -46", 10, "#6fa3b5") + cel("M56 20 L112 -62 L132 -48 L76 60 Z", "#6fa3b5") + cel("M96 -74 L146 -40 L136 -24 L86 -58 Z", "#c9ccd0", "", 13) + cel("M-66 -50 H66 L74 76 C30 90 -36 90 -78 76 Z", "#6fa3b5", P("M-90 34 H90 V100 H-90 Z", "#4c7d90")) + cloud(-2, 8, 0.7, CREAM, 8)),
  "Ketchup Bottle": at(846, 300, 7, cel("M-14 -170 H14 L20 -118 H-20 Z", CREAM, "", 14) + cel("M-32 -122 H32 V-88 H-32 Z", CREAM, "", 14) + cel("M-30 -88 H30 C62 -66 60 -30 58 8 L52 112 H-52 L-58 8 C-60 -30 -62 -66 -30 -88 Z", "#d8392f", P("M18 -90 H80 V120 H14 Z", "#ab2629") + P("M-80 -18 H80 V62 H-80 Z", CREAM) + line("M-80 -18 H80 M-80 62 H80", 9)) + `<circle cy="24" r="21" fill="#d8392f" ${st(8)}/>` + cel("M-14 8 L0 -8 L14 8 L0 14 Z", G, "", 6)),
  "Tomato Juice": at(846, 326, 6, line("M10 -84 V-150 L52 -172", 30) + line("M10 -84 V-150 L52 -172", 9, "#fff") + cel("M-56 -60 L-30 -96 H36 L58 -60 Z", CREAM) + cel("M-56 -60 H58 V84 H-56 Z", CREAM, P("M-60 30 H70 V100 H-60 Z", "#d8392f") + P("M34 -60 H70 V100 H34 Z", "#0002") + line("M-60 30 H70", 9)) + `<circle cx="-4" cy="-14" r="24" fill="#d8392f" ${st(8)}/>` + cel("M-20 -34 L-4 -48 L12 -34 L-4 -26 Z", G, "", 6)),
  "Paper Umbrella": held(pole("M0 -200 V-36") + pole("M0 152 V300") + cel("M0 -368 C-70 -340 -122 -270 -132 -196 C-108 -214 -84 -214 -66 -196 C-46 -214 -20 -214 0 -196 C20 -214 46 -214 66 -196 C84 -214 100 -214 112 -200 C104 -272 66 -340 0 -368 Z", "#c94f4a", P("M20 -380 C80 -320 100 -260 100 -180 H140 V-380 Z", "#9c3839") + line("M0 -368 C-40 -310 -62 -250 -66 -196 M0 -368 V-196 M0 -368 C36 -310 60 -250 66 -196", 9) + line("M-124 -240 C-60 -270 60 -270 110 -240", 13, CREAM)) + line("M0 -368 V-392", 18) + line("M-20 300 H20", 12), 2),
  "Paper Lantern": held(pole("M0 -60 V-36") + pole("M0 152 V300") + line("M-20 300 H20", 12) + `<g transform="translate(-40 -8)">` + line("M22 -238 C22 -276 58 -276 58 -238", 11) + cel("M4 -238 H76 V-216 H4 Z", "#d9a441", "", D) + cel("M8 -216 H72 C120 -190 120 -90 72 -62 H8 C-36 -90 -36 -190 8 -216 Z", "#f3c04e", P("M70 -220 C96 -180 96 -100 70 -60 H130 V-220 Z", "#d9902f") + line("M-30 -172 C10 -160 70 -160 116 -172 M-30 -106 C10 -94 70 -94 116 -106", 7)) + cel("M4 -62 H76 V-42 H4 Z", "#d9a441", "", D) + cloud(38, -134, 0.72, "#c94f4a", 8) + "</g>", 3),
  Katana: held(cel("M-20 -34 V-74 H20 V-34 Z", "#3d3b44") + cel("M-46 -92 H46 V-70 H-46 Z", "#d9a441", "", 13) + cel("M-17 -92 C-20 -200 -10 -300 22 -386 C34 -300 28 -190 19 -92 Z", "#dfe3e6", P("M6 -92 C2 -200 12 -300 24 -390 H60 V-92 Z", "#a9b0b8")) + pole("M0 152 V206", "#3d3b44", 44) + line("M-20 206 H20", 14), 8),
  "Dango Skewer": held(pole("M0 -330 V-36", "#d9b27a", 32) + pole("M0 152 V210", "#d9b27a", 32) + line("M-16 -330 H16 M-16 210 H16", 11) + [[-262, "#e8a0ac", "#c97a8a"], [-178, CREAM, "#d3c6a8"], [-94, "#94b05a", "#6f8a40"]].map(([y, c, s]) => `<g transform="translate(0 ${y})">${cel("M-48 0 A48 44 0 1 1 48 0 A48 44 0 1 1 -48 0 Z", c, P("M-60 14 C-20 34 30 24 44 -30 L70 60 H-60 Z", s))}</g>`).join("")),
  "Cloud Balloon": line("M842 404 C850 360 834 300 844 236", D) + at(844, 176, 0, cel("M-15 56 L0 30 L15 56 Z", "#f2f0ea", "", 13) + `<g transform="scale(1.9)"><path d="${CLOUD}" fill="#f2f0ea"/><clipPath id="cb"><path d="${CLOUD}"/></clipPath><path clip-path="url(#cb)" d="M-60 6 H60 V30 H-60 Z" fill="#bfc9d8"/><path d="${CLOUD}" fill="none" ${st(9)}/></g>` + line("M-34 -4 v8 M10 -4 v8", 12) + line("M-20 8 C-14 16 -8 16 -2 8", 9)),
  "Golden Fork": fork("#7a2a33", "#f0c443"),
};

// -------------------------------------------------------------------- box
const box = () => {
  const RED = "#d8392f", BOOT = "#3f6f52", BOOT_S = "#2c5340";
  const K = "#cf9d62", KS = "#a97742", KL = "#e2ba83";
  const b = "M-42 -64 H40 L40 -8 C78 -8 98 18 92 48 H-46 C-54 30 -48 0 -42 -64 Z";
  const bt = () => cel(b, BOOT, `<path d="M-60 30 H100 V60 H-60 Z" fill="${INK}"/><path d="M-60 -74 H60 V-46 H-60 Z" fill="${CREAM}"/><path d="M-50 -40 H-20 V34 H-60 Z" fill="${BOOT_S}"/>`) + line("M-42 -42 H40");
  const leg = (x, y, h) => cel(`M${x - 30} ${y} H${x + 30} V${y + h} H${x - 30} Z`, RED);
  return `<rect width="1000" height="1000" fill="#c9473a"/><ellipse cx="500" cy="900" rx="210" ry="22" fill="${INK}"/>` +
    leg(416, 700, 80) + leg(590, 700, 60) + at(420, 832, 0, bt()) + at(600, 790, -22, bt()) +
    // open top: back flap, dark inside, leaves poking out
    cel("M262 322 L330 226 L664 214 L752 304 Z", KS) + `<path d="M262 322 L752 304 L690 380 H300 Z" fill="${INK}"/>` +
    `<g transform="translate(108 86) scale(.78)">${hairs["Leafy Mop"]}</g>` +
    cel("M262 322 L612 344 L612 728 L280 700 Z", K, `<path d="M250 640 L620 672 V740 H250 Z" fill="${KS}"/>`) +
    cel("M612 344 L752 304 L738 672 L612 728 Z", KS) +
    cel("M262 322 L612 344 L584 420 L206 394 Z", KL) + cel("M612 344 L752 304 L822 372 L676 414 Z", K) +
    // carry slot: somebody is home
    `<g transform="rotate(4 430 494)"><rect x="318" y="454" width="224" height="78" rx="39" fill="${INK}"/>${[386, 474].map((x) => `<path d="M${x - 24} 486 H${x + 24} C${x + 22} 520 ${x - 20} 522 ${x - 24} 486 Z" fill="#fff6e2"/><path d="M${x - 2} 487 H${x + 18} C${x + 16} 504 ${x} 505 ${x - 2} 487 Z" fill="${INK}"/>`).join("")}</g>` +
    `<g transform="translate(440 610) rotate(4)"><path d="M-22 -26 C-20 -58 28 -56 24 -22 C22 -4 0 -4 0 16" fill="none" ${st(17)}/><circle cy="44" r="11" fill="${INK}"/></g>` +
    cloud(684, 548, 0.8, CREAM, 10);
};

// ----------------------------------------------------------------- output
const DRAWINGS = { background: backgrounds, character: characters, clothing, mouth: mouths, eyes, hair: hairs, hand: hands };

async function save(file, content) {
  if (existsSync(file) && !force) return 0;
  mkdirSync(path.dirname(file), { recursive: true });
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000" width="1000" height="1000">${content}</svg>`;
  await sharp(Buffer.from(svg)).png().toFile(file);
  return 1;
}

let written = 0;
for (const category of categories()) {
  for (const option of category.options) {
    const file = layerFile(category, option);
    const content = DRAWINGS[category.folder]?.[option.name];
    if (content === undefined && !existsSync(file)) fail(`no drawing or file for ${category.name} "${option.name}"`);
    if (content !== undefined) written += await save(file, content);
  }
}
written += await save(path.join(ROOT, "assets/box.png"), box());

console.log(`${written} images written, existing files kept`);
