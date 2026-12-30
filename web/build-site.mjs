//-----------------------------------------------------------------------------
// Build the GitHub Pages site.
//
//   node web/build-site.mjs
//
// The output is web/_site.  It is a plain static directory: no server-side
// component, no Jekyll, no dependencies.  The native WebAssembly player is
// copied from defender-web/dist (built first with defender-web/build.sh or
// build.ps1), the NeXTSTEP player and its committed disk image are copied from
// web/next, the Commodore Amiga player page and mirrored ADF are copied from
// web/amiga, the Mac OS X 10.4 compatibility disk image is offered as a direct
// download from web/osx, and the source repository's logo and app icon are
// copied into the site's assets directory.
//-----------------------------------------------------------------------------

import {
  cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync,
  writeFileSync,
} from "node:fs";
import { createHash } from "node:crypto";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const repo = resolve(here, "..");
const outDir = join(here, "_site");
const nextDir = join(here, "next");
const nextOut = join(outDir, "next");
const osxDir = join(here, "osx");
const mac68kDir = join(here, "mac68k");
const mac68kOut = join(outDir, "mac68k");
const archieDir = join(here, "archie");
const archieOut = join(outDir, "archie");
const amigaDir = join(here, "amiga");
const amigaOut = join(outDir, "amiga");
const amigaAdfName = "Defender-Amiga.adf";
const downloadsOut = join(outDir, "downloads");
const osxDiskName = "Defender-OSX-10.4-PPC.dmg";
const mac68kFloppyName = "Defender-1440.img";
const mac68kDiskName = "Defender.dsk";
const mac68kBinName = "Defender.bin";
const wasmDir = join(repo, "defender-web", "dist");
const wasmOut = join(outDir, "wasm");

// GitHub Actions sets GITHUB_REPOSITORY for the repository that owns the
// workflow.  Using it here means the same source deploys correctly from the
// fork (anomixer/defender) or upstream (StewBC/defender).
const repoSlug = process.env.GITHUB_REPOSITORY || "anomixer/defender";
const repoUrl = `https://github.com/${repoSlug}`;
const refName = process.env.GITHUB_REF_NAME || "master";
// raw.githubusercontent.com can briefly serve a cached copy for a moving
// branch path after a rebuilt disk is pushed.  Commit-addressed raw URLs are
// immutable and immediately expose the new binary, so the Mac 68K player uses
// the exact deployed commit when available.
const mac68kRef = process.env.GITHUB_SHA || refName;
const archieRef = process.env.GITHUB_SHA || refName;
const amigaRef = process.env.GITHUB_SHA || refName;

// The release assets and a2gsemu catalogue entry live in the upstream
// StewBC/defender repository, not in a fork.  Keep these URLs fixed when the
// site itself is deployed from a fork.
// a2gsemu's GS²/GSSquared core has been patched with the ADB ENABLE/DISABLE
// SRQ ON DEVICE commands Defender needs; the game runs at 14.3MHz on GS².
const iigsGameUrl = "https://a2gsemu-ia.pages.dev/?game=https%3A%2F%2Fgithub.com%2FStewBC%2Fdefender&lang=en&core=gs2";
const macDmgUrl = "https://github.com/StewBC/defender/releases/latest/download/defender-1.0.1.dmg";
const macSdl3DmgUrl = "https://github.com/StewBC/defender/releases/latest/download/Defender-SDL3-1.0.1.dmg";

function requireFile(path, hint) {
  if (!existsSync(path)) throw new Error(`missing ${path} — ${hint}`);
  return path;
}

function copy(source, destination) {
  mkdirSync(dirname(destination), { recursive: true });
  cpSync(source, destination, { recursive: true });
}

// Start from a clean site so stale files cannot survive between builds.
rmSync(outDir, { recursive: true, force: true });
mkdirSync(outDir, { recursive: true });
mkdirSync(join(outDir, "assets"), { recursive: true });

// Native WebAssembly player: the Emscripten build of the portable NeXTSTEP C
// modules, with its preloaded sound data.  Hash every generated file so a
// changed wasm/data pair always gets a fresh landing-page URL.
requireFile(join(wasmDir, "index.html"), "run defender-web/build.sh or build.ps1 first");
requireFile(join(wasmDir, "index.js"), "run defender-web/build.sh or build.ps1 first");
requireFile(join(wasmDir, "index.wasm"), "run defender-web/build.sh or build.ps1 first");
requireFile(join(wasmDir, "index.data"), "run defender-web/build.sh or build.ps1 first");
copy(wasmDir, wasmOut);

