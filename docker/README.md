# Ocean's 12 in Docker

Runs the two halves of Ocean's 12 as containers instead of user units: `oceans12-head` on the head Spark and
`oceans12-worker` on the worker. The engine comes from `engine/` in this repository; the weights and memory tables stay
in `DATA` on each Spark and are mounted into the containers.

## What you need

- 2x DGX Spark with the same driver, one QSFP cable and addresses on it as in the main [README](../README.md).
- Docker with the NVIDIA Container Toolkit on both Sparks, and Docker Compose v2 on both Sparks.
- SSH without a password from the head to the worker, `rsync` and the Hugging Face command line tool on the head.
- Free disk: about **610 GiB on the head** while preparing (about 300 GiB afterwards) and **310 GiB on the worker**.

The Sparks themselves don't need the CUDA 13 libraries or `libibverbs1`: the image has them.

## Install

On the **head**, in `docker/`, use Bash. If a step fails, fix it and repeat that step before going on.

1. Settings: `cp oceans12.env.example oceans12.env` and fill in every `<placeholder>`. `ibdev2netdev` shows the RDMA
   device of each cable port. Quote paths with spaces in the settings file.

2. Build the image once and copy it to the worker, so both run the same one:

   ```sh
   docker compose --env-file oceans12.env --profile rank0 build rank0
   docker save oceans12 | ssh spark-worker docker load
   ```

3. Download the weights and check them (384 GiB). Read the license on the model page first.

   ```sh
   set -a; . ./oceans12.env; set +a
   mkdir -p "$DATA/source" "$DATA/pack" "$DATA/engram"
   hf download dealignai/DeepSeek-V4.1-Flash-1214-UNCENSORED-JANGHT3.0 \
     --revision a2e59b0a68518a3d5a93cdfd816b9b453fe31b4f --local-dir "$DATA/source"
   sums="$(cd .. && pwd)/weights.sha256"; (cd "$DATA/source" && sha256sum -c --quiet "$sums")
   ```

4. Make the worker's half (about 35 minutes), copy it over and check its size, then make the head's half. Making one
   half at a time keeps the head under about 610 GiB.

   ```sh
   (
     set -e
     docker compose --env-file oceans12.env run --rm prep \
       '/opt/oceans12/ds41j_pack --model "$DATA/source" --tp 2 --out "$DATA/pack" --rank 1'
     test "$(stat -c %s "$DATA/pack/rank1.ds41j")" = 105428844544

     ssh spark-worker "mkdir -p '$DATA/pack' '$DATA/engram'"
     rsync -a --partial-dir=.oceans12-partial --info=progress2 "$DATA/pack/rank1.ds41j" "spark-worker:$DATA/pack/"
     test "$(ssh spark-worker "stat -c %s '$DATA/pack/rank1.ds41j'")" = 105428844544
     rm -f "$DATA/pack/rank1.ds41j"

     docker compose --env-file oceans12.env run --rm prep \
       '/opt/oceans12/ds41j_pack --model "$DATA/source" --tp 2 --out "$DATA/pack" --rank 0'
     test "$(stat -c %s "$DATA/pack/rank0.ds41j")" = 105824104448
   )
   ```

5. Memory tables (190 GiB on each Spark) and tokenizer, then remove the downloaded parts that are now inside the halves:

   ```sh
   (
     set -e
     for f in model-00047-of-00048.safetensors model-00048-of-00048.safetensors engram_aux.safetensors; do
       [ "$DATA/source/engram/$f" -ef "$DATA/engram/$f" ] || ln "$DATA/source/engram/$f" "$DATA/engram/$f"
     done
     cp "$DATA/source"/{tokenizer.json,tokenizer_config.json,config.json,generation_config.json} "$DATA/pack/"
     for f in model-00047-of-00048.safetensors model-00048-of-00048.safetensors engram_aux.safetensors; do
       rsync -a --partial-dir=.oceans12-partial --info=progress2 "$DATA/engram/$f" "spark-worker:$DATA/engram/"
     done
     rm -f "$DATA/source"/model-000{01..55}-of-00055.safetensors "$DATA/source"/dspark/dspark.safetensors
   )
   ```

6. Closer weights: two small files per Spark, 30 GB to download, about 65 GiB free on the head for a while.

   ```sh
   (
     set -e
     docker compose --env-file oceans12.env run --rm prep \
       'python3 /opt/oceans12/closer-weights.py --packer /opt/oceans12/ds41j_pack --out "$DATA/pack/closer" --work "$DATA/closer-source"'
     for k in older layer39; do
       ssh spark-worker "mkdir -p '$DATA/pack/closer/$k'"
       rsync -a --info=progress2 "$DATA/pack/closer/$k/rank1.ds41j" "spark-worker:$DATA/pack/closer/$k/"
       rm "$DATA/pack/closer/$k/rank1.ds41j"
     done
     rm -f "$DATA/closer-source"/{older,layer39}/{experts.safetensors,done.txt,config.json,model.safetensors.index.json}
   )
   ```

   Then set `CLOSER_PATCH` in `oceans12.env` as the comment there shows. Skip this step to keep the plain 3.0-bit weights.

7. Copy the settings files to the worker; it needs no checkout of this repository. `./oceans12-docker start` below does
   this too, so later changes to `oceans12.env` reach the worker:

   ```sh
   ssh spark-worker mkdir -p oceans12-docker
   scp compose.yaml seccomp.json oceans12.env spark-worker:oceans12-docker/
   ```

