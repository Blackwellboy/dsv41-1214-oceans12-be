#!/usr/bin/env bash
# Ocean's 12 installer (two DGX Sparks). Run on the head Spark. Safe to re-run: finished steps are skipped.
#   WORKER=spark-worker bash install.sh
# Options: DATA (default ~/oceans12-data, same path on both Sparks), KEEP_SOURCE=1, NO_START=1, FRESH_WEIGHTS=1 (replace an older version of the weights),
#   CLOSER=0 (leave out the two small add-on files that bring the weights closer to the original)
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKER="${WORKER:-}"; CONF="${O12_CONF:-$HOME/.config/oceans12.conf}"
if [ -z "${DATA:-}" ] && [ -f "$CONF" ]; then
  DATA=$( . "$CONF"; printf '%s' "$DATA" )
fi
# -s: a link stays as it is, because the worker may keep the same folder in another place
DATA=$(realpath -ms "${DATA:-$HOME/oceans12-data}")
case "$DATA" in *"'"*|*:*|*,*) echo "DATA cannot contain a single quote, colon or comma" >&2; exit 1;; esac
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
size() { stat -Lc %s "$1" 2>/dev/null || echo 0; }
# big files go over the cable (same login and key as $WORKER), or over the normal network if that address refuses.
# Skip complete large files during transfer. Check their contents separately.
tow() { local o=(-a --partial-dir=.oceans12-partial "${3:---size-only}" --info=progress2); RSYNC_RSH="$RSYNC_RSH -o HostName=$WORKER_IP" rsync "${o[@]}" "$1" "$WORKER:$2" || rsync "${o[@]}" "$1" "$WORKER:$2"; }
wsize() { W "stat -Lc %s '$1' 2>/dev/null || echo 0"; }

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
# Prepare both copies away from the running release. Use the new packer
# here, but leave the installed programs and settings alone until step 7.
LIVE="$ENGINE"
ENGINE=$(mktemp -d "$DATA/.engine.XXXXXXXX")
pending=""
staged=0
cleanup() {
  rm -rf -- "$ENGINE"
  if [ -n "$pending" ]; then rm -f -- "$pending"; fi
  if [ "$staged" = 1 ]; then W "rm -rf -- '$ENGINE'" || true; fi
}
trap cleanup EXIT
tar -xzf "$HERE"/engine/oceans12-engine.tar.gz -C "$ENGINE"
check_engine() {
  local dir=$1 out
  [ -x "$dir/$2" ] && [ -x "$dir/ds41j_pack" ] || return 1
  out=$(LD_LIBRARY_PATH="$dir:/usr/local/cuda/lib64" ldd "$dir/libds41j.so" "$dir/$2" "$dir/ds41j_pack") || return 1
  if grep -F "not found" <<< "$out"; then return 1; fi
}
check_engine "$ENGINE" janght-serve || die "check the engine and libraries on the head"
W "mkdir '$ENGINE'"
staged=1
rsync -a "$ENGINE/" "$WORKER:$ENGINE/"
W "$(declare -f check_engine); check_engine '$ENGINE' ds41j_worker" || die "check the engine and libraries on the worker"

# ------------------------------------------------------------------ 3. weights
# Halves made from the older weights keep working. They are only replaced when asked for, since that is a 384 GiB download.
if [ "$(size "$PACK/rank0.ds41j")" = $OLD0 ] && [ "$(wsize "$PACK/rank1.ds41j")" = $OLD1 ] && [ "${FRESH_WEIGHTS:-0}" != 1 ]; then
  echo "  keeping the older version of the weights; FRESH_WEIGHTS=1 replaces it with the newer one"; SIZE0=$OLD0; SIZE1=$OLD1
  [ "${CLOSER:-1}" = 0 ] || echo "  the closer add-on files were only tested with the newer weights, so they are left out here"; CLOSER=0