const wasmHash = createHash("sha256");
for (const name of ["index.html", "index.js", "index.wasm", "index.data"]) {
  wasmHash.update(readFileSync(join(wasmDir, name)));
}
const wasmVersion = wasmHash.digest("hex").slice(0, 8);

// NeXTSTEP player: a static page around Infinite Mac plus the game's UFS disk
// image.  Infinite Mac mounts it as a SCSI disk at /defender; the page's
// Launch Defender button opens NextApps and Terminal, then runs the game.
requireFile(join(nextDir, "index.html"), "the NeXTSTEP player page is missing");
requireFile(join(nextDir, "Defender-NeXT.dsk"), "run python web/next/make-dsk.py first");
copy(join(nextDir, "index.html"), join(nextOut, "index.html"));
copy(join(nextDir, "Defender-NeXT.dsk"), join(nextOut, "Defender-NeXT.dsk"));

// The NeXTSTEP player fetches its disk image from raw.githubusercontent.com.
// Stamp a short content hash into the page and the landing-page link so a
// rebuilt disk is never mistaken for an older cached copy.
const nextDiskVersion = createHash("sha256")
  .update(readFileSync(join(nextDir, "Defender-NeXT.dsk")))
  .digest("hex")
  .slice(0, 8);
const nextPage = readFileSync(join(nextOut, "index.html"), "utf8")
  .replaceAll('data-defender-repo="anomixer/defender"', `data-defender-repo="${repoSlug}"`)
  .replaceAll('data-defender-ref="master"', `data-defender-ref="${refName}"`)
  .replaceAll('data-defender-disk-version="__NEXT_DISK_VERSION__"', `data-defender-disk-version="${nextDiskVersion}"`);
writeFileSync(join(nextOut, "index.html"), nextPage);

// Mac OS X 10.4 PowerPC compatibility build: a direct download of the HFS+
// disk image carrying Defender.app.  Mount the volume and launch the app; this
// build is not offered through a browser emulator.  Hash the image so rebuilt
// downloads are never served from an older cache entry.
const osxDiskPath = requireFile(join(osxDir, "Defender-OSX.dmg"),
  "run sh web/osx/make-dsk.sh on macOS first");
const osxDiskVersion = createHash("sha256")
  .update(readFileSync(osxDiskPath))
  .digest("hex")
  .slice(0, 8);
copy(osxDiskPath, join(downloadsOut, osxDiskName));

// Classic Macintosh 68K port: an embedded Infinite Mac player page plus the
// committed Defender 1.1.0 artifacts: the raw 1.44 MB HFS floppy image, a
// larger emulator disk and a MacBinary application. Infinite Mac fetches the
// 1.44 MB HFS image from raw.githubusercontent.com; the player page uses the
// emulator's postMessage control API to open the Defender Finder window and
// launch Defender automatically after boot. All three artifacts are offered for download in
// downloads/. One content hash covers the page and all three files for
// cache-busting.
const mac68kPagePath = requireFile(join(mac68kDir, "index.html"),
  "the Macintosh 68K player page is missing");
const mac68kFloppyPath = requireFile(join(mac68kDir, mac68kFloppyName),
  "the Macintosh 68K 1.44 MB HFS floppy image is missing");
const mac68kDiskPath = requireFile(join(mac68kDir, mac68kDiskName),
  "the Macintosh 68K emulator disk image is missing");
const mac68kBinPath = requireFile(join(mac68kDir, mac68kBinName),
  "the Macintosh 68K MacBinary file is missing");
copy(mac68kFloppyPath, join(downloadsOut, mac68kFloppyName));
copy(mac68kDiskPath, join(downloadsOut, mac68kDiskName));
copy(mac68kBinPath, join(downloadsOut, mac68kBinName));
copy(mac68kPagePath, join(mac68kOut, "index.html"));
const mac68kHash = createHash("sha256");
mac68kHash.update(readFileSync(mac68kFloppyPath));
mac68kHash.update(readFileSync(mac68kDiskPath));
mac68kHash.update(readFileSync(mac68kBinPath));
mac68kHash.update(readFileSync(mac68kPagePath));
const mac68kVersion = mac68kHash.digest("hex").slice(0, 8);
const mac68kPage = readFileSync(join(mac68kOut, "index.html"), "utf8")
  .replaceAll('data-defender-repo="anomixer/defender"', `data-defender-repo="${repoSlug}"`)
  .replaceAll('data-defender-ref="master"', `data-defender-ref="${mac68kRef}"`)
  .replaceAll('data-defender-disk-version="__MAC68K_DISK_VERSION__"',
    `data-defender-disk-version="${mac68kVersion}"`);
