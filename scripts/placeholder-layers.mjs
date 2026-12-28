// Draw simple placeholder layers for every option in config/traits.json, plus the closed box.
// Existing files are kept, so real art is never overwritten. Pass --force to redraw everything.
import { existsSync, mkdirSync } from "node:fs";
import path from "node:path";
import sharp from "sharp";
import { ROOT, categories, layerFile } from "./lib.mjs";

const SIZE = 1000;
const force = process.argv.includes("--force");
const INK = `stroke="#2b2b33" stroke-width="10" stroke-linejoin="round" stroke-linecap="round"`;

const PALETTE = {
  Sky: "#a9d8f5", Mint: "#b9e6cf", Peach: "#fbcbb0", Lavender: "#d2c6f2", Sand: "#e9dcb9",
  Rose: "#f3b4c1", Slate: "#8e9bad", Sunset: "#f08a5d", Night: "#2c3260", Gold: "#e6b93d",
  Fair: "#fbdcc6", Tan: "#e0ac82", Brown: "#8d5a3b", Azure: "#8cc4ea", Spirit: "#d9f7ef",
  "White Tee": "#f7f7f5", "Black Hoodie": "#33333b", "Denim Jacket": "#4e74a8", "Red Kimono": "#c23b3b",
  "Green Parka": "#5f7f4f", "Striped Shirt": "#e8edf5", "School Uniform": "#27375f", "Leather Jacket": "#5b3b2b",
  "Samurai Armor": "#7d2430", "Golden Robe": "#dcae35",
  "Brown Eyes": "#7a4a2a", "Black Eyes": "#26262c", "Blue Eyes": "#3a7fd0", "Green Eyes": "#3f9a5a",
  "Red Eyes": "#d03a3a", "Lightning Eyes": "#f5c518", "Fire Eyes": "#ff6a1f",
  "Black Short": "#2a2a31", "Brown Short": "#6d452c", "Blonde Bob": "#eccb6a", "Black Long": "#2a2a31",
  "Pink Bob": "#ee8fb2", "Blue Spiky": "#3f6fd1", "White Long": "#f1f1ee", "Red Spiky": "#cc3d35",
  "Green Mohawk": "#4aa564",
};
const colour = (name) => PALETTE[name] ?? "#c8c8c8";

function clothing(name) {
  const body = `<path d="M210 1010 Q220 790 400 750 L600 750 Q780 790 790 1010 Z" fill="${colour(name)}" ${INK}/>`;
  const line = (d, stroke, width = 14) => `<path d="${d}" fill="none" stroke="${stroke}" stroke-width="${width}"/>`;
  const detail = {
    "Black Hoodie": line("M455 790 V890 M545 790 V890", "#ffffff", 8),
    "Denim Jacket": line("M500 760 V1000 M330 850 H440 M560 850 H670", "#f0c060", 8),
    "Red Kimono": line("M410 755 L560 1000 M590 755 L440 1000", "#ffffff", 22),
    "Green Parka": line("M500 760 V1000", "#d9c79a", 20),
    "Striped Shirt": line("M250 850 H750 M225 910 H775 M218 970 H782", "#3b62b5", 24),
    "School Uniform": line("M410 755 L500 900 L590 755", "#ffffff", 20) + line("M500 900 V990", "#c23b3b", 30),
    "Leather Jacket": line("M410 755 L470 870 V1000 M590 755 L530 870 V1000", "#c9c9cf", 8),
    "Samurai Armor": line("M260 840 H740 M240 900 H760 M225 960 H775", "#e6b93d", 12),
    "Golden Robe": line("M410 755 L500 1000 L590 755", "#8c2f2f", 24),
  }[name];
  return body + (detail ?? "");
}

