#!/usr/bin/env bash
# GitHub device-flow auth via curl (gh's own web flow fails through this proxy).
# The access token is piped straight into `gh auth login --with-token` and is
# never printed, logged, or written to a file.
set -u
CLIENT_ID="178c6fc778ccc68e1d6a"
SCOPE="repo workflow read:org gist"

RESP=$(curl -s -X POST https://github.com/login/device/code \
  -H "Accept: application/json" \
  -d "client_id=${CLIENT_ID}&scope=${SCOPE}")
DEVICE_CODE=$(printf '%s' "$RESP" | python3 -c "import sys,json; print(json.load(sys.stdin)['device_code'])")
USER_CODE=$(printf '%s' "$RESP" | python3 -c "import sys,json; print(json.load(sys.stdin)['user_code'])")
INTERVAL=$(printf '%s' "$RESP" | python3 -c "import sys,json; print(json.load(sys.stdin).get('interval',5))")
EXPIRES=$(printf '%s' "$RESP" | python3 -c "import sys,json; print(json.load(sys.stdin).get('expires_in',900))")
echo "USER_CODE=${USER_CODE}"
echo "URL=https://github.com/login/device"
echo "EXPIRES_IN=${EXPIRES}"

DEADLINE=$(( $(date +%s) + EXPIRES ))
while [ "$(date +%s)" -lt "$DEADLINE" ]; do
  sleep "$INTERVAL"
  TOKRESP=$(curl -s -X POST https://github.com/login/oauth/access_token \
    -H "Accept: application/json" \
    -d "client_id=${CLIENT_ID}&device_code=${DEVICE_CODE}&grant_type=urn:ietf:params:oauth:grant-type:device_code")
  ERR=$(printf '%s' "$TOKRESP" | python3 -c "import sys,json; print(json.load(sys.stdin).get('error',''))" 2>/dev/null || echo "parse_error")
  if [ -z "$ERR" ]; then
    printf '%s' "$TOKRESP" | python3 -c "import sys,json; print(json.load(sys.stdin)['access_token'])" | gh auth login --hostname github.com --git-protocol https --with-token
    echo "AUTH_DONE"
    gh auth status 2>&1 | head -5
    exit 0
  elif [ "$ERR" = "slow_down" ]; then
    INTERVAL=$(( INTERVAL + 5 ))
    echo "SLOW_DOWN interval=${INTERVAL}"
  elif [ "$ERR" = "authorization_pending" ]; then
    echo "WAITING"
  else
    echo "ERROR=${ERR}"
    exit 1
  fi
done
echo "EXPIRED"
exit 1