writeFileSync(join(mac68kOut, "index.html"), mac68kPage);

// Acorn Archimedes player: a static profile page around Archimedes Live plus
// the emulator-ready RISC OS HostFS archive.  Archimedes Live fetches the zip
// over CORS, unpacks it onto HostFS and autoboots !Defender.  Its launch link is
// a top-level share URL because the emulator needs cross-origin isolation.
requireFile(join(archieDir, "index.html"), "the Archimedes player page is missing");
requireFile(join(archieDir, "Defender-HostFS.zip"),
  "the Defender RISC OS HostFS archive is missing");
copy(archieDir, archieOut);

// Archimedes Live detects the archive type from the URL filename, so the URL
// must end in .zip; a query-string cache-buster breaks that detection.
const archieZipUrl = `https://raw.githubusercontent.com/${repoSlug}/${archieRef}/web/archie/Defender-HostFS.zip`;
const archieLaunchUrl = "https://archi.medes.live/#disc="
  + encodeURIComponent(archieZipUrl)
  + "&autoboot=" + encodeURIComponent("filer_run HostFS:$.!Defender")
  + "&preset=a3020";
const archieLaunchHref = archieLaunchUrl.replaceAll("&", "&amp;");

// Commodore Amiga browser player: embeds vAmigaWeb with the self-booting ADF
// mounted from this repository's CORS-capable raw URL. The ADF is mirrored from
// the upstream V1.0.1 release because release-assets.githubusercontent.com does
// not send Access-Control-Allow-Origin. The page asks vAmigaWeb for its free
// AROS replacement ROM, so no copyrighted Kickstart ROM is redistributed.
const amigaPagePath = requireFile(join(amigaDir, "index.html"),
  "the Amiga player page is missing");
const amigaAdfPath = requireFile(join(amigaDir, amigaAdfName),
  "the mirrored Defender-Amiga.adf is missing");
copy(amigaPagePath, join(amigaOut, "index.html"));
copy(amigaAdfPath, join(amigaOut, amigaAdfName));
const amigaHash = createHash("sha256");
amigaHash.update(readFileSync(amigaPagePath));
amigaHash.update(readFileSync(amigaAdfPath));
const amigaVersion = amigaHash.digest("hex").slice(0, 8);
const amigaPage = readFileSync(join(amigaOut, "index.html"), "utf8")
  .replaceAll('data-defender-repo="anomixer/defender"', `data-defender-repo="${repoSlug}"`)
  .replaceAll('data-defender-ref="master"', `data-defender-ref="${amigaRef}"`);
writeFileSync(join(amigaOut, "index.html"), amigaPage);

// Landing page and its stylesheet.
copy(join(here, "index.html"), join(outDir, "index.html"));
copy(join(here, "style.css"), join(outDir, "style.css"));

// GitHub Pages cannot add response headers. The root service worker adds
// COOP/COEP to the Infinite Mac player navigations so the NeXTSTEP and
// Macintosh players get SharedArrayBuffer instead of Infinite Mac's fallback
// paths.
requireFile(join(here, "sw.js"), "the audio isolation service worker is missing");
copy(join(here, "sw.js"), join(outDir, "sw.js"));

// Keep the source landing page clean, but make the deployed links versioned
// and point repository links at whichever repository is doing the deployment.
// The upstream release and a2gsemu links are not touched because they use the
// StewBC slug, not anomixer/defender.  The Mac OS X disk image is served
// directly from GitHub Pages, so only its download link gets the content hash.
const landing = readFileSync(join(outDir, "index.html"), "utf8")
  .replace(/https:\/\/github\.com\/anomixer\/defender/g, repoUrl)
  .replace(/anomixer\/defender/g, repoSlug)
  .replace(/href="next\/"/g, `href="next/?v=${nextDiskVersion}"`)
  .replaceAll('href="next/Defender-NeXT.dsk"',
    `href="next/Defender-NeXT.dsk?v=${nextDiskVersion}"`)
  .replace(/href="wasm\/"/g, `href="wasm/?v=${wasmVersion}"`)
  .replaceAll(`href="downloads/${osxDiskName}"`,
    `href="downloads/${osxDiskName}?v=${osxDiskVersion}"`)
  .replace(/href="mac68k\/"/g, `href="mac68k/?v=${mac68kVersion}"`)
  .replace(/href="amiga\/"/g, `href="amiga/?v=${amigaVersion}"`)
  .replaceAll(`href="downloads/${mac68kFloppyName}"`,
    `href="downloads/${mac68kFloppyName}?v=${mac68kVersion}"`)
  .replaceAll(`href="downloads/${mac68kDiskName}"`,
    `href="downloads/${mac68kDiskName}?v=${mac68kVersion}"`)
  .replaceAll(`href="downloads/${mac68kBinName}"`,
    `href="downloads/${mac68kBinName}?v=${mac68kVersion}"`)
  .replaceAll("__ARCHIE_LAUNCH_HREF__", archieLaunchHref);
