# Defender Amiga browser player

This directory contains the embedded vAmigaWeb player page and the mirrored
self-booting floppy image for the native Commodore Amiga port in
[`defender-Amiga/`](../../defender-Amiga/):

- `index.html` embeds the official
  [vAmigaWeb](https://vamigaweb.github.io/) player using its URL-configuration
  format. It fetches `Defender-Amiga.adf` over CORS, inserts it into `df0` and
  resets the emulated Amiga. The build stamps the repository slug and commit ref
  into the page so a fork loads its own copy.
- `Defender-Amiga.adf` is a byte-for-byte mirror of the 901,120-byte
  `Defender-Amiga.adf` asset from the upstream Defender V1.0.1 release.

vAmigaWeb cannot host the copyrighted Commodore Kickstart ROM. The page requests
vAmigaWeb's free AROS replacement ROM (`AROS:true`), which boots the supplied
ADF without a Kickstart file. The first AROS boot plus floppy load can take a
minute or two. The emulator needs no cross-origin isolation from this page; its
own vAmigaWeb frame supplies the emulator UI, keyboard, joystick and audio.
Click the emulator once to focus it and let the browser start audio.

The page sets `port2: true`, so vAmigaWeb maps the cursor keys to Amiga joystick
port 2; the game's Amiga keyboard controls (`A`/`Z`, `O`, `I`, `Space`, `P`,
`Q`, `1`, `2`, `Esc`, `F1`, `F10`) remain available.

## Mirrored floppy image

- Release: <https://github.com/StewBC/defender/releases/tag/1.0.1>
- Asset: `Defender-Amiga.adf` (901,120 bytes)
- Asset SHA-256: `e2ce71787c744a940a29c752b346cc331867561fe1174ca7bb68a41281d90a62`
- Mirrored file SHA-256: `e2ce71787c744a940a29c752b346cc331867561fe1174ca7bb68a41281d90a62`

Refresh it with:

```sh
curl -fL https://github.com/StewBC/defender/releases/latest/download/Defender-Amiga.adf \
  -o web/amiga/Defender-Amiga.adf
sha256sum web/amiga/Defender-Amiga.adf
```

The release asset URL is not usable directly from vAmigaWeb because its
`release-assets.githubusercontent.com` redirect does not provide CORS headers.
The raw.githubusercontent.com path is used instead because it is CORS-enabled
and commit-addressed by the deployed site.
