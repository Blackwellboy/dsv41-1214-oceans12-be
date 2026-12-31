# Notices

DSV4.1-1214 Ocean's 12 B.E. (Blackwellboy Edition). Copyright 2026 Blackwellboy.

The files in `engine/` are a modified build of [janght-cuda](https://github.com/jjang-ai/janght-cuda)
(MIT License, Copyright (c) 2026 Eric / jjang-ai). Its API server is
janght-cuda's own `janght-serve`. Up to the eleventh update of Ocean's 12, the request server (`ds41-serve`) and engine interface (`ds41_fast.h`) came from [ds41-fast](https://github.com/knapcio/ds41-fast) by knapcio (MIT License,
Copyright (c) 2026 ds41-fast contributors). Both licence texts are in `licenses/`. An earlier version of this
notice named only Christopher Owen, one of the ds41-fast contributors; that is corrected here.
The changes are Blackwellboy's, except the image position fix, which is by Ilona Lumina (janght-cuda commit eb9dd45, same
licence), and the later fixes from both projects. Commits and checksums: `engine/BUILD-INFO.md`. The engine links to NVIDIA CUDA libraries installed on your Spark, which are under
NVIDIA's own terms.

Saving the prompt just before its last think mark, so the next message can start there, is an idea from ALDRISE's
[DSV41 engine](https://github.com/Aldrise/aldrise-dsv41-spark) (Apache License 2.0, Copyright 2026 Aldridge Research in
Intelligent Systems Engineering (ALDRISE)). No ALDRISE code is included.

The code that lets the model look at every part of a picture at once (the picture encoder's attention) is from ds41-fast, by knapcio, under the same
MIT licence.

`janght-serve` contains open-source Rust packages. The list and their licence texts are in `licenses/janght-serve-packages.txt`.

`docker/seccomp.json` is Docker's default filter from [moby/profiles](https://github.com/moby/profiles) (Apache License 2.0,
`licenses/moby-profiles.txt`), changed by adding three io_uring calls.

Model weights are not included. The installer downloads them from dealignai's page on Hugging Face
(`dealignai/DeepSeek-V4.1-Flash-1214-UNCENSORED-JANGHT3.0`, licence `dealignai-community-v0.3`, derived from
DeepSeek-V4.1-Flash-1214 by DeepSeek, MIT License), and the experts of one layer from DeepSeek's own page
(`deepseek-ai/DeepSeek-V4.1-Flash-1214`, MIT License). Those terms apply to your copy. They allow personal use and use
inside your own business, and don't allow giving other people access to the running model, paid or free.

The scripts and settings in this repository are Copyright 2026 Blackwellboy. You may use and change them to install
and run this release. Everything is provided as is, without warranty.
