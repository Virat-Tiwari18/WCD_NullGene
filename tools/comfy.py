"""Make art and sound with a local ComfyUI, one job at a time, without crashing a 6 GB laptop.

usage (with ComfyUI's own Python):
    python tools/comfy.py image [name ...]     Qwen-Image 2.1 Turbo
    python tools/comfy.py audio [name ...]     Stable Audio 3 Small (sfx) and ACE-Step 1.5 (music)
No names = every job in tools/comfy_jobs.json that has no file yet. Results land in .local/comfy/raw and .local/comfy/audio.

Safety:
  * Shares F:/Game Dev/gpu.lock with every other project on this laptop: one GPU job at a time. The lock is held per job.
  * Starts a job only if the GPU and RAM have room and no windowed Godot game is running.
  * Runs ComfyUI with pinned memory and async offload off. With both on, this laptop blue-screened twice (dxgmms2.sys).
  * Rests between jobs, and stops ComfyUI at once if RAM runs out or the GPU overheats.
"""
import json, os, pathlib, re, shutil, subprocess, sys, threading, time, urllib.request
import psutil

ROOT = pathlib.Path(__file__).resolve().parent.parent
C = ROOT / ".local/comfy"
LOCK = ROOT.parent / "gpu.lock"
COMFY = pathlib.Path(os.environ.get("COMFY_DIR", "F:/AI Models/ComfyUI/ComfyUI"))
MODELS = pathlib.Path(os.environ["APPDATA"]) / "Comfy Desktop/instance-model-paths/inst-1797206764081.yaml"
PORT = 8199  # not the default, so this never talks to a ComfyUI the user started
URL = f"http://127.0.0.1:{PORT}"
GENTLE = ["--disable-pinned-memory", "--disable-async-offload", "--vram-headroom", "0.8"]

MIN_FREE_VRAM = 4600   # MiB, before starting
MIN_FREE_RAM = 4.0     # GB, before starting
STOP_RAM = 0.7         # GB, kill ComfyUI below this
STOP_TEMP = 86         # C, kill ComfyUI at or above this
REST_TEMP = 68         # C, wait for this between jobs
REST = 20              # seconds, at least, between jobs

SIGMAS = "1, 0.978453, 0.95418, 0.926626, 0.89508, 0.845148, 0.704534, 0.414568, 0"
NEG = "text, letters, numbers, watermark, logo, user interface, frame, border, blurry, low resolution, jpeg artifacts"


def gpu():
    """(free MiB, temperature C)"""
    out = subprocess.run(["nvidia-smi", "--query-gpu=memory.free,temperature.gpu", "--format=csv,noheader,nounits"],
                         capture_output=True, text=True).stdout.strip()
    free, temp = out.split(",")
    return int(free), int(temp)


def free_ram():
    return psutil.virtual_memory().available / 2**30


def busy():
    """Who is using the GPU, or None. A lock whose process is gone is stale and is removed."""
    try:
        text = LOCK.read_text(encoding="utf-8").strip()
        pid = re.search(r"pid\D{0,3}(\d+)", text, re.I)
        if not pid or psutil.pid_exists(int(pid[1])):
            return text or "unnamed lock"
        LOCK.unlink(missing_ok=True)
    except FileNotFoundError:
        pass
    for p in psutil.process_iter(["name", "cmdline"]):
        args = p.info["cmdline"] or []
        if (p.info["name"] or "").lower().startswith("godot_v") and not {"--headless", "--editor", "-e", "--project-manager", "-p"} & set(args) and len(args) > 1:
            return "Godot: " + " ".join(args[1:])
    return None


def take_lock(what):
    """Wait for a free GPU, then take the shared lock."""
    said = None
    while True:
        who = busy()
        if not who:
            try:
                with open(LOCK, "x", encoding="utf-8") as f:
                    f.write(f"WinCap_Dig_2, ComfyUI {what}, PID {os.getpid()}, {time.strftime('%H:%M:%S')}\n")
                return
            except FileExistsError:
                continue
        if who != said:
            print(f"waiting for the GPU: {who}", flush=True)
            said = who
        time.sleep(5)


def check_room():
    (vram, temp), ram = gpu(), free_ram()
    print(f"{vram} MiB VRAM free, {ram:.1f} GB RAM free, {temp} C", flush=True)
    if vram < MIN_FREE_VRAM:
        sys.exit(f"Stopping: needs {MIN_FREE_VRAM} MiB of free VRAM. Close other GPU apps first.")
    if ram < MIN_FREE_RAM:
        sys.exit(f"Stopping: needs {MIN_FREE_RAM} GB of free RAM.")


