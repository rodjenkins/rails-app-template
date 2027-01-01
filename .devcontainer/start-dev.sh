#!/usr/bin/env bash
# Starts the app on container start (postStartCommand): installs gems if
# needed, prepares the database, then runs the Rails server and the Tailwind
# watcher in the background, logging to /tmp. Safe to run again: a process
# that is already running is left alone.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
# BEGIN docker-outside-of-docker

# Lets dev use the host's Docker socket (mounted in docker-compose.yml)
# without sudo by joining a group with the socket's GID. The socket itself
# is never changed. GID 0 (Docker Desktop) means group 0 inside this
# container only. Shells opened before this ran don't have the group yet.
if [ -S /var/run/docker.sock ]; then
  sock_gid="$(stat -c %g /var/run/docker.sock)"
  sock_group="$(getent group "$sock_gid" | cut -d: -f1 || true)"
  if [ -z "$sock_group" ]; then
    sudo groupadd -g "$sock_gid" docker-host
    sock_group=docker-host
  fi
  sudo usermod -aG "$sock_group" dev
fi
# END docker-outside-of-docker

bundle check >/dev/null 2>&1 || bundle install >/tmp/bundle-install.log 2>&1
bin/rails db:prepare >/tmp/db-prepare.log 2>&1

# -f matches the full command line; the pattern is anchored so a shell that
# merely mentions it doesn't count.
if pgrep -f '^ruby bin/rails tailwindcss:watch' >/dev/null; then
  echo "tailwind watcher already running"
else
  # [always] keeps watching with no stdin (plain watch exits when stdin
  # closes, which it does in the background).
  setsid -f ruby bin/rails tailwindcss:watch[always] </dev/null >/tmp/tailwind-watch.log 2>&1
  echo "tailwind watcher started (log /tmp/tailwind-watch.log)"
fi

if pgrep -f '^puma .*:3000' >/dev/null; then
  echo "rails server already running"
else
  # A container stop leaves the pid file behind; the server refuses to
  # start while it exists.
  rm -f tmp/pids/server.pid
  setsid -f ruby bin/rails server -b 0.0.0.0 -p 3000 </dev/null >/tmp/rails-server.log 2>&1
  echo "rails server started on http://localhost:3000 (log /tmp/rails-server.log)"
fi