function mouth(name) {
  const stroke = (d) => `<path d="${d}" fill="none" ${INK}/>`;
  return {
    Smile: stroke("M445 640 Q500 690 555 640"),
    Neutral: stroke("M455 655 H545"),
    Frown: stroke("M450 675 Q500 635 550 675"),
    Grin: `<path d="M435 635 H565 Q550 710 500 710 Q450 710 435 635 Z" fill="#ffffff" ${INK}/>`,
    Open: `<ellipse cx="500" cy="660" rx="30" ry="36" fill="#a63a45" ${INK}/>`,
    Bubblegum: `<circle cx="500" cy="675" r="58" fill="#f79ac0" ${INK}/>`,
    Grass: stroke("M455 655 H545") + `<path d="M530 655 Q610 620 670 650" fill="none" stroke="#4aa564" stroke-width="12"/>`,
    Fangs: stroke("M440 645 H560") + `<path d="M462 650 L474 685 L486 650 Z M514 650 L526 685 L538 650 Z" fill="#fff" ${INK}/>`,
  }[name];
}

function eyes(name) {
  if (name === "Closed") return `<path d="M345 545 Q390 580 435 545 M565 545 Q610 580 655 545" fill="none" ${INK}/>`;
  const iris = colour(`${name} Eyes`);
  const special = {
    Lightning: `<path d="M20 -60 L-22 8 H6 L-14 62 L30 -10 H2 Z" fill="${iris}" ${INK}/>`,
    Fire: `<path d="M0 -66 Q46 -10 32 28 Q18 60 0 60 Q-18 60 -32 28 Q-40 0 -14 -18 Q-8 -40 0 -66 Z" fill="${iris}" ${INK}/>`,
  }[name];
  const eye = special ?? `<ellipse rx="44" ry="54" fill="#fff" ${INK}/><circle cy="6" r="29" fill="${iris}"/><circle cx="10" cy="-8" r="10" fill="#fff"/>`;
  return `<g transform="translate(390 540)">${eye}</g><g transform="translate(610 540)">${eye}</g>`;
}

function hair(name) {
  const fill = name === "Rainbow" ? "url(#rainbow)" : colour(name);
  const fringe = "Q640 350 560 430 Q520 360 440 440 Q400 390 290 480";
  const shapes = {
    Short: `M250 490 Q230 210 500 200 Q770 210 750 490 Q730 420 690 400 ${fringe} Z`,
    Bob: `M230 690 Q180 200 500 195 Q820 200 770 690 Q710 700 705 640 L710 430 ${fringe} L295 640 Q290 700 230 690 Z`,
    Long: `M200 900 Q160 190 500 190 Q840 190 800 900 Q720 900 712 800 L710 430 ${fringe} L288 800 Q280 900 200 900 Z`,
    Spiky: `M245 500 L170 400 L250 370 L200 250 L330 270 L350 130 L460 210 L540 100 L600 210 L720 150 L710 280 L820 290 L750 390 L830 440 L752 500 Q730 420 690 400 ${fringe} Z`,
    Mohawk: `M420 330 L380 180 L450 210 L470 70 L530 170 L600 80 L590 220 L650 200 L580 330 Q500 290 420 330 Z`,
  };
  const shape = shapes[name.split(" ").at(-1)] ?? shapes.Long;
  return `<path d="${shape}" fill="${fill}" ${INK}/>`;
}