def watch(server, done):
    """Kill ComfyUI before Windows gets into trouble."""
    while not done.wait(2):
        ram, temp = free_ram(), gpu()[1]
        if ram < STOP_RAM or temp >= STOP_TEMP:
            print(f"STOPPED for safety: {ram:.1f} GB RAM free, {temp} C", flush=True)
            server.kill()
            return


def rest():
    time.sleep(REST)
    for _ in range(40):
        if gpu()[1] < REST_TEMP:
            return
        time.sleep(10)


def post(path, data):
    r = urllib.request.Request(URL + path, json.dumps(data).encode(), {"Content-Type": "application/json"})
    return json.load(urllib.request.urlopen(r, timeout=30))


def run(graph, kind, tries=4):
    """Queue a graph and wait for its file. Model reads can fail when RAM is short, so retry those."""
    for left in range(tries - 1, -1, -1):
        pid = post("/prompt", {"prompt": graph})["prompt_id"]
        while True:
            h = json.load(urllib.request.urlopen(f"{URL}/history/{pid}", timeout=30))
            if pid in h:
                break
            time.sleep(1)
        st = h[pid]["status"]
        if st["status_str"] == "success":
            f = [i for o in h[pid]["outputs"].values() for i in o.get(kind, [])][0]
            return C / "out" / f["subfolder"] / f["filename"]
        why = str([m[1].get("exception_message", "") for m in st["messages"] if m[0] == "execution_error"])
        if not left or "HostBuffer" not in why:
            raise RuntimeError(why)
        time.sleep(5)


def unload():
    """Give the video memory back before another program gets its turn."""
    urllib.request.urlopen(urllib.request.Request(URL + "/free", b'{"unload_models": true, "free_memory": true}', {"Content-Type": "application/json"}), timeout=30)
    time.sleep(4)


def image(j):
    w, h = j["size"]
    g = {
        "unet": {"class_type": "UNETLoader", "inputs": {"unet_name": "qwen_image_2.1_int8_convrot.safetensors", "weight_dtype": "default"}},
        "lora": {"class_type": "LoraLoaderModelOnly", "inputs": {"model": ["unet", 0], "lora_name": "qwen_image_2.1_turbo_lora_fro_153mb_bf16.safetensors", "strength_model": 1.0}},
        "clip": {"class_type": "CLIPLoader", "inputs": {"clip_name": "qwen3vl_8b_int8_convrot.safetensors", "type": "qwen_image", "device": "default"}},
        "vae": {"class_type": "VAELoader", "inputs": {"vae_name": "qwen_image_2.1_vae_bf16.safetensors"}},
        "enc": {"class_type": "TextEncodeQwenImage21", "inputs": {"clip": ["clip", 0], "vae": ["vae", 0], "prompt": j["prompt"], "negative_prompt": NEG + j.get("neg", ""), "resolution": 768}},
        "guider": {"class_type": "CFGGuider", "inputs": {"model": ["lora", 0], "positive": ["enc", 0], "negative": ["enc", 1], "cfg": 1.0}},
        "sampler": {"class_type": "KSamplerSelect", "inputs": {"sampler_name": "euler"}},
        "sigmas": {"class_type": "ManualSigmas", "inputs": {"sigmas": SIGMAS}},
        "noise": {"class_type": "RandomNoise", "inputs": {"noise_seed": j.get("seed", 7)}},
        "latent": {"class_type": "EmptyLatentImage", "inputs": {"width": w, "height": h, "batch_size": 1}},
        "sample": {"class_type": "SamplerCustomAdvanced", "inputs": {"noise": ["noise", 0], "guider": ["guider", 0], "sampler": ["sampler", 0], "sigmas": ["sigmas", 0], "latent_image": ["latent", 0]}},
        "decode": {"class_type": "VAEDecode", "inputs": {"samples": ["sample", 0], "vae": ["vae", 0]}},
        "save": {"class_type": "SaveImage", "inputs": {"images": ["decode", 0], "filename_prefix": "raw"}},
    }
    for i, r in enumerate(j.get("refs", [])):
        g[f"ref{i}"] = {"class_type": "LoadImage", "inputs": {"image": r}}
        g["enc"]["inputs"][f"images.image_{i + 1}"] = [f"ref{i}", 0]
    return run(g, "images")


