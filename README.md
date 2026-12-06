# tiktok-viewer

En TikTok salen a diario repos, herramientas e ideas que luego se pierden entre los guardados. Esto es una cola para no perderlos: compartes el vídeo desde el móvil, una GitHub Action lo descarga y saca todo lo que tiene (lo que se dice, lo que se ve y lo que se lee en pantalla), y luego Claude lo analiza y deja una nota en un vault privado de Obsidian.

Todo es gratis y corre en la nube: no hace falta tener el ordenador encendido.

## Cómo funciona

1. **Compartir** → un Atajo de iOS abre una issue en este repo con el enlace del TikTok y una nota opcional.
2. **Action** ([`procesar.yml`](.github/workflows/procesar.yml), una por issue) → ejecuta [`scripts/process.sh`](scripts/process.sh):
   - `yt-dlp` baja el vídeo y sus metadatos.
   - `faster-whisper` (large-v3-turbo) transcribe el audio.
   - `ffmpeg` saca un fotograma en cada cambio de imagen (para no perder un repo que solo se enseña en pantalla).
   - `tesseract` lee el texto de cada fotograma.
3. **Vault** → el resultado se sube a `tiktoks/_raw/<id>/` de un repo privado y la issue queda con la etiqueta `descargado`.
4. **Análisis** → una tarea programada de Claude lee la transcripción, el texto y los fotogramas y escribe la nota (qué es, enlaces, si merece la pena probarlo), con `issue: <número>` en el frontmatter.
5. **Cierre** → cada 10 minutos, [`mantenimiento.yml`](.github/workflows/mantenimiento.yml) busca en el vault las notas de las issues `descargado` y las cierra con la etiqueta `analizado`.

Si la descarga falla, la issue se queda abierta con la etiqueta `fallo` y se reintenta sola cada día.

## Qué sale de cada vídeo

```
tiktoks/_raw/<id>/
├── info.json           # autor, descripción, fecha, duración, visitas…
├── issue.json          # la issue: enlace y nota de quien lo mandó
├── transcripcion.md    # el audio, con segundos
├── ocr.md              # el texto de cada fotograma, con su segundo
└── frames/0001.jpg …   # los fotogramas
```

El vídeo no se guarda. Los datos van a un repo privado porque son contenido de terceros.

## Montarlo en tu fork

1. **Repo privado de destino** (por defecto `<tu-usuario>/claude-memoria`; otro nombre → variable de repo `VAULT_REPO`, p. ej. `usuario/mi-vault`).
2. **Secret `VAULT_TOKEN`**: token fine-grained con *Contents: read and write* solo en ese repo.
3. **Limitar quién abre issues**: Settings → Moderation options → Interaction limits → *Limit to repository collaborators*. Además, el workflow ignora las issues que no abra el dueño del repo.
4. **Atajo de iOS** (aparece en el menú Compartir):
   - Recibe: URLs desde la hoja de compartir.
   - *Pedir texto* → "Nota (opcional)".
   - *Obtener contenido de URL*: `POST https://api.github.com/repos/<tu-usuario>/tiktok-viewer/issues`
     - Cabeceras: `Authorization: Bearer <token>` y `Accept: application/vnd.github+json`.
     - Cuerpo JSON: `title` = "TikTok", `body` = el enlace y la nota.
   - El token del Atajo: fine-grained, *Issues: read and write* solo en este repo. Nada más.

## En local

```bash
scripts/process.sh "https://www.tiktok.com/@usuario/video/123" salida/
```

Necesita `yt-dlp` (con `curl-cffi`), `gallery-dl`, `ffmpeg`, `tesseract` con inglés y español, `jq` y `pip install faster-whisper`.

## Límites

- Si TikTok bloquea las IPs de los runners de GitHub, la descarga falla hasta que `yt-dlp` lo resuelva; mientras, se puede procesar en local con el mismo script.
- Los carruseles de fotos los baja `gallery-dl` (las fotos van como fotogramas y no hay transcripción).
