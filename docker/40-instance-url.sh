#!/bin/sh
# Writes the web client's target hint. INSTANCE_URL is optional and is read
# when the already built image starts, for example via --env-file.
set -eu
dest=/usr/share/nginx/html/instance-config.json
LC_ALL=C awk 'BEGIN {
  url = ENVIRON["INSTANCE_URL"]
  sub(/^[[:space:]]+/, "", url)
  sub(/[[:space:]]+$/, "", url)
  if (url == "" || url ~ /[[:cntrl:]]/) {
    print "{}"
    exit
  }
  printf "{\"instanceUrl\":\""
  for (i = 1; i <= length(url); i++) {
    c = substr(url, i, 1)
    if (c == "\\" || c == "\"") printf "\\"
    printf "%s", c
  }
  printf "\"}\n"
}' > "$dest"