## Start, stop, look

Start the head first, then the worker: the head waits for the worker, but the worker stops if it cannot reach the
head.

```sh
WORKER=spark-worker ./oceans12-docker start
curl -s http://127.0.0.1:8000/health
```

That copies the settings to the worker, checks that both have the same image, stops both halves, picks the prompt reading size from the memory available on both Sparks (the same rule as
`./oceans12 start`) and starts them in the right order. By hand it is:

```sh
READ_CHUNK=8192 docker compose --env-file oceans12.env --profile rank0 up -d
ssh spark-worker 'cd oceans12-docker && READ_CHUNK=8192 docker compose --env-file oceans12.env --profile rank1 up -d'
```

If the first start after copying the image says 4096, run `./oceans12-docker start` once more. In our test the head had less
memory available just then, and later starts picked 8192.

By hand, use the same `READ_CHUNK` on both Sparks. If it is not set anywhere it is 4096, which reads prompts slower.

After the head is recreated, recreate the worker too (`up -d --force-recreate` on both, head first).

Stop: `./oceans12-docker stop`. Logs: `docker logs oceans12-head` and, on the worker,
`docker logs oceans12-worker`. `tools/smoke.sh` works as with the user units.

## Update

After `git pull`, build the image again, copy it to the worker (step 2) and run `./oceans12-docker start`. Compare your
`oceans12.env` with `oceans12.env.example` for new settings. The weights are not downloaded or split again.

## Settings

All in `oceans12.env`:

| Option | Default | Meaning |
|---|---|---|
| `IMAGE` | `oceans12` | image name on both Sparks |
| `O12_REV` | `unknown` | commit of this checkout, stored on the image as `org.oceans12.revision` |
| `DATA` | required | where the weights, halves and memory tables live; the same path on both Sparks |
| `HOST_UID`, `HOST_GID` | `1000` | owner of the files the `prep` container writes |
| `HEAD_IP`, `WORKER_IP` | required | the two addresses on the cable |
| `HEAD_VERBS`, `WORKER_VERBS` | required | RDMA device of each Spark; two, comma-separated, for two rails |
| `PORT` | `8000` | API port on the head |
| `BIND` | `127.0.0.1` | `127.0.0.1`, `localhost` or `0.0.0.0` |
| `REMOTE_BIND` | empty | `--allow-remote-bind` when `BIND=0.0.0.0` |
| `API_KEY_FILE` | empty | file holding the key (the key alone, or `DS41_API_KEY=<key>`), mode 600, outside `DATA` |
| `MODEL_NAME` | `oceans-12` | model name the API reports |
| `MAX_SLOTS` | `24` | conversations at the same time |
| `KV_TOKENS` | `1048576` | context tokens held in memory, shared by all conversations |
| `READ_CHUNK` | empty | prompt tokens read at a time: 8192, 4096 or 2048. Empty = the largest that fits (8192 needs about 119,200 MB available on each Spark) |
| `MIN_FREE_MIB` | `1024` | below this much available memory (MB) on the head, new requests get a 503; running ones finish |
| `CLOSER_PATCH` | empty | the closer add-on files, see step 6 |
| `CKPT_MAX` | `64` | saved points kept for finished chats, about 5 MiB each on each Spark; must be the same on both. Lower = more free memory, but older chats are read again |
| `TRIM_OFF`, `TRIM_ON` | `0`, `0` | `TRIM_OFF=0.30` = speed mode for replies without thinking: faster, lossy. Leave `TRIM_ON` at `0`: more makes endless thinking likelier |
| `ANSWER_TURNS` | `1` | replies keep going while a long prompt is read; `0` = they wait until it is read |
| `JOIN_READS` | `2048` | short prompts that wait together are read in one go, up to this many tokens; `0` = one by one |
| `TOP_P`, `TOP_K` | `0.95`, `20` | sampling for requests that don't send their own |
| `VISION` | `0` | `1` = also read images (PNG, JPEG, WebP); takes some of the head's memory |
| `IMAGE_MEMORY_MIB` | `256` | head memory (MiB) for pictures being read, for all requests together: 256 = 13 full-size pictures, 512 = 26; most 1024 |

## Good to know

- The key never shows up in `docker inspect`: the head reads it from the file when it starts and refuses to start if
  the file is missing, unreadable or empty.
- The engine reads the memory tables through Linux io_uring, which Docker blocks by default; without it, the engine falls
  back to slower reads. `seccomp.json` is Docker's own default filter
  ([moby/profiles](https://github.com/moby/profiles), Apache-2.0) with only the three io_uring calls added. **This loosens the
  container's sandbox**: Docker leaves those calls out because io_uring has had kernel security bugs. Keep the Sparks'
  kernels up to date. To keep Docker's stricter default, remove the two `security_opt` lines from `compose.yaml`; the
  engine still runs, with slower reads. To check, look for `io_uring=1` in
  `docker logs oceans12-head`.
- The two Sparks talk to each other on port 29620, which the API key doesn't cover. Let a firewall allow only the two
  Sparks to reach each other there, and only your own machines to reach the API port.
- The health check asks `127.0.0.1`, so keep `BIND` at `127.0.0.1`, `localhost` or `0.0.0.0`.
- The model fills almost all of each Spark's memory: stop other containers first.
