# Environment maps

## `empty_warehouse_01.exr`

`ChromeBlob` reflects this. It is **Poly Haven's [empty_warehouse_01](https://polyhaven.com/a/empty_warehouse_01)**
(CC0), the same HDRI the Code Storage hero reflects — a chrome blob is nothing but its
environment, so this file is what makes the effect read as chrome instead of coloured plastic.

The public-domain original is 8k; the 1k `.hdr` was resampled and repacked for this repository:

```bash
magick empty_warehouse_01_1k.hdr -resize 768x384! -modulate 100,78,100 \
    -depth 16 -define quantum:format=floating-point -compress Zip \
    empty_warehouse_01.exr
```

- **768×384 half-float, ZIP** — ~1 MB instead of the 8k original, still enough detail for a
  512-pixel radiance cubemap.
- **78% saturation** — the raw warehouse is heavily orange; a desaturated copy keeps the warm
  floor and wall tones while the metal still reads silver, matching the site.
- Godot imports EXR through tinyexr, which requires the `pixelAspectRatio` header attribute that
  ffmpeg's EXR writer omits but ImageMagick's writes, so the conversion above goes through
  ImageMagick rather than ffmpeg.