fi
need0=0; [ "$(size "$PACK/rank0.ds41j")" = $SIZE0 ] || need0=1
need1=0; [ "$(wsize "$PACK/rank1.ds41j")" = $SIZE1 ] || need1=1
# Only use digests made by a successful split of this weight version.
# Earlier installers left no reference checksum for an existing half.
check_half() {
  local file="rank$1.ds41j" sum="$PACK/.rank$1-$2.sha256" got
  [ -s "$sum" ] || return 0
  if [ "$3" = head ]; then got=$(sha256sum < "$PACK/$file")
  else got=$(W "sha256sum < '$PACK/$file'"); fi
  [ "$got" = "$(cat "$sum")" ] || die "$PACK/$file is damaged on the $3; move it aside and run again"
}
if [ "$need0" = 0 ]; then check_half 0 "$SIZE0" head; fi
if [ "$need1" = 0 ]; then check_half 1 "$SIZE1" worker; fi
# These files stay in the download folder even after the split.
if [ ! -s "$PACK/tokenizer.json" ] && [ -s "$SRC/tokenizer.json" ]; then
  cp --remove-destination "$SRC/tokenizer.json" "$PACK/"
fi
needE=0
for f in $E1 $E2 engram_aux.safetensors; do
  [ ! -s "$ENGRAM/$f" ] || continue
  if [ -s "$SRC/engram/$f" ] && (cd "$SRC" && grep -F "  engram/$f" "$HERE/weights.sha256" | sha256sum --check --status); then
    ln -f "$SRC/engram/$f" "$ENGRAM/$f"
  else
    needE=1
  fi
