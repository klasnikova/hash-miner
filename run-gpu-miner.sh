#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

# Load local secrets/config. DO NOT commit .env.
if [ -f .env ]; then
  set -a
  source .env
  set +a
fi

export GPU=${GPU:-1}
export GPU_BATCH=${GPU_BATCH:-33554432}
export GPU_DEVICE_INDICES=${GPU_DEVICE_INDICES:-0}
export RUST_BACKTRACE=${RUST_BACKTRACE:-1}

# Optional comma-separated fallback RPC list. No private RPC tokens should be committed.
if [ -n "${RPC_URLS:-}" ]; then
  export RPC_URL="$(python3 ./select-rpc.py)"
fi

if [ -z "${PRIVATE_KEY:-}" ]; then
  echo "ERROR: PRIVATE_KEY is not set. Copy .env.example to .env and fill it." >&2
  exit 1
fi
if [ -z "${RPC_URL:-}" ]; then
  echo "ERROR: RPC_URL is not set. Copy .env.example to .env and fill it." >&2
  exit 1
fi

mkdir -p logs
exec ./target/release/hash-miner-rs 2>&1   | sed -u -E 's#(rpc\.ankr\.com/eth/)[A-Za-z0-9_-]+#\1[REDACTED]#g; s#(alchemy\.com/v2/)[A-Za-z0-9_-]+#\1[REDACTED]#g; s#(infura\.io/v3/)[A-Za-z0-9_-]+#\1[REDACTED]#g'   | tee -a logs/miner.log
