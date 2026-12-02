[Unit]
Description=Sync the notes vault through git

[Service]
Type=oneshot
ExecStart=@HOME@/bin/notes-sync
