# Image to PNG — Reference

## Default Command Shape (preserve quality)

Per file, the script probes with `ffprobe` then builds:

```bash
# JPEG / WebP / BMP — lossless PNG encode, dimensions preserved
ffmpeg -i input.webp -c:v png output.png

# PNG source — stream copy (bit-perfect)
ffmpeg -i input.png -c:v copy output.png

# GIF — first frame only (default)
ffmpeg -i input.gif -frames:v 1 -c:v png output.png
```

## CLI Flags

| Flag | Effect |
|------|--------|
| `--image` | **Required.** Single input image file |
| (default) | Preserve dimensions and alpha |
| `--strip-alpha` | Force RGB24 output (no alpha channel) |
| `-o` / `--output` | Custom output file or directory |

## Alpha Handling

| Source | Default output |
|--------|----------------|
| JPEG / BMP (no alpha) | RGB PNG |
| WebP / PNG with alpha | RGBA PNG |
| `--strip-alpha` | RGB24 PNG |

## Supported Input Formats

`.jpg`, `.jpeg`, `.png`, `.webp`, `.gif`, `.bmp`, `.tif`, `.tiff`, `.avif`, `.ico`

## Output Layout

For `assets/ui/icon.webp` with default output:

```
assets/ui/image-to-png/icon.png
```

Script path: `.agents/skills/image-to-png/scripts/convert.py`