def audio(j):
    seed, secs = j.get("seed", 1), float(j["seconds"])
    if j["kind"] == "music":
        g = {
            "c": {"class_type": "CheckpointLoaderSimple", "inputs": {"ckpt_name": "ace_step_1.5_turbo_aio.safetensors"}},
            "m": {"class_type": "ModelSamplingAuraFlow", "inputs": {"model": ["c", 0], "shift": 3.0}},
            "p": {"class_type": "TextEncodeAceStepAudio1.5", "inputs": {
                "clip": ["c", 1], "tags": j["prompt"], "lyrics": "[Instrumental]", "seed": seed, "bpm": j.get("bpm", 80), "duration": secs,
                "timesignature": j.get("time", "4"), "language": "en", "keyscale": j.get("key", "C major"), "generate_audio_codes": True,
                "cfg_scale": 2.0, "temperature": 0.85, "top_p": 0.9, "top_k": 0, "min_p": 0.0}},
            "n": {"class_type": "ConditioningZeroOut", "inputs": {"conditioning": ["p", 0]}},
            "l": {"class_type": "EmptyAceStep1.5LatentAudio", "inputs": {"seconds": secs, "batch_size": 1}},
        }
        model, sampler = ["m", 0], "euler"
    else:
        g = {
            "c": {"class_type": "CheckpointLoaderSimple", "inputs": {"ckpt_name": "stable_audio_3_small_sfx.safetensors"}},
            "t": {"class_type": "CLIPLoader", "inputs": {"clip_name": "t5gemma_b_b_ul2.safetensors", "type": "stable_audio", "device": "default"}},
            "p": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["t", 0], "text": j["prompt"]}},
            "n": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["t", 0], "text": ""}},
            "l": {"class_type": "EmptyLatentAudio", "inputs": {"seconds": secs, "batch_size": 1}},
        }
        model, sampler = ["c", 0], "lcm"
    g |= {
        "k": {"class_type": "KSampler", "inputs": {"model": model, "positive": ["p", 0], "negative": ["n", 0], "latent_image": ["l", 0], "seed": seed,
              "steps": 8, "cfg": 1.0, "sampler_name": sampler, "scheduler": "simple", "denoise": 1.0}},
        "d": {"class_type": "VAEDecodeAudio", "inputs": {"samples": ["k", 0], "vae": ["c", 2]}},
        "s": {"class_type": "SaveAudio", "inputs": {"audio": ["d", 0], "filename_prefix": "audio/ng"}},
    }
    return run(g, "audio")


def main():
    kind = sys.argv[1]
    folder, ext, make = (C / "raw", "png", image) if kind == "image" else (C / "audio", "flac", audio)
    for d in (folder, C / "in", C / "out"):
        d.mkdir(parents=True, exist_ok=True)
    jobs = json.loads((ROOT / "tools/comfy_jobs.json").read_text(encoding="utf-8"))[kind]
    names = sys.argv[2:] or [n for n in jobs if not (folder / f"{n}.{ext}").exists()]
    if not names:
        print("nothing to make")
        return
    done, server, mine = threading.Event(), None, False
    try:
        take_lock(names[0])
        mine = True
        check_room()
        server = subprocess.Popen([sys.executable, "-s", "main.py", "--port", str(PORT), "--extra-model-paths-config", str(MODELS),
                                   "--output-directory", str(C / "out"), "--input-directory", str(C / "in"),
                                   "--offline", "--disable-all-custom-nodes", *GENTLE], cwd=COMFY,
                                  stdout=open(C / "server.log", "w", encoding="utf-8"), stderr=subprocess.STDOUT,
                                  env={**os.environ, "PYTHONIOENCODING": "utf-8"})
        threading.Thread(target=watch, args=(server, done), daemon=True).start()
        for _ in range(90):
            if server.poll() is not None:
                sys.exit("ComfyUI stopped early; see .local/comfy/server.log")
            try:
                urllib.request.urlopen(f"{URL}/system_stats", timeout=3)
                break
            except OSError:
                time.sleep(2)
        else:
            sys.exit("ComfyUI did not start; see .local/comfy/server.log")
        for i, n in enumerate(names):
            if i:
                rest()
                take_lock(n)
                mine = True
                check_room()
            t = time.time()
            shutil.copy(make(jobs[n]), folder / f"{n}.{ext}")
            unload()
            LOCK.unlink(missing_ok=True)
            mine = False
            print(f"{n} {time.time() - t:.0f}s  ({free_ram():.1f} GB RAM free, {gpu()[1]} C)", flush=True)
    finally:
        done.set()
        if server:
            server.kill()
            server.wait()
        if mine:
            LOCK.unlink(missing_ok=True)


if __name__ == "__main__":
    main()
