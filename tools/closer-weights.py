#!/usr/bin/env python3
"""closer-weights.py --packer ds41j_pack --out DIR --work DIR [--rank 0|1]: makes the two small files that bring the 3.0 weights closer to the original.
It fetches only the experts of six layers, by byte range, and never the whole models:
  older/  layers 0, 4, 6, 15 and 19 from an older version of the same 3.0 weights (they are smaller there)
  layer39/  the last layer in the original's own 4 bits
Both are split for two Sparks: DIR/older/rank{0,1}.ds41j and DIR/layer39/rank{0,1}.ds41j. An interrupted download goes on where it stopped. Python 3.9 or newer, nothing to install."""
import argparse, hashlib, json, os, struct, subprocess, sys, threading, time, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
ap.add_argument("--packer", required=True), ap.add_argument("--out", required=True), ap.add_argument("--work", required=True)
ap.add_argument("--rank", choices=("0", "1", "all"), default="all"), ap.add_argument("--sources", default=str(Path(__file__).with_name("closer-weights.json")))
a = ap.parse_args()
HF, PIECE = os.environ.get("HF_ENDPOINT", "https://huggingface.co").rstrip("/"), 32 << 20


def stop(why):
    sys.exit("ERROR: " + why)


def get(url, lo=None, hi=None):   # bytes lo..hi-1, or the whole small file
    head = {"User-Agent": "closer-weights"}
    if lo is not None:
        head["Range"] = f"bytes={lo}-{hi - 1}"
    if os.environ.get("HF_TOKEN"):
        head["Authorization"] = "Bearer " + os.environ["HF_TOKEN"]
    why = ""
    for i in range(6):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=head), timeout=120) as r:
                if lo is not None and r.status != 206:
                    stop("the download server does not send parts of files")
                d = r.read()
            if lo is None or len(d) == hi - lo:
                return d
            why = "came up short"
        except urllib.error.HTTPError as e:
            if e.code in (401, 403, 404):
                stop(f"{url}: {e}. Accept the licence on the model page and set HF_TOKEN if it asks for one")
            why = str(e)
        except OSError as e:
            why = str(e)
        time.sleep(2 ** i)
    stop(f"{url}: {why}")


def fetch(src, folder):   # one safetensors file with only the experts of the wanted layers
    base = f"{HF}/{src['repo']}/resolve/{src['revision']}/"
    index = get(base + "model.safetensors.index.json")
    if hashlib.sha256(index).hexdigest() != src["index_sha256"]:
        stop(f"{src['repo']}: not the expected file list")
    pre = tuple(f"layers.{l}.ffn.experts." for l in src["layers"])
    shard = {n: f for n, f in json.loads(index)["weight_map"].items() if n.startswith(pre)}
    if {n.split(".")[1] for n in shard} != {str(l) for l in src["layers"]}:
        stop(f"{src['repo']}: a layer is missing")
    head, runs, at = {}, [], 0
    for f in sorted(set(shard.values())):
        n = struct.unpack("<Q", get(base + f, 0, 8))[0]
        table = json.loads(get(base + f, 8, 8 + n))
        for name in sorted((x for x in shard if shard[x] == f), key=lambda x: table[x]["data_offsets"][0]):
            t = table[name]
            lo, hi = t["data_offsets"]
            head[name] = {"dtype": t["dtype"], "shape": t["shape"], "data_offsets": [at, at + hi - lo]}
            if runs and runs[-1][0] == f and runs[-1][2] == 8 + n + lo:   # neighbours in the file come in one piece
                runs[-1][2] += hi - lo
            else:
                runs.append([f, 8 + n + lo, 8 + n + hi, at])
            at += hi - lo
    h = json.dumps(head).encode()
    h += b" " * (-len(h) % 8)
    folder.mkdir(parents=True, exist_ok=True)
    path, done_path = folder / "experts.safetensors", folder / "done.txt"
    total, lead = 8 + len(h) + at, struct.pack("<Q", len(h)) + h
    done = set()
    if path.exists() and path.stat().st_size == total and done_path.exists():
        with open(path, "rb") as fh:
            if fh.read(len(lead)) == lead:
                done = set(done_path.read_text().split())
    if not done:
        done_path.unlink(missing_ok=True)
        with open(path, "wb") as fh:
            fh.write(lead)
            fh.truncate(total)
    jobs = [(f, p, min(p + PIECE, hi), len(lead) + to + p - lo) for f, lo, hi, to in runs for p in range(lo, hi, PIECE)]
    left = [j for j in jobs if str(j[3]) not in done]
    print(f"{src['repo']}: {at / 1e9:.1f} GB, {sum(j[2] - j[1] for j in left) / 1e9:.1f} GB still to fetch", flush=True)
    log_lock = threading.Lock()
    with open(path, "r+b") as fh, open(done_path, "a") as log, ThreadPoolExecutor(8) as pool:
        def one(j):
            d = get(base + j[0], j[1], j[2])
            view, off = memoryview(d), 0
            while off < len(view):
                n = os.pwrite(fh.fileno(), view[off:], j[3] + off)
                if n <= 0:
                    stop(f"{src['repo']}: short write to {path}")
                off += n
            with log_lock:
                log.write(f"{j[3]}\n")
                log.flush()
        try:
            for i, _ in enumerate(pool.map(one, left), 1):
                if i % 32 == 0:
                    print(f"  {i} of {len(left)} parts", flush=True)
        except BaseException:
            pool.shutdown(wait=False, cancel_futures=True)
            raise
        os.fsync(fh.fileno())
    (folder / "config.json").write_text("{}")
    (folder / "model.safetensors.index.json").write_text(json.dumps({"weight_map": {n: path.name for n in head}}))


def sha(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while d := f.read(16 << 20):
            h.update(d)
    return h.hexdigest()


ranks = ("0", "1") if a.rank == "all" else (a.rank,)
for name, src in json.loads(Path(a.sources).read_text()).items():
    out, work = Path(a.out) / name, Path(a.work) / name
    need = [r for r in ranks if not ((out / f"rank{r}.ds41j").exists() and sha(out / f"rank{r}.ds41j") == src["sha256"][r])]
    if not need:
        print(f"{name}: already in place")
        continue
    fetch(src, work)
    out.mkdir(parents=True, exist_ok=True)
    for r in need:
        p = subprocess.run([a.packer, "--model", work, "--out", out, "--tp", "2", "--rank", r, "--experts", ",".join(map(str, src["layers"]))], capture_output=True, text=True)
        if p.returncode:
            stop(f"{name}: could not split: {(p.stderr or p.stdout)[-400:]}")
        got = sha(out / f"rank{r}.ds41j")
        if src["sha256"][r] == "PRINT":
            print(f"{name} rank{r} {got}")
        elif got != src["sha256"][r]:
            (out / f"rank{r}.ds41j").unlink()
            (work / "done.txt").unlink(missing_ok=True)
            stop(f"{name} rank{r}: the finished file is damaged (got {got}, expected {src['sha256'][r]}), run it again to fetch it anew")
    print(f"{name}: ready", flush=True)
