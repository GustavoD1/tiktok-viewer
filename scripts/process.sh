#!/usr/bin/env bash
# Descarga un TikTok y saca todo lo necesario para analizarlo sin verlo:
# metadatos, transcripción, fotogramas en cada cambio de imagen y el texto que sale en pantalla.
# Uso: scripts/process.sh <url> <carpeta-salida>
# Necesita: yt-dlp (con curl-cffi), ffmpeg, tesseract (eng+spa), jq, python3 con faster-whisper.
set -euo pipefail

url=$1
out=$2
mkdir -p "$out/frames"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# --impersonate: sin él TikTok suele responder con error a clientes que no parecen un navegador.
yt-dlp --impersonate chrome --no-playlist --write-info-json -o "$work/video.%(ext)s" "$url"
video=$(find "$work" -name 'video.*' ! -name '*.json' | head -1)
[ -n "$video" ] || { echo "yt-dlp no ha dejado ningún vídeo" >&2; exit 1; }

jq '{id, title, description, uploader, uploader_id, channel, upload_date, duration,
     view_count, like_count, comment_count, repost_count, tags, webpage_url}' \
  "$work/video.info.json" > "$out/info.json"

# Un fotograma cada 0,5 s como máximo y solo si la imagen cambia: así entra un repo que se desplaza en pantalla
# y no se repite una cara que habla. showinfo da el segundo de cada fotograma guardado, en el mismo orden.
ffmpeg -hide_banner -nostdin -y -i "$video" \
  -vf "fps=2,select='eq(n\,0)+gt(scene\,0.1)',showinfo" -fps_mode vfr -q:v 3 \
  "$out/frames/%04d.jpg" 2> "$work/ffmpeg.log" || { cat "$work/ffmpeg.log" >&2; exit 1; }
grep -o 'pts_time:[0-9.]*' "$work/ffmpeg.log" | cut -d: -f2 > "$work/times"

ls "$out/frames" | paste - "$work/times" | while read -r frame t; do
  printf '\n## %s (segundo %s)\n\n' "$frame" "$t"
  tesseract "$out/frames/$frame" - -l eng+spa 2>/dev/null || true
done > "$out/ocr.md"

# El audio va decodificado por ffmpeg (16 kHz mono) porque el lector de faster-whisper (PyAV) se rompe entre versiones.
ffmpeg -hide_banner -nostdin -loglevel error -i "$video" -vn -ac 1 -ar 16000 -f f32le "$work/audio.raw" || : > "$work/audio.raw"

python3 - "$work/audio.raw" "$out/transcripcion.md" <<'PY'
import sys
import numpy
from faster_whisper import WhisperModel

audio = numpy.fromfile(sys.argv[1], dtype=numpy.float32)
if audio.size == 0:
    open(sys.argv[2], "w").write("(sin audio)\n")
    sys.exit()
segments, info = WhisperModel("large-v3-turbo", device="cpu", compute_type="int8").transcribe(
    audio, vad_filter=True)
with open(sys.argv[2], "w") as f:
    f.write(f"Idioma: {info.language} ({info.language_probability:.0%})\n\n")
    for s in segments:
        f.write(f"[{s.start:6.1f}s] {s.text.strip()}\n")
PY

echo "Listo: $out ($(ls "$out/frames" | wc -l | tr -d ' ') fotogramas)"