writeFileSync(join(outDir, "index.html"), landing);

// Title and icon art.  The single yellow wordmark, title-screen hero image
// and ship favicons are kept in web/assets.
for (const [source, name] of [
  [join(here, "assets", "defender-logo.png"), "defender-logo.png"],
  [join(here, "assets", "defender-titlescreen.png"), "defender-titlescreen.png"],
  [join(here, "assets", "favicon.png"), "favicon.png"],
  [join(here, "assets", "favicon-180.png"), "favicon-180.png"],
  [join(here, "assets", "favicon.ico"), "favicon.ico"],
]) {
  requireFile(source, "the repository's site art is missing");
  copy(source, join(outDir, "assets", name));
}
copy(join(here, "assets", "favicon.ico"), join(outDir, "favicon.ico"));

// GitHub Pages: do not run Jekyll over a directory full of binary disk images.
writeFileSync(join(outDir, ".nojekyll"), "");

const players = {
  generatedAt: new Date().toISOString(),
  players: [
    {
      id: "apple2gs",
      title: "Defender-AppleIIgs",
      kind: "external",
      url: iigsGameUrl,
      source: "defender-AppleIIgs",
      runtime: "a2gsemu / Apple IIgs (GS² core with ADB SRQ support, ROM 01, 14.3 MHz acceleration)",
      note: "a2gsemu-ia serves /roms/defender800.2mg locally (avoiding GitHub HTTP 429 limits); Defender starts automatically and relaunches when the game quits; its GS² core implements the ADB ENABLE/DISABLE SRQ ON DEVICE commands Defender needs",
    },
    {
      id: "wasm",
      title: "Defender WebAssembly",
      path: "wasm/",
      kind: "in-browser",
      source: "defender-NeXT (portable C) + defender-web",
      runtime: "Emscripten / WebAssembly, 768x480 four-shade software framebuffer, Web Audio",
      note: "Native browser player compiled from the NeXTSTEP C game; keyboard, gamepad and touch controls, no emulator",
    },
    {
      id: "nextstep33",
      title: "Defender-NeXT",
      path: "next/",
      kind: "emulated",
      source: "defender-NeXT",
      runtime: "Infinite Mac / Previous, NeXTstation Turbo Color, 68040, NeXTSTEP 3.3, 64 MB RAM, 1120x832",
      note: "Hosts Defender-NeXT.dsk as a SCSI disk mounted at /defender; the page's Launch Defender button opens Terminal and runs /defender/defender.app/defender",
    },
    {
      id: "mac68k",
      title: "Defender-Mac68K",
      path: "mac68k/",
      kind: "emulated",
      source: "defender-Mac68K",
      runtime: "Infinite Mac / Basilisk II, Quadra 650 (68040), System 7.5, 16 MB RAM, 640x480, 256 colours",
      note: "Boots System 7.5 with Defender-1440.img mounted as a 1.44 MB floppy disk for the 1.1.0 integer-only 68030/68LC040/68040 application; the page drives Infinite Mac's control API to open the Defender Finder window and launch Defender automatically, so press 1 or 2",
    },
    {
      id: "mac68k-download",
      title: "Defender-Mac68K (floppy image, emulator disk and MacBinary downloads)",
      kind: "download",
      url: `downloads/${mac68kFloppyName}?v=${mac68kVersion}`,
      source: "defender-Mac68K",
      runtime: "Native 68K Macintosh port V1.1.0 for System 7, 68030/68LC040/68040 without FPU, 256-colour display (640x400 playfield)",
      note: "Download Defender-1440.img for a 1.44 MB floppy, Defender.dsk for an emulator, or Defender.bin (MacBinary); all contain the same V1.1.0 Defender application",
    },
    {
      id: "archie",
      title: "Defender-Archie",
      kind: "external",
      url: archieLaunchUrl,
      source: "defender-Archie",
      runtime: "Archimedes Live / Arculator, Acorn A3020, ARM250 @ 12 MHz, 4 MB RAM",
      note: "Opens Archimedes Live top-level with Defender-HostFS.zip; it unpacks the archive onto HostFS and autoboots !Defender",
    },
    {
      id: "acornarchimedes",
      title: "Defender-Archie (Acorn Archimedes RISC OS port downloads)",
      kind: "download",
      url: "https://github.com/StewBC/defender/releases/latest/download/Defender-Archie.adf",
      source: "defender-Archie",
      runtime: "Native RISC OS port for Acorn Archimedes A3020 (ARM250, RISC OS 3.11, 256-colour Mode 13, THSound)",
      note: "800K ADFS floppy image Defender-Archie.adf; HostFS and native RISC OS ZIP packages are also in the release",
    },
    {
      id: "amiga",
      title: "Defender-Amiga",
      path: "amiga/",
      kind: "emulated",
      source: "defender-Amiga",
      runtime: "vAmigaWeb / vAmiga, Amiga 500, 68000 @ 7 MHz, OCS 16-colour graphics, Paula audio, AROS replacement ROM",
      note: "Embeds vAmigaWeb with the mirrored Defender-Amiga.adf mounted in DF0 and boots it with the free AROS replacement ROM; first boot can take a minute or two, click the emulator once to enable audio, then press 1 or 2",
    },
    {
      id: "amiga-download",
      title: "Defender-Amiga (floppy and Workbench downloads)",
      kind: "download",
      url: "https://github.com/StewBC/defender/releases/latest/download/Defender-Amiga.adf",
      source: "defender-Amiga",
      runtime: "Native 68000 Amiga 500 port, OCS 16-colour graphics, Paula audio",
      note: "Self-booting 880K floppy image Defender-Amiga.adf; Defender-Amiga.lha extracts into its own Workbench drawer and runs Defender from the ship icon",
    },
    {
      id: "macosx104",
      title: "Defender-OSX (Mac OS X 10.4 PPC compatibility build)",
      kind: "download",
      url: `downloads/${osxDiskName}?v=${osxDiskVersion}`,
      source: "defender-OSX",
      runtime: "PowerPC 32-bit Cocoa app for Mac OS X 10.4 Tiger",
      note: "Download the 12 MB HFS+ disk image, mount the Defender volume and launch Defender.app; not playable in a browser",
    },
    {
      id: "macos",
      title: "Defender-OSX (Cocoa)",
      kind: "download",
      url: macDmgUrl,
      source: "defender-OSX",
      runtime: "Native Cocoa app for macOS (Intel and Apple Silicon), signed and notarized",
      note: "Downloaded from the Defender V1.0.1 release; not playable in a browser",
    },
    {
      id: "macos-sdl3",
      title: "Defender-C-SDL3",
      kind: "download",
      url: macSdl3DmgUrl,
      source: "defender-C-SDL3",
      runtime: "Portable C99/SDL3 port for macOS (Intel and Apple Silicon), signed and notarized",
      note: "Downloaded from the Defender V1.0.1 release; not playable in a browser",
    },
  ],
};
writeFileSync(join(outDir, "players.json"), JSON.stringify(players, null, 2) + "\n");

