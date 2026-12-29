#!/usr/bin/env bash
# Ocean's 12 installer (two DGX Sparks). Run on the head Spark. Safe to re-run: finished steps are skipped.
#   WORKER=spark-worker bash install.sh
# Options: DATA (default ~/oceans12-data, same path on both Sparks), KEEP_SOURCE=1, NO_START=1, FRESH_WEIGHTS=1 (replace an older version of the weights)
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATA="${DATA:-$HOME/oceans12-data}"; WORKER="${WORKER:-}"; CONF="${O12_CONF:-$HOME/.config/oceans12.conf}"
HF_REPO="dealignai/DeepSeek-V4.1-Flash-1214-UNCENSORED-JANGHT3.0"
HF_REV="a2e59b0a68518a3d5a93cdfd816b9b453fe31b4f"
SRC="$DATA/source"; PACK="$DATA/pack"; ENGRAM="$DATA/engram"; ENGINE="$DATA/engine"
SIZE0=105824104448; SIZE1=105428844544      # finished weight files, bytes
OLD0=105694580736; OLD1=105299320832        # the same, made from the weights of the first seven updates (f09e00cd)
E1=model-00047-of-00048.safetensors; E2=model-00048-of-00048.safetensors
say() { printf '\n\033[1m== %s\033[0m\n' "$*"; }
die() { printf '\033[31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }
[ -n "$WORKER" ] || die "set WORKER to the SSH name of the second Spark, e.g. WORKER=spark-worker bash install.sh"
W() { ssh -n -o BatchMode=yes "$WORKER" "$@"; }
export RSYNC_RSH="ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new"
size() { stat -c %s "$1" 2>/dev/null || echo 0; }
# big files go over the cable (same login and key as $WORKER), or over the normal network if that address refuses.
# --size-only: every finished file was checked or measured already, so one of the right size is never sent twice
tow() { local o=(-a --partial --size-only --info=progress2); RSYNC_RSH="$RSYNC_RSH -o HostName=$WORKER_IP" rsync "${o[@]}" "$1" "$WORKER:$2" || rsync "${o[@]}" "$1" "$WORKER:$2"; }
wsize() { W "stat -c %s '$1' 2>/dev/null || echo 0"; }

# ------------------------------------------------------------------ 1. checks
say "1/6 Checking both Sparks"
probe='uname -m; nvidia-smi --query-gpu=name --format=csv,noheader; nvidia-smi --query-gpu=driver_version --format=csv,noheader; [ -e /usr/local/cuda/lib64/libcublasLt.so.13 ] && [ -e /usr/local/cuda/lib64/libcudart.so.13 ] && echo cuda13 || echo no-cuda13; ldconfig -p | grep -q libibverbs.so.1 && echo verbs || echo no-verbs'
for n in head worker; do
  out="$([ $n = head ] && bash -c "$probe" || W "$probe")" || die "cannot reach the $n Spark"
  mapfile -t f <<< "$out"; echo "  $n: ${f[*]}"
  [ "${f[0]}" = aarch64 ] && [[ "${f[1]}" == *GB10* ]] || die "$n is not a DGX Spark"
  [ "${f[3]}" = cuda13 ] || die "$n: CUDA 13 libraries missing in /usr/local/cuda/lib64 (install cuda-toolkit-13-0)"
  [ "${f[4]}" = verbs ] || die "$n: libibverbs1 missing (sudo apt install libibverbs1 ibverbs-providers)"
done
links='for d in /sys/class/infiniband/*; do [ "$(cut -c1 "$d/ports/1/state")" = 4 ] || continue; n=$(ls "$d/device/net" | head -1); for a in $(ip -4 -o addr show dev "$n" | tr -s " " | cut -d" " -f4); do echo "$(basename "$d") ${a%/*} $(cat "/sys/class/net/$n/mtu")"; done; done'
mapfile -t HL < <(bash -c "$links"); mapfile -t WL < <(W "$links")
HEAD_VERBS=""; WORKER_VERBS=""; HEAD_IP=""; WORKER_IP=""; used=" "
for h in "${HL[@]}"; do
  read -r hd hi hm <<< "$h"; case " ${HEAD_VERBS//,/ } " in *" $hd "*) continue;; esac
  for w in "${WL[@]}"; do
    read -r wd wi wm <<< "$w"
    [ "${hi%.*}" = "${wi%.*}" ] && [ "$hi" != "$wi" ] && [[ "$used" != *" $wd "* ]] || continue
    ping -c1 -W1 "$wi" >/dev/null 2>&1 || continue
    HEAD_VERBS+="${HEAD_VERBS:+,}$hd"; WORKER_VERBS+="${WORKER_VERBS:+,}$wd"; used+="$wd "
    [ -n "$HEAD_IP" ] || { HEAD_IP=$hi; WORKER_IP=$wi; }
    echo "  link: $hd <-> $wd, MTU $hm/$wm"; [ "$hm" -ge 9000 ] && [ "$wm" -ge 9000 ] || echo "  (set MTU 9000 on both ends for full speed)"
    break
  done
done
[ -n "$HEAD_IP" ] || die "no working ConnectX-7 link between the Sparks: give both ends an address in the same /24 and check the cable"
[[ "$HEAD_VERBS" == *,* ]] || echo "  only one of the cable's two network devices has an address; give the second one its own /24 for full speed"
W "mkdir -p '$PACK' '$ENGRAM' '$ENGINE'"; mkdir -p "$PACK" "$ENGRAM" "$ENGINE" "$SRC" "$(dirname "$CONF")"