done
# Worker budget for a new install: one half, memory tables and add-ons.
# Only credit complete files. A partial rsync still needs a replacement.
ADD="$PACK/closer"
want="$(sha256sum < "$HERE/tools/closer-weights.json" | cut -d" " -f1)"
# The ready flag selects the add-ons for start. It does not prove that
# the files are still intact, or even that this is the same worker.
addons_ok() {
  local sums
  sums=$(python3 -c '
import json, sys
for group, src in json.load(open(sys.argv[1])).items():
    print(src["sha256"][sys.argv[2]], "", group + "/rank" + sys.argv[2] + ".ds41j")
' "$HERE/tools/closer-weights.json" "$1") || return 1
  if [ "$1" = 0 ]; then
    (cd "$ADD" && sha256sum --check --status <<< "$sums") 2>/dev/null
  else
    W "cd '$ADD' && sha256sum --check --status <<< '$sums'" 2>/dev/null
  fi
}
add0=0; add1=0
if [ "${CLOSER:-1}" != 0 ]; then
  [ ! -f "$ADD/ready" ] || echo "  checking the closer weights on both Sparks"
  addons_ok 0 || add0=1
  addons_ok 1 || add1=1
fi
worker_need=$((100 * need1))
tables=190
if [ "$needE" = 0 ]; then
  missing=0; count=0
  for f in $E1 $E2 engram_aux.safetensors; do
    bytes=$(size "$ENGRAM/$f")
    if [ "$(wsize "$ENGRAM/$f")" != "$bytes" ]; then
      missing=$((missing + bytes)); count=$((count + 1))
    fi
  done
  if [ "$count" -lt 3 ]; then tables=$(((missing + 1024**3 - 1) / 1024**3)); fi
fi
worker_need=$((worker_need + tables + 20 * add1))
wf=$(W "df --output=avail --block-size=1G '$DATA' | tail -1" | tr -d ' ')
[ "$wf" -ge "$worker_need" ] || die "the worker needs about $worker_need GiB free in $DATA (has $wf)"
say "3/6 Weights from Hugging Face ($HF_REPO, 384 GiB)"
if [ $((need0+need1+needE)) -gt 0 ] || [ ! -s "$PACK/tokenizer.json" ]; then
  free=$(df --output=avail --block-size=1G "$DATA" | tail -1 | tr -d ' ')
  if [ -f "$SRC/.checked-$HF_REV" ]; then
    [ "$free" -ge 100 ] || die "the head needs about 100 GiB free in $DATA to finish the split (has $free)"
  else
    # Count only downloads towards the initial 610 GiB, not unrelated files.
    have=$(cd "$SRC" && awk '{print $2}' "$HERE/weights.sha256" | while read -r name; do
      if [ -f "$name" ]; then stat -c %b "$name"; fi
    done | awk '{s+=$1} END {print int(s/2097152)}')
    [ "$have" -le 384 ] || have=384
    [ $((free + have)) -ge 610 ] || die "the head needs about 610 GiB including downloads in $DATA (has $((free + have)))"
    command -v hf >/dev/null || die "install the Hugging Face CLI first: pip install -U 'huggingface_hub[cli]'"
    echo "  read the licence on the model page first: https://huggingface.co/$HF_REPO"
    hf download "$HF_REPO" --revision "$HF_REV" --local-dir "$SRC"
  fi
  # The marker saves a download on retry, but files can change after a failed split.
  echo "  checking every file against its published checksum (several minutes)"
  (cd "$SRC" && sha256sum -c --quiet "$HERE/weights.sha256") || {
    rm -f "$SRC/.checked-$HF_REV"
    die "a weight file is damaged; delete the one named above from $SRC and run again"
  }
  touch "$SRC/.checked-$HF_REV"
else echo "  already in place"; fi

# ------------------------------------------------------------------ 4. split
say "4/6 One half for each Spark (about 35 minutes per half)"
# A stopped packer can leave a full-length file without its final header.
# Reuse the scratch directory after a power cut, never that unfinished rank.
split_rank() {
  local f tmp="$PACK/.oceans12-building" file="rank$1.ds41j"
  mkdir -p "$tmp"
  LD_LIBRARY_PATH="$ENGINE" "$ENGINE/ds41j_pack" --model "$SRC" --tp 2 --out "$tmp" --rank "$1" | tail -2
  [ "$(size "$tmp/$file")" = "$2" ] || die "$file has the wrong size"
  sha256sum < "$tmp/$file" > "$tmp/digest"
  mv -f "$tmp/digest" "$PACK/.rank$1-$2.sha256"
  mv -f "$tmp/$file" "$PACK/"
  for f in tokenizer.json tokenizer_config.json config.json generation_config.json; do
    if [ -f "$tmp/$f" ]; then mv -f "$tmp/$f" "$PACK/"; fi
  done
}
if [ $need1 = 1 ]; then
  if [ "$(size "$PACK/rank1.ds41j")" = "$SIZE1" ] && [ -s "$PACK/.rank1-$SIZE1.sha256" ]; then
    check_half 1 "$SIZE1" head
  else
    split_rank 1 "$SIZE1"
  fi
  [ "$(size "$PACK/rank1.ds41j")" = $SIZE1 ] || die "the worker's half has the wrong size"
  tow "$PACK/rank1.ds41j" "$PACK/"
fi
[ "$(wsize "$PACK/rank1.ds41j")" = $SIZE1 ] || die "the copy to the worker is incomplete; run again"
if [ $need1 = 1 ]; then rm -f "$PACK/rank1.ds41j"; fi
[ $need0 = 0 ] || split_rank 0 "$SIZE0"
[ "$(size "$PACK/rank0.ds41j")" = $SIZE0 ] || die "the head's half has the wrong size"

# ------------------------------------------------------------------ 5. memory tables, settings
say "5/6 Memory tables (190 GiB on each Spark) and settings"
for f in $E1 $E2 engram_aux.safetensors; do [ -s "$ENGRAM/$f" ] || ln -f "$SRC/engram/$f" "$ENGRAM/$f"; done
[ -s "$PACK/tokenizer.json" ] || cp --remove-destination "$SRC"/{tokenizer.json,tokenizer_config.json,config.json,generation_config.json} "$PACK/"
echo "  checking the memory tables on both Sparks (about 4 minutes, nothing is printed meanwhile)"
tablesums=$(grep '  engram/' "$HERE/weights.sha256")
(cd "$DATA" && sha256sum --check --quiet <<< "$tablesums") || die "damaged memory table on the head; move the named file aside and run again"
for f in $E1 $E2 engram_aux.safetensors; do tow "$ENGRAM/$f" "$ENGRAM/"; done
W "cd '$DATA' && sha256sum --check --quiet <<< '$tablesums'" || die "damaged memory table on the worker; move the named file aside and run again"
if [ -f "$SRC/.checked-$HF_REV" ] && [ "${KEEP_SOURCE:-0}" != 1 ]; then
  echo "  removing the downloaded parts that are now inside the two halves (KEEP_SOURCE=1 keeps them)"
  rm -f "$SRC"/model-000{01..54}-of-00054.safetensors "$SRC"/model-000{01..55}-of-00055.safetensors "$SRC"/dspark/dspark.safetensors "$SRC/.checked-$HF_REV"
fi
pending=$(mktemp "$CONF.XXXXXXXX")
printf 'DATA=%q\nWORKER=%q\nHEAD_IP=%q\nWORKER_IP=%q\nHEAD_VERBS=%q\nWORKER_VERBS=%q\n' \
  "$DATA" "$WORKER" "$HEAD_IP" "$WORKER_IP" "$HEAD_VERBS" "$WORKER_VERBS" > "$pending"
chmod +x "$HERE/oceans12"

# ------------------------------------------------------------------ 6. closer weights
# Two small files per Spark, made here from public downloads (30 GB): five layers from an older version of the same weights and the last
# layer in the original's own 4 bits. They replace those layers when the engine starts. The halves themselves are not changed.
if [ "${CLOSER:-1}" != 0 ]; then
  say "Closer weights (30 GB from Hugging Face, one time)"
  if [ $((add0 + add1)) = 0 ]; then echo "  already in place"
  else
    free=$(df --output=avail --block-size=1G "$DATA" | tail -1 | tr -d ' ')
    [ "$free" -ge 65 ] || die "the closer weights need about 65 GiB free in $DATA for a while (has $free); CLOSER=0 leaves them out"
    make() { LD_LIBRARY_PATH="$ENGINE:/usr/local/cuda/lib64" python3 "$HERE/tools/closer-weights.py" --packer "$ENGINE/ds41j_pack" --out "$ADD" --work "$DATA/closer-source" --rank "$1"; }
    if [ "$add1" = 1 ]; then
      make 1
      W "mkdir -p '$ADD/older' '$ADD/layer39'"
      for k in older layer39; do tow "$ADD/$k/rank1.ds41j" "$ADD/$k/" --ignore-times; done
      addons_ok 1 || die "the copy of the closer weights to the worker is damaged; run again"
      rm -f "$ADD"/older/rank1.ds41j "$ADD"/layer39/rank1.ds41j
    fi
    if [ "$add0" = 1 ]; then make 0; fi
    rm -f "$DATA/closer-source"/{older,layer39}/{experts.safetensors,done.txt,config.json,model.safetensors.index.json}
    rmdir "$DATA/closer-source"/{older,layer39} "$DATA/closer-source" 2>/dev/null || true
  fi
  echo "$want" > "$ENGINE/ready"
fi

# ------------------------------------------------------------------ 7. start
activate() {
  mv -f "$1"/{libds41j.so,ds41j_worker,ds41j_pack,janght-serve} "$2/" && rm -f "$2/ds41-serve"
}
W "$(declare -f activate); activate '$ENGINE' '$LIVE'"
activate "$ENGINE" "$LIVE"
if [ "${CLOSER:-1}" = 0 ]; then rm -f "$ADD/ready"
elif [ -f "$ENGINE/ready" ]; then mv -f "$ENGINE/ready" "$ADD/ready"; fi
mv -f "$pending" "$CONF"
trap - EXIT
cleanup
echo "  installed in $LIVE on both"
if [ "${NO_START:-0}" = 1 ]; then say "Done. Start with: $HERE/oceans12 start"; exit 0; fi
say "6/6 Start and a short test"
"$HERE/oceans12" start
. "$HERE/profiles/oceans12-tp2.env"; API_KEY="$API_KEY" bash "$HERE/tools/smoke.sh" 127.0.0.1 "$PORT"
say "Ready. Stop: $HERE/oceans12 stop   Start: $HERE/oceans12 start"
