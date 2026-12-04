#!/usr/bin/env bash
# Fetch the pinned openapi-generator-cli jar resiliently.
#
# Maven Central (repo1.maven.org) rate-limits CI runners and returns HTTP 429
# intermittently, which aborted the codegen job with `curl: (22)`. Try each
# mirror with backoff, then verify the SHA-1 published alongside the artifact
# so a truncated/garbage body can never reach the generator.
#
# Env overrides: OGC_VERSION, OGC_SHA1, OUT
set -euo pipefail

VERSION="${OGC_VERSION:-7.27.0}"
# https://repo1.maven.org/maven2/org/openapitools/openapi-generator-cli/7.27.0/openapi-generator-cli-7.27.0.jar.sha1
SHA1="${OGC_SHA1:-1c5eb64ca278d5b018342b15594353a6569fbc9a}"
OUT="${OUT:-openapi-generator-cli-${VERSION}.jar}"

REL_PATH="org/openapitools/openapi-generator-cli/${VERSION}/openapi-generator-cli-${VERSION}.jar"
MIRRORS=(
  "https://repo1.maven.org/maven2/${REL_PATH}"
  "https://repo.maven.apache.org/maven2/${REL_PATH}"
  "https://github.com/OpenAPITools/openapi-generator/releases/download/v${VERSION}/openapi-generator-cli-${VERSION}.jar"
  "https://search.maven.org/remotecontent?filepath=${REL_PATH}"
)

verify() {
  local f="$1" got
  got="$(sha1sum "$f" | cut -d' ' -f1)"
  [[ "$got" == "$SHA1" ]] || { echo "  sha1 mismatch: got $got want $SHA1" >&2; return 1; }
}

if [[ -f "$OUT" ]] && verify "$OUT"; then
  echo "openapi-generator-cli ${VERSION} already present and verified: $OUT"
  ls -la "$OUT"
  exit 0
fi

tmp="${OUT}.part"
for attempt in 1 2 3; do
  for url in "${MIRRORS[@]}"; do
    echo "attempt ${attempt}: GET ${url}"
    rm -f "$tmp"
    if curl -fsSL --retry 2 --retry-delay 3 --retry-all-errors \
         --connect-timeout 20 --max-time 300 -o "$tmp" "$url"; then
      if verify "$tmp"; then
        mv "$tmp" "$OUT"
        echo "openapi-generator-cli ${VERSION} downloaded and sha1-verified from ${url}"
        ls -la "$OUT"
        exit 0
      fi
    else
      echo "  download failed (curl exit $?)" >&2
    fi
  done
  sleep $((attempt * 15))
done

rm -f "$tmp"
echo "ERROR: could not fetch openapi-generator-cli ${VERSION} from any mirror" >&2
exit 1
