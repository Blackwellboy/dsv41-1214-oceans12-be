![Ocean's 12: DeepSeek V4.1 1214 uncensored on two DGX Sparks](charts/banner.png)

# DSV4.1-1214 Ocean's 12 B.E. (Blackwellboy Edition)

Uncensored **DeepSeek-V4.1-Flash-1214** on **two DGX Sparks** joined by one cable. OpenAI- and Anthropic-style API,
1M-token context, one-line install.

Built in a few days by a team of three, on top of Eric's ([@dealignai](https://x.com/dealignai))
[janght-cuda](https://github.com/jjang-ai/janght-cuda) engine and his [dealignai](https://huggingface.co/dealignai) uncensored weights. By default
no experts are skipped, and one-user writing speed is about level with TensorFold on our own two Sparks.
An optional [speed mode](#speed-mode) writes 19 to 28% faster than that when thinking is off; with it on, one-user prose and code were ahead of
every published two-Spark number we knew of on 21 December 2026. More is coming: faster prompt reading is next, where two other engines are ahead of us today.

| | |
|---|---|
| Model | [`dealignai/DeepSeek-V4.1-Flash-1214-UNCENSORED-JANGHT3.0`](https://huggingface.co/dealignai/DeepSeek-V4.1-Flash-1214-UNCENSORED-JANGHT3.0) at commit `a2e59b0a`, downloaded by you from Hugging Face (384 GiB), plus two small add-on files per Spark that `install.sh` makes from another 30 GB: [closer weights](#closer-weights) |
| Engine | prebuilt files in `engine/` (aarch64, CUDA 13, two halves of one server); no weights inside. [Which source and commit they come from](engine/BUILD-INFO.md) |
| Hardware | 2x DGX Spark, one direct 200G QSFP cable between them |
| Context | 1,048,576 tokens, shared by up to 24 conversations at a time |
| API | `/v1/chat/completions`, `/v1/responses`, `/v1/messages` on the head Spark, port 8000 |

## Speed

Measured by us on one Spark pair, GPU clocks uncapped, thinking off unless noted. Temperature 1 uses top_k 20 and
top_p 0.95. Same prompts and settings for every column; averages of three runs (thinking on: two for Ocean's 12). The
default was measured on 22 December 2026. Speed mode and TensorFold (our own build of it from 31 October) were measured on
21 December. Your numbers will move with the cable, clocks and cooling.

| Writing, tokens per second | Temperature | Ocean's 12 (default) | Ocean's 12, speed mode | TensorFold |
|---|---|---:|---:|---:|
| Prose, 1 user | 1 | 58.7 | **69.9** | 59.4 |
| Code, 1 user | 1 | 112.9 | **143.8** | 112.9 |
| Thinking on, 1 user | 1 | 68.3 | same as default | 70.3 |
| Prose, 1 user | 0 | 62.1 | **73.7** | 60.0 |
| Code, 1 user | 0 | 116.8 | **149.6** | 116.5 |
| Prose, 8 users, total | 1 | 116.0 | **146.5** | 123.9 |
| Code, 8 users, total | 1 | 174.7 | **222.1** | 148.6 |

TensorFold runs an EXL3 pack of the same uncensored weights.

### Speed mode

Set `TRIM_OFF=0.30` in `profiles/oceans12-tp2.env`, then `./oceans12 start`. With thinking off, it leaves out the
lightest experts for each written word, up to 30% of their weight, and the others take over that weight. It never does this while
reading the prompt. It is lossy: see [Quality checks](#quality-checks).

**Leave `TRIM_ON=0`.** We used to recommend 0.15 for thinking. It made long thinking run on without end more often: in our tests 23 of 47
long replies hit the 16,384-token limit with it, and 9 of 48 without.

### Closer weights

The 3.0-bit weights spend the fewest bits on the last layers, and that is where most of the loss came from in our tests. So `install.sh` makes two
small add-on files per Spark. They replace the experts of six layers when the engine starts:

- layer 39, the last one, in the 4 bits DeepSeek released it in, from
  [DeepSeek's own page](https://huggingface.co/deepseek-ai/DeepSeek-V4.1-Flash-1214) (the uncensored model has the same experts there);
- layers 0, 4, 6, 15 and 19 from [an older version of the same 3.0-bit weights](https://huggingface.co/dealignai/DeepSeek-V4.1-Flash-1214-UNCENSORED-JANGHT3.0/tree/f2d9df666282ecb76d54f2d84adba54d916f4a5c),
  where they are smaller. That makes the room for layer 39.

| Next-word loss in SparkModelBench, lower is better | Short texts | 32K text |
|---|---:|---:|
| Plain 3.0-bit weights | 1.3177 | 0.5680 |
| With the add-on files | **1.3071** | **0.5624** |
| The board's reference for the original model | 1.2955 | |

`CLOSER=0` in the profile goes back to the plain weights; `CLOSER=0` for `install.sh` doesn't make the files at all.

### Prompt reading

| Reading a new prompt, temperature 0 | 12K tokens | 32K tokens | 131K tokens |
|---|---:|---:|---:|
| tokens per second | 3,017 | about 3,800 to 4,000 | 4,204 |

Prompt reading was timed with 8,192-token chunks, which `./oceans12 start` picks when both Sparks have about
119 GB available. Answers were the same at chunk sizes 2,048, 4,096 and 8,192.

### Next to other two-Spark engines

Grey bars are each author's own published number (their hardware, prompts and settings), read from their
repositories on 21 December 2026 and not checked by us.

![Prose, one user](charts/1-prose-1-user.png)
![Code, one user](charts/2-code-1-user.png)
![Code, many users](charts/3-code-many-users.png)
![Reading a 32K prompt](charts/5-prompt-reading-32k.png)

Where others are ahead, by their own numbers: jayleaton's TensorFold kit claims 5,368 to 5,601 tokens per second
reading a 32K prompt and fly9i's spark-engine 4,922, against our 3,800 to 4,000. janght-cuda's README gives 3,979, about level with us. jayleaton's kit also claims 233 to 240 for code
with 8 users (ours 174.7 by default and 222.1 in speed mode, counted with prompt reading included). For one user, Mia's
two-Spark kit v1.4.5 claims 71.6 prose and 120.5 code with its default expert pruning on, against our default 62.1 and 116.8.

## Quality checks

The speed mode results here are from before the eleventh update, which changed how speed mode works, and were not repeated.

Speed mode is off by default because it costs accuracy on exact edits. We compared it with the same engine and weights
without it:

| Check | Default | Speed mode |
|---|---:|---:|
| Thinking off (30%): grade-school maths | 60 of 60 | 60 of 60 |
| Thinking off (30%): knowledge questions, right answers | 77 | 77 |
| Thinking on (15%): long reasoning questions | 37 of 42 | 38 of 42 |
| Same prompt and seed repeated, alone and with 8 and 16 users | | 20 of 20 the same |

**Exact edits in long chats** ([RealMark](https://github.com/kindlingai/realmark) v15: spelling words backwards, flipping
upper and lower case and similar, inside 76K to 106K-token chats, one user, thinking off, 16 tasks a run):

| Match | Default | Speed mode |
|---|---:|---:|
| top_p 0.95, top_k 20 (the default) | 89.1% | 85.3% |
| Temperature 0 | 92.0 to 95.1% (three runs) | 89.9% |

One run each unless noted, and runs differ by about 3 points. For exact copying or editing, send `temperature: 0`.

In speed mode, maths answers were about 8% longer with thinking off, and with thinking on, thinking was 18% shorter in total
and 1% longer per question.

## What you need

- 2x DGX Spark on DGX OS with CUDA 13 and the same driver, called **spark-head** and **spark-worker** below.
- One QSFP cable between them. Both of the cable's network devices should have an address on each end (two
  networks, for example 10.0.1.x and 10.0.2.x), MTU 9000.
- SSH without a password from the head to the worker.
- Free disk: about **610 GiB on the head** while installing (about 300 GiB afterwards) and **310 GiB on the worker**.
- `rsync`, `python3`, and the Hugging Face command line tool (`pip install -U 'huggingface_hub[cli]'`).

## Install

On the **head**:

```sh
git clone https://github.com/Blackwellboy/dsv41-1214-oceans12-be.git ~/oceans12 && WORKER=spark-worker bash ~/oceans12/install.sh
```

It checks both Sparks and the cable, installs the engine, downloads the weights and checks them against their
published checksums, makes one half for each Spark (about 35 minutes per half), copies the memory tables to the
worker, starts the server and runs a short test. If interrupted, resume inside the checkout with
`WORKER=spark-worker bash install.sh`. Finished halves are reused. A retry checks the downloaded files before splitting again.
The installer also checks the memory tables and reads back existing halves made by this version. That can take several minutes.
For halves made by older installers it only knows the expected size.

To run the two halves in Docker instead of as user units, see [docker/README.md](docker/README.md).

| Option | Default | Meaning |
|---|---|---|
| `WORKER` | none, required | SSH name of the second Spark |
| `DATA` | `~/oceans12-data` | same path on both Sparks. Updates reuse the saved path unless you set another. Spaces are fine. Avoid single quotes, colons and commas. |
| `KEEP_SOURCE` | `0` | `1` keeps the downloaded weights after the halves are made |
| `NO_START` | `0` | `1` stops before starting the server |
| `CLOSER` | `1` | `0` leaves out the two [add-on files](#closer-weights) per Spark (30 GB to download, about 65 GiB free on the head for a while) |
| `FRESH_WEIGHTS` | `0` | `1` replaces halves made from an older version of the weights (downloads them again) |

## Start, stop, look

```sh
cd ~/oceans12
./oceans12 start      # about 30 seconds
./oceans12 status
./oceans12 logs
./oceans12 stop
```

To keep it running after you log out, run `sudo loginctl enable-linger $USER` once on both Sparks.

Settings are in `profiles/oceans12-tp2.env`: port, API key, model name, number of conversations, reading chunk, the
low-memory limit, the two speed-mode trims and the default sampling. The server listens on the head only. To open it to your network, set `BIND=0.0.0.0` **and** an
`API_KEY`.

## Use it

```sh
curl -s http://127.0.0.1:8000/v1/chat/completions -H 'Content-Type: application/json' -d '{
  "model": "oceans-12",
  "messages": [{"role": "user", "content": "Write a haiku about two small computers."}],
  "max_tokens": 400
}'
```

Thinking is on by default. Turn it off per request with
`"thinking": {"type": "disabled"}, "chat_template_kwargs": {"thinking": false}`.

Requests that don't send `top_p` or `top_k` get 0.95 and 20. Temperature is 1 unless you send it.

`tools/smoke.sh` repeats the short test.

**Need more free memory?** Lower `CKPT_MAX` in `profiles/oceans12-tp2.env` and restart: 64 keeps about 320 MiB of saved chats on each
Spark instead of 800. Going back to an older chat may then need a longer read. Don't set it to 0, which removes the limit.

**Images** are off by default. Set `VISION=1` in `profiles/oceans12-tp2.env` and restart. Send PNG, JPEG or WebP inside the
request as a `data:image/...;base64,` URL (web links are not fetched). One request can hold up to 32 images and 16,384 image
tokens in all, counting the earlier messages; a large image uses about 1,000. Pictures being read share 256 MiB of the head's memory,
which holds 13 large ones. For more, add the line `IMAGE_MEMORY_MIB=512` to the profile (1024 at most); a request that can never fit gets a 400 that says why. With images on,
the head had about 0.4 GB less free memory in our test. If many requests send several images at the same moment, some can get a 503: send
those again.

## Updates

**31 December 2026, twelfth update: weights closer to the original, faster reading, and a newer engine and server. Please update both Sparks together.**

- [Closer weights](#closer-weights): SparkModelBench's loss on short texts goes from 1.3177 to 1.3071, inside the board's drift limit of 1.3105.
- The engine moves to janght-cuda of 26 December 2026 with our changes on top. The API server is now Eric's `janght-serve` instead of `ds41-serve`.
- Speed at the default settings, next to the eleventh update on the same two Sparks and the same day, average of two starts, GPU limited to 2,000 MHz (the tables further up were measured without that limit, so don't compare them):

  | Tokens per second, temperature 0 | Eleventh update | This update | |
  |---|---:|---:|---:|
  | Code, 1 user | 72.3 | 73.1 | +1% |
  | Prose, 1 user | 58.2 | 60.1 | +3% |
  | Structured text, 1 user | 124.3 | 129.1 | +4% |
  | 4 users, total | 109.9 | 119.9 | +9% |
  | 8 users, total | 139.1 | 155.9 | +12% |
  | Reading a new prompt, 8K tokens | 2,713 | 3,896 | +44% |
  | Reading a new prompt, 32K tokens | 3,561 | 4,766 | +34% |

- With several users, experts that several replies need at once take a faster path that rounds a little differently, so a reply can come out
  differently depending on who else is writing. `MOE_SPLIT=0` in the profile turns that off. One user alone is not affected.
- **Tool calls:** if the model starts a call and never closes it, nothing after it in that reply runs, and a whole reply shows the rest as text. A
  call with a key that has no value, or the same key twice, counts as broken too.
- **Known limit:** if a tool call is cut off by the token limit and the text it was writing contains the model's own closing call tags, the
  call can arrive shortened. The reply then ends with the token limit reason, so check that before running the call. If you
  send a cut-off call back in the next question, the model sees it as finished, as in earlier versions: leave it out.
- **Asking for more than one answer (`n` above 1) now returns an error.** Before, you got one answer and no hint. Send one request per answer.
- `thinking_budget` works: thinking stops after that many tokens, and 0 turns thinking off.
- A reply that reaches the token limit says so, also after a finished tool call. Streams use HTTP/1.1 chunks. Blank space outside strings in JSON answers is limited.
- `./oceans12 start` checks both installations, GPU use and ports before stopping the current server. A later startup failure can still interrupt service.
- The engine keeps at most 32 recorded steps in memory (`GRAPH_SETS`), so many chats no longer use up more and more of it.
- Pictures: all 66 of our picture questions right, and 13 large pictures are read in 9.4 seconds instead of 10.3. The limits stay at 32 images and 16,384 image tokens. A broken JPEG that used to get a 400 is now read as a plain grey picture.
- **More free memory with pictures on.** Memory used by large picture requests is now given back instead of adding up, and the cache for the
  word tables is 256 MiB instead of 1,024. We filled the chat memory with 24 chats and then sent up to 13 large pictures at a time: the least
  free memory in two starts was 2,924 MiB on the first Spark and 3,888 MiB on the second. The eleventh update got down to 1,787 and 2,901
  in one start. Every picture that was let in was read right, and the texts were the same before and after. While the chats fill the memory, or when
  two requests with 13 large pictures arrive together, some get a 503: send those again.
- The speed table was measured before those two memory settings. They cost 0.6 to 1.1% of reading speed at 8K and 32K tokens and 2.4% in one
  15K test. Writing for one user is the same; several users were not measured again.
- Not tested: a full install from scratch, Docker, hours of load.
- To update: `git pull --ff-only && ./oceans12 stop && WORKER=spark-worker bash install.sh`. Making the add-on files needs the memory that a running server holds. This downloads 30 GB, not the whole weights. If you still
  have the weights of the first seven updates, add `FRESH_WEIGHTS=1` to get the newer ones and the add-on files.
- To return to the previous release, save any profile edits and note the data path first. Run `./oceans12 stop && git switch --detach 69e0e958`
  and repeat the install with the same `WORKER` and explicit `DATA`. The previous installer needs that path again. Use `git switch -` to return to your branch.

**29 December 2026, eleventh update: fewer replies that never end. Please update if you use speed mode or thinking.**

- **Speed mode without thinking** made some replies run on until the token limit: 4 of 48 long coding and writing jobs in our test. It is now
  0 of 48. The experts that speed mode leaves out used to take their weight with them; now the others take it over. An earlier
  test on a newer private build went from 10 of 46 to 2 of 48. Several users write 1 to 3% slower than before (4 users 137 instead of 141, 8 users 186 instead of 188 tokens per second).
- **Speed mode while thinking** (`TRIM_ON`) is no longer recommended, because long thinking ran on without end more often. If you set
  `TRIM_ON=0.15`, set it back to `0`. Thinking is then about 9% slower.
- **Thinking that repeats itself** is now ended when the repeated passage is up to 4,096 tokens long, instead of 1,024, and the answer
  follows. In 24 long jobs with nothing left out, 2 hit the limit instead of 6. On the 8 most difficult of them, these exact files still had 3.
- Not solved: a loop inside the answer itself is not stopped, and a long reply can still run on. Set `max_tokens` in your requests.
- The thinking figures come from a newer private build with the same fixes. The figures without thinking come from these exact files on our two Sparks.
- With nothing left out (the default), all 20 test texts and 15 longer replies were the same as before. Only the engine file changed.
- `profiles/sparkmodelbench.env` keeps the old way of leaving experts out, so our SparkModelBench settings stay what they were.
- To update: `./oceans12 stop && git pull && WORKER=spark-worker bash install.sh`. The weights are not downloaded again.

**29 December 2026, installer fix: only matters for a new install, or with `FRESH_WEIGHTS=1`.**

- The installer and the Docker guide expected both halves of the newer weights to be 4,096 bytes larger than they are, so a new install
  stopped with "wrong size" although the halves were good. Found by [jsamuel](https://github.com/jsamuel).
- If that happened to you: `git pull` and run `install.sh` again. It continues with the halves you already have.

**29 December 2026, tenth update: more pictures per request, and faster picture reading. Recommended if you use `VISION=1`.**

- One request can now hold 32 images and 16,384 image tokens. Before, it was 16 and 4,096, so a chat stopped at the fifth large picture.
- Large pictures are read about 10 times faster: a request with 13 of them took 9.2 seconds instead of 96, one
  with 4 took 3.3 instead of 30. The faster code is from [ds41-fast](https://github.com/knapcio/ds41-fast) by knapcio.
- New setting `IMAGE_MEMORY_MIB`, for more than 13 large pictures in one request (see Images above). A request that can never fit gets a 400 that says why,
  instead of a 503.
- The engine and the API server changed. Both Sparks need the same files, and the installer copies them.
- Checked with these exact files on our two Sparks: all words right in 4, 5, 13 and 16 large pictures and in 32
  small ones, 66 of 66 picture questions (PNG, JPEG and WebP; 62 answers the same as before, the other four differ slightly and are still
  right), a follow-up question, two large requests at once, and the same text before and after.
- While one user's pictures are read, other users' replies wait: up to 3.2 seconds with 4 large pictures, up to 8.1 with 16.
- That test ran with speed mode on and `IMAGE_MEMORY_MIB=512`, with short breaks between large requests. The least free memory was 2,903
  MiB on the first Spark and 4,203 MiB on the second, and the first Spark's board reached 96 °C. Not tested: many large picture requests
  in a row, a full install from scratch, and Docker.
- To update: `./oceans12 stop && git pull && WORKER=spark-worker bash install.sh`. The weights are not downloaded again.

**27 December 2026, ninth update: picture crash fix. Please update if you use `VISION=1`.**

- One specially made JPEG could stop the whole server when pictures were on. It now gets a 400 and the server keeps running. Found by
  Christopher Owen, fixed in ds41-fast by knapcio.
- From the same fix: a PNG that points at a colour outside its palette is read as black there instead of returning leftover memory, a PNG
  made of thousands of tiny blocks no longer takes seconds to open, and a picture in a `latest_reminder` message gets a clear 400.
- Only the API server changed. The engine and its speed settings are the same files as in the eighth update.
- Checked with these exact files on our two Sparks: the bad JPEG three times, 66 of 66 picture questions right (PNG, JPEG and WebP),
  and the same text before and after. Speed was not measured again.
- To update: `./oceans12 stop && git pull && WORKER=spark-worker bash install.sh`. The weights are not downloaded again.

**27 December 2026, eighth update: newer weights, and several users at once. Recommended.**

- Eric's newer calibration of the same 3.0-bit weights. In [SparkModelBench](https://github.com/Enntity/sparkmodelbench) its accuracy score on
  short text went from 1.3335 to 1.3173 (lower is better), and writing was about 3% slower.
- When one user sends a long prompt, replies to the others keep going. They used to stop until it was read.
- Up to eight short prompts that arrive together are read in one go. The texts were the same as one by one in our tests.
- When running chats filled the whole chat memory, the engine stopped. Now a prompt that does not fit gets a 503, and if replies outgrow the
  memory, the newest one ends early.
- SparkModelBench on our two Sparks, with speed mode on: 78.05 in the one scored run of that update's files. To repeat it: `PROFILE=profiles/sparkmodelbench.env ./oceans12 start`.
- Checked with that update's files on our two Sparks: 8 of 8 texts the same together and alone, first and second message; more long chats than
  the memory holds; a tool call and cancelled requests; a start with the normal profile. Not tested: a full install from scratch with
  the newer weights, hours of load, pictures, and Docker.
- Full chat memory, one run at the default settings: 24 chats of about 42,800 tokens each were accepted together. The least free memory was
  2,657 MiB on the first Spark and 3,133 MiB on the second. A 25th chat gets a 503. When the replies outgrew the memory, one ended early
  and the other 23 carried on. Long prompts are read one after another, so the last of the 24 waited 227 s for its first word. The boards
  reached 95-96 °C while reading without a break, so give them good airflow.
- To update: `./oceans12 stop && git pull && WORKER=spark-worker FRESH_WEIGHTS=1 bash install.sh`. This downloads the newer weights. Without
  `FRESH_WEIGHTS=1` you keep the old ones, which still work.

**22 December 2026, seventh update: images. Please update if you use `--vision`.**

- A picture could be ignored. If you cancelled a message with a picture while it was being read, a later message starting the same way
  could be answered without the picture (3 of 3 wrong in our test at the worst length). Now 12 of 12 are right and match a fresh read.
- WebP pictures work, next to PNG and JPEG.
- `VISION=1` in the profile turns images on, so you no longer add `--vision` by hand. They stay off by default.
- `CKPT_MAX` in the profile sets how much memory saved chats may keep. The default is the same as before.
- Tested on our two Sparks with 6 pictures and 22 questions about shapes, layout and text: 22 of 22 right as PNG, as JPEG and as WebP.
  The version before Ilona Lumina's position fix (fourth update) got 7 of 22.
- First replies without pictures are the same as before (6 of 6). Not tested: writing speed, pictures with thinking on, `VISION=1` in
  Docker, and `CKPT_MAX` below its default.
- To update: `./oceans12 stop && git pull && WORKER=spark-worker bash install.sh`. The weights are not downloaded again. If you added
  `--vision` to `./oceans12` yourself, undo that before `git pull` (`git checkout oceans12`) and set `VISION=1` instead.

**22 December 2026, sixth update: old thinking is dropped, as DeepSeek does it. Recommended if you use thinking.**

- With thinking on and no tools, the server kept the thinking of every earlier message in the prompt. DeepSeek's own format drops
  it before your latest question, and now this does too (22 of 22 test chats match DeepSeek's encoder; text only). Long
  chats get shorter prompts. Chats with tools keep their thinking, as in DeepSeek's format. `"drop_thinking": false` in a request
  keeps the old behaviour.
- That alone would make your next message wait while the long question before it is read again (7 to 14 s after 26K to 58K tokens in
  our test). So the server also saves the prompt just before the last think mark, and the next message starts from there:
  0.40 s to its first word in a chat that began with 34,894 tokens. Saving at that point is an idea from Robert's (ALDRISE)
  [DSV41 engine](https://github.com/Aldrise/aldrise-dsv41-spark). Our code is our own. Thank you, Robert.
- First replies are the same as before in our tests, and writing speed is level. In 2 of 36 follow-ups, a reply from a saved chat was
  worded differently from a fresh read of the same chat; the version before did the same.
- Checked with these exact files on our two Sparks: 10 first replies, 18 replies in longer chats, 6 cancelled prompts, 3 cancelled and
  resent at once, and 4 requests together. Not tested here: pictures, 8 users and hours of load.
- To update: `./oceans12 stop && git pull && WORKER=spark-worker bash install.sh`. The weights are not downloaded again.

**22 December 2026, fifth update: fixes from janght-cuda and ds41-fast. Please update both Sparks together.**

- A cancelled or new request could overtake a step still on its way to the second Spark, and both Sparks then hung.
- A retry sent together with the cancel of the request it replaces now waits for that request to finish, so it can reuse what
  was already read.
- When memory for saved chats was full, a new message could lose the saved chat it was about to reuse.
- Asking for prompt logprobs on a short prompt no longer reads it in a different way, and some saved chats that were dropped
  too early are now kept.
- JPEGs that end in an extra padding byte, as jpeg-js writes about 1 in 8 of them, are no longer refused (with `--vision`).
- A shared memory for chats above 1M tokens is now counted before the reading chunk is chosen.
- We checked on our two Sparks that it starts, that 6 short replies are the same as before, and that 4 requests at once and
  requests cancelled while writing work. We haven't tested speed, long runs, or pictures with the real model.
- The two Sparks now talk to each other slightly differently, so both need the same version. `install.sh` updates both, and
  `./oceans12 start` refuses to start if their engine files differ.
- To update: `./oceans12 stop && git pull && WORKER=spark-worker bash install.sh`. The weights are not downloaded again.

**22 December 2026, fourth update: image position fix. Only matters if you start the server with `--vision`.**

- The engine gave the model wrong positions for the parts of a picture, which could mix up layouts (what is left of, above or
  below what). Every earlier version of Ocean's 12 has this. The fix is by [Ilona Lumina](https://github.com/ilonalumina), taken as it is from
  janght-cuda ([eb9dd45](https://github.com/jjang-ai/janght-cuda/commit/eb9dd4586e7cc8006004ca13b30827f7d221803e)). Thank you, Ilona.
- We have built it but not yet tested it with the real model. Text-only use runs the same code as before.
- To update: `./oceans12 stop && git pull && WORKER=spark-worker bash install.sh`. The weights are not downloaded again.

**22 December 2026, third update: prompt-reading metrics. Optional.**

- `/metrics` now shows prompt tokens and reading time: `ds41_prompt_tokens_total{kind="computed"}` (tokens actually read),
  `ds41_prompt_tokens_total{kind="cached"}` (tokens reused from an earlier message) and `ds41_prefill_seconds_total`.
  They are counted when a request writes its first token. Writing speed and replies are unchanged.
- Computed tokens divided by seconds is a rough reading speed. It reads low when many short prompts arrive together. A prompt
  cancelled while being read adds seconds but no tokens.
- To update: `./oceans12 stop && git pull && WORKER=spark-worker bash install.sh`. The weights are not downloaded again.

**22 December 2026, second update: memory fix. Please update from any earlier version.**

- Finished chats kept too much memory. In a busy test (60 chats, 8 at a time) free memory on the head fell from 4.8 GB to 1.5 GB
  in 5.5 minutes, and we stopped the test there. Saved chats are now limited to 800 MB on each Spark. The same test finished,
  with at least 3.0 GB free. Heavier use leaves less: 24 requests at once and our speed rounds took it to about 2.2 GB.
- Free memory levels off under non-stop load. In a 2-hour run (5 agents with tool calls plus one chat of up to 900K tokens, 1,236
  replies, no errors) it settled at about 2.3 GB on the head, with short dips to 2.1 GB, and 2.8 GB on the worker. For more room,
  lower `MAX_SLOTS`.
- Low-memory limit: when the head has less than `MIN_FREE_MIB` available (1,024 MB by default), new requests get a 503 (529 on
  `/v1/messages`) and running ones finish. The setting was there before, but nothing used it.
- A prompt cancelled while being read is no longer reused by a shorter one that begins the same way. Before this update, that could
  change the reply slightly (4 of 12 in our test). Now 12 of 12 match a fresh read.
- `/metrics` now shows `ds41_saved_chat_bytes` and `ds41_mem_available_mib`.
- Can't update yet? Set `MAX_SLOTS=12` in `profiles/oceans12-tp2.env` and restart. The same test then kept about 2.5 GB free.
- To update: `./oceans12 stop && git pull && WORKER=spark-worker bash install.sh`. The weights are not downloaded again.

**22 December 2026, first update**

- Follow-up messages now closely match a fresh read of the whole chat: 12 of 12 were identical in our test (1 of 6 before). In a
  later test with thinking on, 17 of 18 were; the other used slightly different wording with the same meaning.
  The first word of a follow-up takes about 0.45 s instead of 0.14 s.
- Speed mode (the two trims) is now off by default. This is more accurate on exact edits and writes slower: see
  [Speed](#speed) for both sets of numbers. To keep the first release's speed, turn [speed mode](#speed-mode) on.
- New default sampling: `top_p` 0.95 and `top_k` 20 when a request doesn't send its own. Before, there was no limit, which
  cost accuracy on exact edits.

## Security

- The server speaks plain HTTP. Keep it on a private network you trust and never forward its port to the internet.
- The two Sparks also talk to each other on other ports, which the API key doesn't cover. Let a firewall allow only
  the two Sparks to reach each other there, and only your own machines to reach port 8000.

## Good to know

- The weights' licence (`dealignai-community-v0.3`) covers personal use and use inside your own business. It
  **doesn't let you host this model for other people**, paid or free: no public demos, bots or APIs. Read it on the
  model page before you download.
- The model is uncensored. You are responsible for what you do with it.
- The model fills almost all of each Spark's memory (a few GB stay free). Close desktop sessions and other containers.
- Keep the Sparks cool, under about 88 °C.

## Credits

- **Engine:** Ocean's 12 is a tuned build of [janght-cuda](https://github.com/jjang-ai/janght-cuda) by Eric
  ([jjang-ai](https://github.com/jjang-ai) on GitHub, [@dealignai](https://x.com/dealignai) on X), MIT License. Thank you, Eric: the speed starts with your engine.
- **Image position fix and the Docker setup:** [Ilona Lumina](https://github.com/ilonalumina). Thank you, Ilona.
- **Saving the prompt before the think mark:** the idea is from Robert's (ALDRISE) [DSV41 engine](https://github.com/Aldrise/aldrise-dsv41-spark). Thank you, Robert.
- **Server:** since the twelfth update the API server is `janght-serve`, by Eric, part of janght-cuda. Up to the eleventh, the request server
  (`ds41-serve`) and the engine interface (`ds41_fast.h`) came from [ds41-fast](https://github.com/knapcio/ds41-fast) by [knapcio](https://github.com/knapcio), MIT License,
  Copyright (c) 2026 ds41-fast contributors. Thank you, knapcio. The JPEG fix there is by
  [xiongyidxx](https://github.com/xiongyidxx). The faster picture reading is knapcio's too.
- **Weights:** Eric again, as [dealignai](https://huggingface.co/dealignai) on Hugging Face, for the
  uncensored DeepSeek-V4.1-Flash-1214 and both versions of its JANGHT 3.0 pack.
- **Model:** [DeepSeek](https://huggingface.co/deepseek-ai) for DeepSeek-V4.1-Flash-1214 (MIT).
- **Ocean's 12 B.E.:** Blackwellboy and team.

None of the above endorse this release. Licence texts and notices: [NOTICE.md](NOTICE.md) and `licenses/`.
