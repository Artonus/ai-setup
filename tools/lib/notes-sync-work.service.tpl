[Unit]
Description=Sync the work notes repo (work/) through git

[Service]
Type=oneshot
ExecStart=@HOME@/bin/notes-sync --work
