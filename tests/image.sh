#!/usr/bin/env bash
# image.sh IMAGE   Start Loki the way a cluster does, store one line, read it back, and stop it.
# Loki's real bucket needs a login from Google, so two small containers stand in for the bucket service and the login.
# The publish workflow runs this before it uploads an image. tests/check.sh runs it on your computer.
set -euo pipefail
image=$1 name=loki-test-$$ bucket=pretend-bucket
finish() { docker rm -f "$name" "$name-bucket" "$name-login" >/dev/null 2>&1 || true; docker network rm "$name" >/dev/null 2>&1 || true; }
trap finish EXIT
fail() { echo "FAILED: $1" >&2; docker logs --tail 20 "$name" >&2 || true; exit 1; }
eventually() { for _ in $(seq 45); do if "$@"; then return; fi; sleep 1; done; return 1; }

docker network create "$name" >/dev/null
docker run -d --name "$name-bucket" --network "$name" -p 127.0.0.1::4443 --entrypoint sh \
  docker.io/fsouza/fake-gcs-server:1.52.3@sha256:666f86b873120818b10a5e68d99401422fcf8b00c1f27fe89599c35236f48b4c \
  -c "mkdir -p /data/$bucket && exec fake-gcs-server -scheme http -port 4443 -backend memory -public-host $name-bucket:4443 -data /data" >/dev/null
docker run -d --name "$name-login" --network "$name" docker.io/library/busybox:1.37@sha256:5b0da975d434fb4475a57a353c505122dffbe8b066b7414a3a4391e20bc41028 \
  sh -c 'cd /tmp && mkdir -p computeMetadata/v1/instance/service-accounts/default computeMetadata/v1/universe && : > computeMetadata/v1/universe/universe-domain &&
    echo "{\"access_token\":\"pretend\",\"expires_in\":3600,\"token_type\":\"Bearer\"}" > computeMetadata/v1/instance/service-accounts/default/token && exec httpd -f -p 8080 -h /tmp' >/dev/null

# The same limits as in a cluster: no writing outside /data, no special rights, and the memory from k8s/.
docker run -d --name "$name" --network "$name" -p 127.0.0.1::8080 --user 10001 --read-only --cap-drop ALL \
  --security-opt no-new-privileges --memory 1024m --tmpfs /data:mode=1777 -e BUCKET=$bucket \
  -e STORAGE_EMULATOR_HOST="http://$name-bucket:4443" -e GCE_METADATA_HOST="$name-login:8080" "$image" >/dev/null
address=$(docker port "$name" 8080/tcp)
ready() { curl -fs --max-time 5 "http://$address/ready" >/dev/null; }
eventually ready || fail "it did not start"

# Every request must name an environment.
[[ "$(curl -s -o /dev/null -w '%{http_code}' "http://$address/loki/api/v1/labels")" == 401 ]] || fail "it answered without an environment's name"
curl -fsS -H 'X-Scope-OrgID: test' -H 'Content-Type: application/json' "http://$address/loki/api/v1/push" \
  -d "{\"streams\":[{\"stream\":{\"app\":\"test\"},\"values\":[[\"$(date +%s)000000000\",\"one line\"]]}]}"
lines() { curl -fsS -G -H "X-Scope-OrgID: $1" "http://$address/loki/api/v1/query_range" --data-urlencode 'query={app="test"}'; }
stored() { lines test | grep -q 'one line'; }
eventually stored || fail "the line did not come back"
if lines other | grep -q 'one line'; then fail "another environment can read the line"; fi

# A normal stop must upload everything first.
docker stop --time 30 "$name" >/dev/null
[[ "$(docker inspect -f '{{.State.ExitCode}}' "$name")" == 0 ]] || fail "it did not stop cleanly"
curl -fsS "http://$(docker port "$name-bucket" 4443/tcp)/storage/v1/b/$bucket/o" | grep -q '"name": *"test/' || fail "the line is not in the bucket"
echo "ok   it starts, keeps environments apart, and uploads before it stops"
