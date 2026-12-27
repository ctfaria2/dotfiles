#!/bin/bash
# Setup script for the "Salsa - Chris" Claude Code cloud environment.
# Paste into claude.ai/code -> the environment's settings -> Setup script.
# Runs as root before Claude starts; the result is cached and reused by later sessions.
# Network secrets (Apollo: engine-graphql.apollographql.com, GitHub Packages:
# npm.pkg.github.com) are set in the environment's settings, not here.
set -e
# core-backend's Gradle toolchain requires JDK 25; the base image only has JDK 21.
# This runs for every session, not only core-backend ones: the setup result is cached
# and reused by later sessions whatever repositories they check out, so a skipped
# install would leave later core-backend sessions on JDK 21.
JDK25=/usr/lib/jvm/java-25-openjdk-amd64
if [ ! -x "$JDK25/bin/java" ]; then
  apt-get update -q
  apt-get install -y -q openjdk-25-jdk-headless
fi
update-alternatives --set java "$JDK25/bin/java"
# The base image exports JAVA_HOME (which Gradle uses) as JDK 21; point it at JDK 25.
sed -i 's#java-21-openjdk-amd64#java-25-openjdk-amd64#' /etc/profile.d/java.sh
# profile.d only reaches login shells; Claude's shell commands inherit JAVA_HOME=JDK 21
# from the session's environment, so a SessionStart hook overrides it.
mkdir -p "$HOME/.claude/hooks"
cat >"$HOME/.claude/hooks/java-home.sh" <<'HOOK'
#!/usr/bin/env bash
# SessionStart: use JDK 25 as JAVA_HOME (the session inherits JDK 21 from the base image).
jdk=/usr/lib/jvm/java-25-openjdk-amd64
[ -n "${CLAUDE_ENV_FILE:-}" ] && [ -x "$jdk/bin/java" ] && echo "export JAVA_HOME=$jdk" >>"$CLAUDE_ENV_FILE"
exit 0
HOOK
chmod +x "$HOME/.claude/hooks/java-home.sh"
python3 - <<'PY'
import json, os
path = os.path.expanduser("~/.claude/settings.json")
settings = json.load(open(path)) if os.path.exists(path) else {}
cmd = os.path.expanduser("~/.claude/hooks/java-home.sh")
entries = settings.setdefault("hooks", {}).setdefault("SessionStart", [])
if not any(h.get("command") == cmd for e in entries for h in e.get("hooks", [])):
    entries.append({"hooks": [{"type": "command", "command": cmd}]})
json.dump(settings, open(path, "w"), indent=2)
PY

# Node 24 (employer-app needs >=24; the image puts 22 on PATH). Best effort: a failed
# download logs and carries on. Mirrors the Salsa Brigade Agent Env setup script.
if [ ! -x /opt/node24/bin/node ]; then
  base="https://nodejs.org/dist/latest-v24.x"
  case "$(uname -m)" in aarch64 | arm64) arch=arm64 ;; *) arch=x64 ;; esac
  file=$(curl -fsSL "$base/SHASUMS256.txt" | awk -v a="linux-$arch.tar.xz" '$2 ~ a"$" {print $2; exit}') || file=""
  if [ -n "$file" ] && mkdir -p /opt/node24 && curl -fsSL "$base/$file" | tar -xJ -C /opt/node24 --strip-components=1; then
    echo "node: installed $(/opt/node24/bin/node -v)"
  else
    echo "node: Node 24 install failed" >&2
  fi
fi
# SessionStart hook: put the highest Node major pinned by the start dir or a repo one
# level below it first on PATH (sessions often start in the parent of the checkouts),
# and send Node's fetch through the proxy (NODE_USE_ENV_PROXY) so network secrets apply.
cat >"$HOME/.claude/hooks/node-version.sh" <<'HOOK'
#!/usr/bin/env bash
# SessionStart: put the highest Node major pinned by the start dir or the repos one
# level below it (.nvmrc, .node-version, package.json engines.node) first on PATH.
dir="${CLAUDE_PROJECT_DIR:-$PWD}"
root="${NODE_VERSIONS_ROOT:-/opt}"
pin() {
  local d=$1 w=""
  for f in .nvmrc .node-version; do
    [ -f "$d/$f" ] && w=$(tr -d ' \tv\r' <"$d/$f" | head -1) && break
  done
  if [ -z "$w" ] && [ -f "$d/package.json" ]; then
    w=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("engines",{}).get("node",""))' "$d/package.json" 2>/dev/null)
  fi
  printf '%s' "$w" | grep -oE '[0-9]+' | head -1
}
major=""
for d in "$dir" "$dir"/*/; do
  m=$(pin "${d%/}")
  [ -n "$m" ] && [ -x "$root/node$m/bin/node" ] && { [ -z "$major" ] || [ "$m" -gt "$major" ]; } && major=$m
done
[ -n "${CLAUDE_ENV_FILE:-}" ] || exit 0
[ -n "$major" ] && echo "export PATH=\"$root/node$major/bin:\$PATH\"" >>"$CLAUDE_ENV_FILE"
[ -n "${HTTPS_PROXY:-}" ] && echo "export NODE_USE_ENV_PROXY=1" >>"$CLAUDE_ENV_FILE"
exit 0
HOOK
chmod +x "$HOME/.claude/hooks/node-version.sh"
python3 - <<'PY'
import json, os
path = os.path.expanduser("~/.claude/settings.json")
settings = json.load(open(path)) if os.path.exists(path) else {}
cmd = os.path.expanduser("~/.claude/hooks/node-version.sh")
entries = settings.setdefault("hooks", {}).setdefault("SessionStart", [])
if not any(h.get("command") == cmd for e in entries for h in e.get("hooks", [])):
    entries.append({"hooks": [{"type": "command", "command": cmd}]})
json.dump(settings, open(path, "w"), indent=2)
PY