// A small sanity report for local runs and CI logs.
function total(dir) {
  let bytes = 0;
  for (const entry of readdirRecursive(dir)) bytes += statSync(entry).size;
  return bytes;
}
function* readdirRecursive(dir) {
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    const path = join(dir, entry.name);
    if (entry.isDirectory()) yield* readdirRecursive(path);
    else if (entry.isFile()) yield path;
  }
}

console.log(`Site assembled: ${outDir}`);
console.log(`  wasm/       ${(total(wasmOut) / 1048576).toFixed(1)} MiB  (native WebAssembly player + .data)`);
console.log(`  next/       ${(total(nextOut) / 1048576).toFixed(1)} MiB  (Infinite Mac player + Defender-NeXT.dsk)`);
console.log(`  mac68k/     ${(total(mac68kOut) / 1048576).toFixed(2)} MiB  (Infinite Mac player page)`);
console.log(`  archie/     ${(total(archieOut) / 1048576).toFixed(2)} MiB  (Archimedes Live player page + HostFS archive)`);
console.log(`  amiga/      ${(total(amigaOut) / 1048576).toFixed(2)} MiB  (vAmigaWeb player page + Defender-Amiga.adf)`);
console.log(`  downloads/  ${(total(downloadsOut) / 1048576).toFixed(1)} MiB  (${osxDiskName}, Mac OS X 10.4 PPC disk image; ${mac68kFloppyName} + ${mac68kDiskName} + ${mac68kBinName}, Mac 68K port)`);
console.log(`  assets/     ${(total(join(outDir, "assets")) / 1048576).toFixed(2)} MiB  (wordmark, title screen, favicons)`);
console.log(`  index.html + style.css + sw.js + players.json + .nojekyll`);