# ------------------------------------------------------------------ 2. engine
say "2/6 Engine"
(cd "$HERE/engine" && sha256sum -c --quiet engine.sha256) || die "engine file damaged; pull the repo again"
tar -xzf "$HERE"/engine/oceans12-engine.tar.gz -C "$ENGINE"
rsync -a "$ENGINE/" "$WORKER:$ENGINE/"
if LD_LIBRARY_PATH="$ENGINE:/usr/local/cuda/lib64" ldd "$ENGINE/libds41j.so" "$ENGINE/ds41-serve" | grep "not found"; then die "libraries missing on the head (see above)"; fi
echo "  installed in $ENGINE on both"

# ------------------------------------------------------------------ 3. weights
# Halves made from the older weights keep working. They are only replaced when asked for, since that is a 384 GiB download.
if [ "$(size "$PACK/rank0.ds41j")" = $OLD0 ] && [ "$(wsize "$PACK/rank1.ds41j")" = $OLD1 ] && [ "${FRESH_WEIGHTS:-0}" != 1 ]; then
  echo "  keeping the older version of the weights; FRESH_WEIGHTS=1 replaces it with the newer one"; SIZE0=$OLD0; SIZE1=$OLD1
fi
need0=0; [ "$(size "$PACK/rank0.ds41j")" = $SIZE0 ] || need0=1
need1=0; [ "$(wsize "$PACK/rank1.ds41j")" = $SIZE1 ] || need1=1
needE=0; for f in $E1 $E2 engram_aux.safetensors; do [ -f "$ENGRAM/$f" ] || needE=1; done
say "3/6 Weights from Hugging Face ($HF_REPO, 384 GiB)"
if [ $((need0+need1+needE)) -gt 0 ] || [ ! -f "$PACK/tokenizer.json" ]; then
  if [ ! -f "$SRC/.checked-$HF_REV" ]; then
    have=$(du -s --block-size=1G "$SRC" | cut -f1); free=$(df --output=avail --block-size=1G "$DATA" | tail -1 | tr -d ' ')
    [ $((free + have)) -ge 610 ] || die "the head needs about 610 GiB free in $DATA while installing (has $((free + have)))"
    command -v hf >/dev/null || die "install the Hugging Face CLI first: pip install -U 'huggingface_hub[cli]'"
    echo "  read the licence on the model page first: https://huggingface.co/$HF_REPO"
    hf download "$HF_REPO" --revision "$HF_REV" --local-dir "$SRC"
    echo "  checking every file against its published checksum (several minutes)"
    (cd "$SRC" && sha256sum -c --quiet "$HERE/weights.sha256") || die "a weight file is damaged; delete the one named above from $SRC and run again"
    touch "$SRC/.checked-$HF_REV"
  fi
else echo "  already in place"; fi

# ------------------------------------------------------------------ 4. split
say "4/6 One half for each Spark (about 35 minutes per half)"
P="env LD_LIBRARY_PATH=$ENGINE $ENGINE/ds41j_pack --model $SRC --tp 2"
if [ $need1 = 1 ]; then
  wf=$(W "df --output=avail --block-size=1G '$DATA' | tail -1" | tr -d ' '); [ "$wf" -ge 100 ] || die "the worker needs about 310 GiB free in $DATA"
  [ "$(size "$PACK/rank1.ds41j")" = $SIZE1 ] || $P --out "$PACK" --rank 1 | tail -2
  [ "$(size "$PACK/rank1.ds41j")" = $SIZE1 ] || die "the worker's half has the wrong size"
  tow "$PACK/rank1.ds41j" "$PACK/"
fi
if [ "$(wsize "$PACK/rank1.ds41j")" = $SIZE1 ]; then rm -f "$PACK/rank1.ds41j"; else die "the copy to the worker is incomplete; run again"; fi
[ $need0 = 0 ] || $P --out "$PACK" --rank 0 | tail -2
[ "$(size "$PACK/rank0.ds41j")" = $SIZE0 ] || die "the head's half has the wrong size"

# ------------------------------------------------------------------ 5. memory tables, settings
say "5/6 Memory tables (190 GiB on each Spark) and settings"
for f in $E1 $E2 engram_aux.safetensors; do [ -f "$ENGRAM/$f" ] || ln "$SRC/engram/$f" "$ENGRAM/$f"; done
[ -f "$PACK/tokenizer.json" ] || cp "$SRC"/{tokenizer.json,tokenizer_config.json,config.json,generation_config.json} "$PACK/"
tow "$ENGRAM/" "$ENGRAM/"
if [ -f "$SRC/.checked-$HF_REV" ] && [ "${KEEP_SOURCE:-0}" != 1 ]; then
  echo "  removing the downloaded parts that are now inside the two halves (KEEP_SOURCE=1 keeps them)"
  rm -f "$SRC"/model-*-of-0005[45].safetensors "$SRC"/dspark/dspark.safetensors "$SRC"/.checked "$SRC/.checked-$HF_REV"
fi
cat > "$CONF" <<C
DATA="$DATA"
WORKER="$WORKER"
HEAD_IP="$HEAD_IP"
WORKER_IP="$WORKER_IP"
HEAD_VERBS="$HEAD_VERBS"
WORKER_VERBS="$WORKER_VERBS"
C
chmod +x "$HERE/oceans12"

# ------------------------------------------------------------------ 6. start
if [ "${NO_START:-0}" = 1 ]; then say "Done. Start with: $HERE/oceans12 start"; exit 0; fi
say "6/6 Start and a short test"
"$HERE/oceans12" start
. "$HERE/profiles/oceans12-tp2.env"; API_KEY="$API_KEY" bash "$HERE/tools/smoke.sh" 127.0.0.1 "$PORT"
say "Ready. Stop: $HERE/oceans12 stop   Start: $HERE/oceans12 start"
