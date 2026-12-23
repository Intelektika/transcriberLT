#!/usr/bin/env bash

set -Eeuo pipefail

# ==========================================
# Intelektika Speech-to-Text API
# ==========================================

BASE_URL="https://atpazinimas.intelektika.lt/ausis"

API_KEY="${API_KEY:?Set API_KEY environment variable}"

AUDIO_FILE="${1:?Usage: ./transcribe.sh audio.wav}"

OUTPUT_FILE="${OUTPUT_FILE:-${AUDIO_FILE%.*}.txt}"

# Configuration
SPEAKERS="${SPEAKERS:-0}"
POLL_INTERVAL="${POLL_INTERVAL:-5}"
MAX_WAIT="${MAX_WAIT:-1800}"

# ==========================================
# Validation
# ==========================================

if [[ ! -f "$AUDIO_FILE" ]]; then
    echo "ERROR: Audio file not found: $AUDIO_FILE" >&2
    exit 1
fi

for cmd in curl jq mktemp; do
    command -v "$cmd" >/dev/null 2>&1 || {
        echo "ERROR: Missing dependency: $cmd" >&2
        exit 1
    }
done

# ==========================================
# Temporary files
# ==========================================

TMP_DIR="$(mktemp -d)"

cleanup() {
    rm -rf "$TMP_DIR"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

UPLOAD_RESPONSE="$TMP_DIR/upload.json"
STATUS_RESPONSE="$TMP_DIR/status.json"

# ==========================================
# API helper
# ==========================================

api_get() {
    curl --fail --silent --show-error \
        --connect-timeout 30 \
        --max-time 120 \
        -H "Authorization: Key $API_KEY" \
        -H "Accept: application/json" \
        "$@"
}

# ==========================================
# Delete transcription from Intelektika server
# ==========================================

delete_server_files() {
    echo "Deleting server-side transcription data..."

    if curl --fail --silent --show-error \
        --connect-timeout 30 \
        --max-time 120 \
        -X DELETE \
        -H "Authorization: Key $API_KEY" \
        "$BASE_URL/clean.service/delete/$JOB_ID"; then

        echo "Server-side files successfully deleted."
    else
        echo "WARNING: Could not delete server-side files!" >&2
        return 1
    fi
}

# ==========================================
# STEP 1: Upload audio
# ==========================================

echo "Uploading: $AUDIO_FILE"

curl --fail --silent --show-error \
    --connect-timeout 30 \
    --max-time 600 \
    -X POST \
    -H "Authorization: Key $API_KEY" \
    -H "Accept: application/json" \
    -F "recognizer=mlf01" \
    -F "numberOfSpeakers=$SPEAKERS" \
    -F "file=@$AUDIO_FILE" \
    "$BASE_URL/transcriber/upload" \
    > "$UPLOAD_RESPONSE"

# API response may be a JSON object or a plain ID.
JOB_ID="$(
    jq -r '
        if type == "object" then
            (.id // .transcriptionId // .transcriptionID // empty)
        elif type == "string" then .
        else empty
        end
    ' "$UPLOAD_RESPONSE" 2>/dev/null || true
)"

if [[ -z "$JOB_ID" ]]; then
    JOB_ID="$(tr -d '[:space:]' < "$UPLOAD_RESPONSE")"
fi

if [[ -z "$JOB_ID" ]]; then
    echo "ERROR: Could not obtain transcription ID."
    cat "$UPLOAD_RESPONSE"
    exit 1
fi

# Remember job ID throughout execution.
echo "Transcription ID: $JOB_ID"

# ==========================================
# STEP 2: Poll transcription status
# ==========================================

echo "Waiting for transcription..."

START_TIME="$(date +%s)"

while true; do

    api_get \
        "$BASE_URL/status.service/status/$JOB_ID" \
        > "$STATUS_RESPONSE"

    STATUS="$(jq -r '.status // empty' "$STATUS_RESPONSE")"
    ERROR_CODE="$(jq -r '.errorCode // empty' "$STATUS_RESPONSE")"

    echo "Status: ${STATUS:-UNKNOWN}"

    # API reports completion
    if [[ "$STATUS" == "COMPLETED" ]]; then
        break
    fi

    # API reports an error
    if [[ -n "$ERROR_CODE" ]]; then
        echo "ERROR: Transcription failed."
        jq . "$STATUS_RESPONSE"
        exit 1
    fi

    # Timeout protection
    NOW="$(date +%s)"
    ELAPSED=$((NOW - START_TIME))

    if (( ELAPSED >= MAX_WAIT )); then
        echo "ERROR: Transcription timed out."
        echo "Job ID: $JOB_ID"
        exit 1
    fi

    sleep "$POLL_INTERVAL"

done

# ==========================================
# STEP 3: Download transcription
# ==========================================

echo "Downloading transcription..."

curl --fail --silent --show-error \
    --connect-timeout 30 \
    --max-time 300 \
    "$BASE_URL/result.service/result/$JOB_ID/resultFinal.txt" \
    -o "$OUTPUT_FILE"

echo "Transcription saved: $OUTPUT_FILE"

# ==========================================
# STEP 4: Delete server-side temporary data
# ==========================================

delete_server_files

# ==========================================
# STEP 5: Finish
# ==========================================

echo
echo "=========================================="
echo "TRANSCRIPTION COMPLETED"
echo "=========================================="
echo "Job ID: $JOB_ID"
echo "Output: $OUTPUT_FILE"
echo "Temporary files cleaned up."
