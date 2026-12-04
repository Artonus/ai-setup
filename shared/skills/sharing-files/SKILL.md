---
name: sharing-files
description: Use whenever you want the user to open, view or download a file you made or found (HTML pages, reports, screenshots, PDFs, logs, generated output), or before sending a file path or file:// link. Publishes the file through the local nginx container and returns an http link.
---

# Sharing files with the user

OpenCode and the user's chat can open only `http` and `https` links. A bare path or a `file://` link is useless to them. So every file you hand to the user goes through the local nginx container.

## Rule

Never give the user a bare path or a `file://` link as the way to view a file. Publish it, then link the URL as Markdown: `[Open the report](http://127.0.0.1:8080/2026-12-04/report.html)`.

## Steps

1. Run `share-file <path> [subdir]`. It starts the container if needed (`share-up`), copies the file into `~/share/<subdir>/` (default subdir: today's date) and prints the URL.
2. Put that URL in your answer as a clickable Markdown link. For a folder, link the folder URL; the server lists its files.
3. If you rebuild the file, run `share-file` again: it overwrites the copy, and the URL stays the same.

## Facts

- The server is `nginx:alpine`, container `share-server`, restart policy `unless-stopped`, bound to `127.0.0.1:8080`, folder `~/share` mounted read-only, directory listing on, no caching.
- Override with `SHARE_DIR`, `SHARE_PORT`, `SHARE_NAME`. If port 8080 is taken, set `SHARE_PORT` before both commands and tell the user the new base URL.
- The container sees only `~/share`. A symlink inside it that points outside `~/share` will not resolve, so always copy (`share-file` does).
- Absolute asset links in a page (`/img.png`) resolve to the server root. Keep a page's assets next to it, relative, and share the folder.
- If `share-up` fails (Docker not running), say so in one line and offer the path as a fallback. Do not start `python -m http.server`.

## Safety

- Share only what the user asked to see or what answers their request.
- Never copy secrets, tokens, credentials, `.env` files, or logs with personal data into `~/share`.
- Never delete or empty `~/share` without asking.
