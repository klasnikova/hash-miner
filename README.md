# hash-miner

HASH256 miner versi Rust + OpenCL GPU.

Repo ini dibuat buat dipakai di VPS GPU seperti Vast.ai, RunPod, atau Ubuntu server biasa. Fokusnya simpel: install dependency, isi `.env`, build, lalu jalanin miner.

Contract:

```txt
0xAC7b5d06fa1e77D08aea40d46cB7C5923A87A0cc
```

## Tested setup

Beberapa setup yang pernah dipakai:

- RTX 5090: sekitar 5.7 GH/s
- 4x RTX PRO 4000 Blackwell: sekitar 7.7 sampai 8.0 GH/s total

Angka bisa beda tergantung driver, power limit, suhu, dan VPS provider.

## Yang perlu disiapkan

- VPS dengan NVIDIA GPU
- `nvidia-smi` harus jalan
- Rust / Cargo
- OpenCL library NVIDIA
- Ethereum RPC URL
- Private key wallet yang punya ETH buat gas

Private key dan RPC private jangan pernah di-commit ke GitHub. Simpan di `.env` saja.

## Install dependency

Ubuntu / Debian:

```bash
apt-get update
apt-get install -y \
  curl git build-essential pkg-config ca-certificates \
  ocl-icd-opencl-dev ocl-icd-libopencl1 clinfo python3
```

Install Rust:

```bash
curl https://sh.rustup.rs -sSf | sh -s -- -y
source "$HOME/.cargo/env"
```

Cek:

```bash
rustc --version
cargo --version
nvidia-smi
clinfo | grep -E "Platform Name|Device Name" | head -30
```

Kalau `nvidia-smi` jalan tapi `clinfo` tidak lihat GPU NVIDIA, coba:

```bash
apt-get install -y nvidia-opencl-dev
```

## Clone repo

```bash
git clone https://github.com/YOUR_USERNAME/hash-miner.git
cd hash-miner
```

Kalau di server root, biasanya enak taruh di:

```bash
/root/hash-miner
```

## Buat file config

Copy contoh env:

```bash
cp .env.example .env
nano .env
```

Isi minimal:

```bash
PRIVATE_KEY=0xYOUR_64_HEX_PRIVATE_KEY_HERE
RPC_URL=https://your-ethereum-rpc.example
GPU=1
GPU_DEVICE_INDICES=0
GPU_BATCH=33554432
```

Untuk 4 GPU:

```bash
GPU=1
GPU_DEVICE_INDICES=0,1,2,3
GPU_BATCH=33554432
```

Kalau mau pakai beberapa RPC fallback:

```bash
RPC_URLS=https://eth.llamarpc.com,https://ethereum-rpc.publicnode.com,https://your-private-rpc.example
```

Kalau `RPC_URLS` diisi, script akan pilih RPC yang sehat otomatis. Kalau tidak, script pakai `RPC_URL`.

## Build

```bash
source "$HOME/.cargo/env"
cargo build --release
```

Binary ada di:

```bash
./target/release/hash-miner-rs
```

## Test jalan 30 detik

```bash
timeout 30s ./run-gpu-miner.sh
```

Kalau exit code `124`, itu normal. Artinya `timeout` yang menghentikan miner setelah 30 detik.

Output yang normal biasanya seperti ini:

```txt
Genesis complete — mining is open
GPU[0] self-test passed
5828982397.80 H/s | round 2s | attempts ...
```

Kalau multi GPU:

```txt
Mining epoch ... on GPU (4 devices)
7715467055.80 H/s | round ... | attempts ...
```

## Jalanin normal

Foreground:

```bash
./run-gpu-miner.sh
```

Cek GPU:

```bash
watch -n 2 nvidia-smi
```

Cek log:

```bash
tail -f logs/miner.log
```

## Jalanin di background

Ini lebih aman untuk VPS/container. Kalau SSH putus, miner tetap jalan.

```bash
cd /root/hash-miner
mkdir -p logs
nohup ./run-gpu-miner.sh >> logs/nohup.log 2>&1 < /dev/null &
echo $! > miner.pid
```

Cek process:

```bash
pgrep -af 'hash-miner-rs|run-gpu-miner'
```

Cek hashrate terakhir:

```bash
tail -30 logs/miner.log
```

Cek GPU:

```bash
nvidia-smi --query-gpu=index,name,utilization.gpu,power.draw,temperature.gpu --format=csv,noheader
```

## Stop miner