function hand(name) {
  if (name === "None") return "";
  const at = (inner) => `<g transform="translate(800 800)">${inner}</g>`;
  const sword = (blade) => at(`<path d="M-14 40 L-14 -430 Q0 -480 14 -430 L14 40 Z" fill="${blade}" ${INK}/><rect x="-48" y="36" width="96" height="22" fill="#8c6a2a" ${INK}/><rect x="-16" y="58" width="32" height="130" fill="#33333b" ${INK}/>`);
  return {
    Tea: at(`<path d="M-60 -40 H60 L46 80 H-46 Z" fill="#7fb58a" ${INK}/><path d="M-20 -70 q-16 -26 0 -50 M20 -70 q-16 -26 0 -50" fill="none" ${INK}/>`),
    Book: at(`<path d="M-80 -70 H80 V70 H-80 Z M0 -70 V70" fill="#c9774f" ${INK}/>`),
    Skateboard: at(`<rect x="-38" y="-240" width="76" height="380" rx="38" fill="#e8875a" ${INK}/><circle cy="-170" r="16" fill="#fff" ${INK}/><circle cy="70" r="16" fill="#fff" ${INK}/>`),
    Umbrella: at(`<path d="M0 -300 V120 q0 40 -40 30" fill="none" ${INK}/><path d="M-150 -230 Q0 -420 150 -230 Z" fill="#c23b3b" ${INK}/>`),
    Katana: sword("#dfe5ec"),
    Lantern: at(`<path d="M0 -190 V-110" fill="none" ${INK}/><ellipse rx="80" ry="110" fill="#f2694b" ${INK}/><path d="M-72 -40 H72 M-72 40 H72" ${INK}/>`),
    Fan: at(`<path d="M0 90 L-130 -70 Q0 -170 130 -70 Z M0 90 L-50 -112 M0 90 L50 -112" fill="#f3e2b5" ${INK}/>`),
    Fireball: at(`<circle r="92" fill="#ff8a2a" ${INK}/><circle cy="14" r="52" fill="#ffd84a"/>`),
    "Golden Katana": sword("#f0c43c"),
  }[name];
}

const HEAD = (fill) =>
  `<path d="M430 690 V800 H570 V690 Z" fill="${fill}" ${INK}/><circle cx="262" cy="540" r="42" fill="${fill}" ${INK}/><circle cx="738" cy="540" r="42" fill="${fill}" ${INK}/><path d="M260 480 Q260 260 500 260 Q740 260 740 480 Q740 740 500 750 Q260 740 260 480 Z" fill="${fill}" ${INK}/>`;

const DRAW = {
  background: (name) => `<rect width="${SIZE}" height="${SIZE}" fill="${colour(name)}"/>`,
  character: (name) => HEAD(colour(name)),
  clothing,
  mouth,
  eyes,
  hair,
  hand,
};

const RAINBOW = `<defs><linearGradient id="rainbow"><stop stop-color="#ef5b5b"/><stop offset=".25" stop-color="#f5c542"/><stop offset=".5" stop-color="#58b86b"/><stop offset=".75" stop-color="#4a8fe0"/><stop offset="1" stop-color="#9a62d6"/></linearGradient></defs>`;

/** An option this script has no drawing for gets its name written at the top. */
const unknown = (name) => `<text x="500" y="90" font-size="48" text-anchor="middle">${name.replace(/[<&]/g, "")}</text>`;

async function save(file, content) {
  if (existsSync(file) && !force) return 0;
  mkdirSync(path.dirname(file), { recursive: true });
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${SIZE}" height="${SIZE}">${RAINBOW}${content}</svg>`;
  await sharp(Buffer.from(svg)).png().toFile(file);
  return 1;
}

let written = 0;
for (const category of categories()) {
  for (const option of category.options) {
    const content = DRAW[category.folder]?.(option.name) ?? unknown(option.name);
    written += await save(layerFile(category, option), content);
  }
}

const box = `<rect width="${SIZE}" height="${SIZE}" fill="#efe6d8"/><path d="M220 400 L500 280 L780 400 V730 L500 860 L220 730 Z" fill="#c23b3b" ${INK}/><path d="M220 400 L500 520 L780 400 M500 520 V860" fill="none" ${INK}/><text x="640" y="705" font-family="sans-serif" font-weight="700" font-size="190" fill="#fff" text-anchor="middle" transform="skewY(-24) translate(0 285)">?</text>`;
written += await save(path.join(ROOT, "assets/box.png"), box);

console.log(`${written} placeholder images written, existing files kept`);
