#!/usr/bin/env python3
import json
import os
import sys
import urllib.request

rpcs = [x.strip() for x in os.environ.get("RPC_URLS", "").split(",") if x.strip()]
if not rpcs:
    fallback = os.environ.get("RPC_URL", "").strip()
    if fallback:
        print(fallback)
        sys.exit(0)
    print("No RPC_URLS or RPC_URL configured", file=sys.stderr)
    sys.exit(1)

payload = json.dumps({"jsonrpc":"2.0","method":"eth_blockNumber","params":[],"id":1}).encode()
for url in rpcs:
    try:
        req = urllib.request.Request(url, data=payload, headers={"Content-Type":"application/json"})
        with urllib.request.urlopen(req, timeout=5) as resp:
            data = json.loads(resp.read().decode())
        block = data.get("result")
        if isinstance(block, str) and block.startswith("0x"):
            print(url)
            redacted = url
            for marker in ("rpc.ankr.com/eth/", "alchemy.com/v2/", "infura.io/v3/"):
                if marker in redacted:
                    redacted = redacted.split(marker)[0] + marker + "[REDACTED]"
            print(f"Selected RPC {redacted} block {int(block,16)}", file=sys.stderr)
            sys.exit(0)
    except Exception as e:
        print(f"RPC failed: {type(e).__name__}", file=sys.stderr)
print("No healthy RPC found", file=sys.stderr)
sys.exit(1)