```bash
pkill -TERM -f '[h]ash-miner-rs|[r]un-gpu-miner.sh' || true
sleep 2
pkill -KILL -f '[h]ash-miner-rs|[r]un-gpu-miner.sh' || true
```

Verify:

```bash
pgrep -af 'hash-miner-rs|run-gpu-miner' || true
nvidia-smi
```

## Watchdog cron sederhana

Buat file:

```bash
nano /root/hash-miner/watchdog.sh
```

Isi:

```bash
#!/usr/bin/env bash
set -euo pipefail
cd /root/hash-miner
mkdir -p logs

if ! pgrep -f '[h]ash-miner-rs' >/dev/null; then
  echo "$(date -Is) miner mati, restart" >> logs/watchdog.log
  nohup ./run-gpu-miner.sh >> logs/nohup.log 2>&1 < /dev/null &
fi

nvidia-smi --query-gpu=index,utilization.gpu,power.draw,temperature.gpu --format=csv,noheader >> logs/watchdog.log || true
tail -5 logs/miner.log >> logs/watchdog.log || true
```

Aktifkan:

```bash
chmod +x /root/hash-miner/watchdog.sh
(crontab -l 2>/dev/null; echo '*/5 * * * * /root/hash-miner/watchdog.sh >/dev/null 2>&1') | crontab -
```

Cek cron:

```bash
crontab -l
```

## Optional systemd

Pakai ini cuma kalau VPS punya systemd. Banyak container Vast.ai tidak punya systemd, jadi `nohup` + cron lebih aman.

```bash
cat >/etc/systemd/system/hash-miner.service <<'EOF'
[Unit]
Description=HASH Miner
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
WorkingDirectory=/root/hash-miner
EnvironmentFile=/root/hash-miner/.env
ExecStart=/root/hash-miner/run-gpu-miner.sh
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now hash-miner
journalctl -u hash-miner -f
```

## Tuning cepat

1 GPU:

```bash
GPU_DEVICE_INDICES=0
GPU_BATCH=33554432
```

4 GPU:

```bash
GPU_DEVICE_INDICES=0,1,2,3
GPU_BATCH=33554432
```

Kalau GPU terlalu panas, turunkan power limit kalau provider mengizinkan:

```bash
nvidia-smi -pl 145
```

## Troubleshooting

### PRIVATE_KEY is not set

File `.env` belum ada atau belum diisi.

```bash
cp .env.example .env
nano .env
```

### No healthy RPC found

RPC di `RPC_URLS` mati atau rate limit. Isi `RPC_URL` langsung, atau ganti RPC.

### clinfo tidak melihat GPU

Pastikan `nvidia-smi` jalan dulu.

Lalu install OpenCL:

```bash
apt-get update
apt-get install -y ocl-icd-opencl-dev ocl-icd-libopencl1 nvidia-opencl-dev clinfo
```

### cargo tidak ada

Install Rust:

```bash
curl https://sh.rustup.rs -sSf | sh -s -- -y
source "$HOME/.cargo/env"
```

### Miner mati kalau SSH ditutup

Berarti lu jalanin foreground. Pakai mode background:

```bash
nohup ./run-gpu-miner.sh >> logs/nohup.log 2>&1 < /dev/null &
```

### GPU 0% tapi log masih ada H/s

Kadang `nvidia-smi` kebetulan sampling pas jeda kernel. Cek process dan log:

```bash
pgrep -af 'hash-miner-rs'
tail -20 logs/miner.log
```

## Sebelum commit ke GitHub

Jalankan ini dulu:

```bash
rm -f .env
rm -rf logs target

git status --short
git grep -n "PRIVATE_KEY=" -- . ':!.env.example' || true
git grep -nE "0x[a-fA-F0-9]{64}" -- . ':!.env.example' || true
git grep -nE "rpc\.ankr\.com/eth/[A-Za-z0-9_-]+|alchemy\.com/v2/[A-Za-z0-9_-]+|infura\.io/v3/[A-Za-z0-9_-]+" -- . || true
```

Kalau muncul private key, RPC token private, atau file yang kelihatan berbahaya, hapus dulu. Jangan push.

## File yang tidak boleh masuk GitHub

- `.env`
- private key
- private RPC/API key
- wallet file seperti `.json`, `.csv`, seed phrase, keystore
- log yang mungkin berisi address, RPC token, atau error sensitif
- file mencurigakan seperti binary asing, script obfuscated, malware/virus, atau file yang lu tidak tahu asalnya
- `logs/`
- `target/`

## License

MIT
