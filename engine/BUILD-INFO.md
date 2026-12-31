# Where the files in `engine/` come from

`oceans12-engine.tar.gz` holds four prebuilt files. They were compiled for the DGX Spark from the commit below, in a container with every tool pinned, and then
tested on two Sparks.

| | Current release, 31 December 2026 (`3b5da7c`) |
|---|---|
| Source | Blackwellboy's private fork `oceans12-janght`, commit `616140a8f4307f98bd03e65a98f1d771e8c9deb6` for all four files |
| Based on | [jjang-ai/janght-cuda](https://github.com/jjang-ai/janght-cuda) at [`329b38fcd36aac0e5d381516727ce95fb1c8047d`](https://github.com/jjang-ai/janght-cuda/commit/329b38fcd36aac0e5d381516727ce95fb1c8047d) (26 December 2026), plus our changes: short prompts read together, step times and kernels chosen for these weights, the add-on files, and a limit on the recorded steps kept in memory, leaner reading, shared experts on the matrix units, the picture work of the public tenth update, and the server fixes of the page's twelfth update |
| Built for | DGX Spark only: Linux aarch64, GPU code for `sm_121a` |
| Compilers | CUDA 13.0 (nvcc 13.0.88), GCC 13.3.0, rustc 1.100.1 (API server) |
| Weights it was tested with | `dealignai/DeepSeek-V4.1-Flash-1214-UNCENSORED-JANGHT3.0` at `a2e59b0a68518a3d5a93cdfd816b9b453fe31b4f` with the add-on files of `tools/closer-weights.json` (not in the archive) |

**You can't rebuild these files yourself today**, because our fork is private. The commit hash says exactly which source we used; the
checksums let you check that you have the same files we built and tested.

## The four files

| File | What it is | SHA-256 |
|---|---|---|
| `libds41j.so` | the engine and its GPU code | `7797f90d990057c09f8cbaee08998bb0dfd8e65acccf298b2a78b440ce96b2bc` |
| `janght-serve` | the API server on the head Spark | `727600d0b7cd3db53871c681cbbd2cdbea9e81d8dc0a0f9e60bb6e0671bbcce7` |
| `ds41j_worker` | the program on the second Spark | `ab905c57de0c2ef9a0c0450bd033a9ac795df865580cb4ff48fd52e97dde3253` |
| `ds41j_pack` | splits the weights into two halves, and makes the add-on files | `311edb09dc7e29907ed24671171da745925a868907321a1c70f8ac74eb4b277f` |

They load these libraries from your Spark: CUDA 13 (`libcudart.so.13`, `libcublasLt.so.13`), `libibverbs.so.1` and the usual C and C++ ones.

To check your copy, from the top folder of this repository:

```sh
(cd engine && sha256sum -c engine.sha256)
mkdir -p /tmp/oceans12-check && tar -xzf engine/oceans12-engine.tar.gz -C /tmp/oceans12-check
sha256sum /tmp/oceans12-check/*
```

The dates inside the archive are set by hand so that packing it again gives the same bytes. They are not build times.

## Fixes the first eleven updates took from other projects

| From | Commits |
|---|---|
| [janght-cuda](https://github.com/jjang-ai/janght-cuda) | `eb9dd45` (picture positions, by Ilona Lumina), `fe136fd`, `e1028f3`, `6f79089`, `3d86b7d`, `ce42ffe`, `37a5b53`, `8a0df44`, `67717bf` |
| [ds41-fast](https://github.com/knapcio/ds41-fast) | `fe034e5` (by knapcio), `ef45373` (by xiongyidxx), `d103d5d` (by knapcio, faults found by Christopher Owen; only its picture and server fixes), `a63f6f9` (by knapcio, the faster picture attention, taken from `2fc97f7`) |

The request server and `ds41_fast.h` came from ds41-fast originally, through janght-cuda.

## Every release

The current one is based on janght-cuda `329b38f`, all others on `d31e06c`. The source commits are in our private fork.

| Date (UTC) | Commit here | Source of the engine | Source of the server | SHA-256 of the archive |
|---|---|---|---|---|
| 31 Dec 2026 | `3b5da7c` | `616140a8` | `616140a8` | `4df75dfd6d7d215d585b6af3a32a6098da5b5ca139b1495b74d4e7af75349f4e` |
| 29 Dec 2026 | `11b391d` | `fdb72b72` | `fdb72b72` | `2533989123742411fbdaf36017ff623e6c2f7296c92051ed373aac831ad4be40` |
| 29 Dec 2026 | `a480b1a` | `31621113` | `31621113` | `0fc5a1c2d5a230f964d17a66e495dc2fab29cee70445206a3569199f7158d69a` |
| 27 Dec 2026 | `0911f5f` | `685db33f` | `23cdf62a` | `32e21e659b3098ac9cac21dbbc1c14a7fc50786f12d6d6426b4e08205f26895a` |
| 27 Dec 2026 | `95eda2d` | `685db33f` | `685db33f` | `8b2a3ee408d0bf4c284c209391a0871e723c53207325dada6a1bf03a8e928691` |
| 22 Dec 2026 | `5848264` | `f53e7a87` | `f53e7a87` | `e8e817b2bc246d2a0620e179ac1ba067daeb6da1562105d78d4b38ae3ad35227` |
| 22 Dec 2026 | `6ba44a1` | `b5d8bb57` | `b5d8bb57` | `cb232fd03ede983345f84feb3509fc9157d9d0f75d8a65483ca226deb36ff2e2` |
| 22 Dec 2026 | `eff6d5f` | `4864bb46` | `4864bb46` | `e5696dd90bf29b781a1693a3604f100c6c5bad70c5cfa6505ddd806144163fbf` |
| 22 Dec 2026 | `4cc18eb` | `323a96ad` | `bf267516` | `fef3481f2c5891cf288620ae032a1ea0f5810e5de54992c0fc407e45600bf71b` |
| 22 Dec 2026 | `40ede5c` | `770689ec` | `bf267516` | `407185191662c1148a9de28b471e3d6187f52d6d3c0dbede7b4b12b0ad5d8081` |
| 22 Dec 2026 | `c56286f` | `770689ec` | `770689ec` | `43e03679b4daee6080de9792041cce369df5b52757672648c52d6ab3432715f0` |
| 22 Dec 2026 | `3d13671` | `97021a2f` | `b2e42bc3` | `4b31e8ab339a5db45d0fb857f9b708df8d12f3d6ac94325942640a4248a07e55` |
| 21 Dec 2026 | `99e6125` | `6b0f6f0d` | `6b0f6f0d` | `992bbb043b6bf33b05c80660361e730894e290fcdbcc831f8d865cbdab67650c` |

"Engine" is `libds41j.so`. `ds41j_worker` and `ds41j_pack` were built with it, or carried over from the release before when a new build gave
the same bytes. Every release used nvcc 13.0.88 and GCC 13.3.0. The servers up to 22 December were built with rustc 1.75.0, `95eda2d`'s with 1.99.1, those since `0911f5f` with 1.100.1. Up to `0911f5f` the files were compiled on a Spark. The server in the
first release was compiled a day earlier, from the same server source.
