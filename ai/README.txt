LOCAL AI (Qwen4-35B-A3B) FOR DRE'S LAUNCHER
===========================================
Runs entirely on this PC. Nothing you type leaves it; the chat page is only reachable from this computer
(http://127.0.0.1:8090/).

START / STOP
  Start-AI.ps1           loads the model (first time ~7 min, later ~1-2 min) and opens the chat page
  Start-AI.ps1 -Stop     stops it and frees the memory
  Don't run it while playing: the game needs the graphics card's memory. Start-AI.ps1 refuses while
  vodka.exe is running. Stop the AI before you play.

WHAT'S HERE
  Download-AI.ps1   downloads everything again if something is missing; resumes, checks SHA-256, scans
                    with Defender, unpacks llama.cpp. Safe to re-run.
  llama\            llama.cpp b13550 for NVIDIA (CUDA 12.4), from github.com/ggml-org/llama.cpp
  models\           Qwen4-35B-A3B, 3-bit "UD-IQ3_XXS" (27 GB, 2 files) + mmproj-F16.gguf (lets it read
                    screenshots), from huggingface.co/unsloth/Qwen4-35B-A3B-GGUF. Apache-2.0 licence.
  downloads\        the original llama.cpp zips (can be deleted)
  server.log        the last run's log; download.log the download log

TESTED 2026-12-20
  RTX 3070 8 GB + 32 GB RAM: ~26 words-pieces (tokens) per second when answering. Uses about 2.6 GB of
  graphics memory and ~11 GB of RAM (more as the model's parts are read from disk).
  The model's shared parts and the conversation run on the graphics card; its "experts" (most of the
  35B) run on the CPU from RAM (--cpu-moe). Only ~3B parameters work on each word, so it stays quick.
